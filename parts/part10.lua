    local d=dist<3.2 and 'touch' or dist<7 and 'close' or dist<18 and 'mid' or 'far'
    local h=hp<10 and 'low' or hp<16 and 'wounded' or 'healthy'
    local crowd=Telemetry.nearby5>=2 and 'crowd' or 'solo'
    local web=Controller.state and Controller.state.inWeb and 'web' or 'free'
    local risk=Telemetry.terrainRisk>=2 and 'edge' or 'floor'
    -- Style + hp + distance + crowd + web + cliff danger: per-situation not global.
    return table.concat({style or 'unknown',d,h,crowd,web,risk},'|')
end
function Telemetry.contextArm(key,plan)
    local bag=Telemetry.patterns[key]
    if not bag then
        bag={n=0,arms={},updated=os.time(),style=string.match(key,'^[^|]+')}
        Telemetry.patterns[key]=bag
    end
    local arm=bag.arms[plan]
    if not arm then arm={n=0,ema=0,deal=0,take=0,deaths=0};bag.arms[plan]=arm end
    return bag,arm
end
function Telemetry.finishPlan(isDeath)
    local p=Telemetry.planned
    if not p then return end
    local elapsed=math.max(.1,os.clock()-p.t)
    -- Distinguish confirmed damage dealt, damage received, and risk from web/void.
    local reward=math.clamp((p.deal*1.6-p.take*1.85)/math.max(.8,elapsed),-5,5)
    if p.webFail then reward-=1.0 end
    if p.badPearl then reward-=1.7 end
    if isDeath then reward-=5 end
    local bag,arm=Telemetry.contextArm(p.key,p.plan)
    arm.n=math.min(30000,(arm.n or 0)+1)
    arm.ema=(arm.ema or 0)*.82+reward*.18
    arm.deal=(arm.deal or 0)+p.deal
    arm.take=(arm.take or 0)+p.take
    if isDeath then arm.deaths=(arm.deaths or 0)+1 end
    bag.n=(bag.n or 0)+1
    bag.updated=os.time()
    Brain.dirty=true
    Telemetry.event('learn',{key=p.key,plan=p.plan,score=Telemetry.q(reward),dmg=Telemetry.q(p.deal),hurt=Telemetry.q(p.take),death=isDeath and 1 or 0})
    Telemetry.planned=nil
end
function Telemetry.planScores(style,dist,hp)
    local key=Telemetry.context(style,dist,hp)
    if Telemetry.planned and (Telemetry.planned.key~=key or os.clock()-Telemetry.planned.t>1.3) then
        Telemetry.finishPlan(false)
    end
    local bag=Telemetry.patterns[key]
    local out={pressure=0,guard=0,flank=0,space=0}
    if bag and bag.arms then
        for plan,arm in pairs(bag.arms) do
            if out[plan]~=nil then
                local n=arm.n or 0
                -- Fast adaptation: recency-weighted EWMA, damped with few samples.
                out[plan]=math.clamp((arm.ema or 0)*math.min(1,n/3)*.5,-1.7,1.7)
            end
        end
    end
    return out,key
end
function Telemetry.openPlan(style,plan,key)
    if not options.learn then return end
    if Telemetry.planned and Telemetry.planned.key==key and Telemetry.planned.plan==plan then return end
    Telemetry.finishPlan(false)
    Telemetry.planned={t=os.clock(),style=style,key=key,plan=plan,deal=0,take=0,webFail=false,badPearl=false}
    Telemetry.event('decision',{key=key,plan=plan,style=style,nav=string.sub(navMode,1,44)})
end
function Telemetry.onHit(victim,damage)
    local p=Telemetry.planned
    if p then p.deal+=math.max(0,tonumber(damage) or 0) end
    Telemetry.event('server_hit',{victim=tostring(victim),dmg=Telemetry.q(tonumber(damage) or 0),plan=Brain.plan})
end
function Telemetry.onHurt(attacker,damage)
    local p=Telemetry.planned
    if p then p.take+=math.max(0,tonumber(damage) or 0) end
    Telemetry.event('damage_taken',{attacker=tostring(attacker or ''),dmg=Telemetry.q(damage),plan=Brain.plan})
end
function Telemetry.resolvePearl(died,state)
    local p=Telemetry.pearl
    if not p then return end
    local now=os.clock()
    local here=state and state.pos or (Controller.state and Controller.state.pos)
    if here and not p.moved and (here-p.from).Magnitude>6.1 then
        p.moved=true
        p.landing=here
        p.landedAt=now
        Telemetry.event('pearl_displacement',{kind=p.kind,from=Telemetry.vec(p.from,10),actual=Telemetry.vec(here,10),
            error=p.expected and Telemetry.q((p.expected-here).Magnitude) or nil})
    end
    local elapsed=now-p.t
    if not died and (not p.moved and elapsed<3.8 or p.moved and now-p.landedAt<.75) then return end
    local risky=false
    if p.moved and here then
        local floor=World.blockRay(here+Vector3.new(0,.3,0),Vector3.new(0,-1,0),5.1,{'Solid'})
        risky=not floor or floor.normal.Y<.65 or
            (state and state.inWeb==true) or (here.Y<-38)
    end
    local failed=died or (not p.moved) or risky
    local memory=Brain.data.pearlMemory or {good=0,bad=0,byKind={}}
    Brain.data.pearlMemory=memory
    local by=memory.byKind[p.kind]
    if not by then by={good=0,bad=0};memory.byKind[p.kind]=by end
    if failed then
        memory.bad=(memory.bad or 0)+1;by.bad=(by.bad or 0)+1
        if Telemetry.planned then Telemetry.planned.badPearl=true end
    else
        memory.good=(memory.good or 0)+1;by.good=(by.good or 0)+1
    end
    Brain.dirty=true
    Telemetry.event('pearl_result',{kind=p.kind,from=Telemetry.vec(p.from,10),
        actual=Telemetry.vec(here,10),expected=Telemetry.vec(p.expected,10),
        moved=p.moved and 1 or 0,unsafe=risky and 1 or 0,died=died and 1 or 0,
        success=not failed and 1 or 0,elapsed=Telemetry.q(elapsed)})
    Telemetry.pearl=nil
end
function Telemetry.mistakes()
    local mistakes={}
    local now=os.clock()
    for i=#Telemetry.recentErrors,1,-1 do
        local x=Telemetry.recentErrors[i]
        if now-x.at<=12 and #mistakes<13 then mistakes[#mistakes+1]=x end
    end
    if Telemetry.terrainRisk>=2 then mistakes[#mistakes+1]={kind='edge_danger',risk=Telemetry.terrainRisk}end
    if Telemetry.planned then mistakes[#mistakes+1]={kind='last_plan',name=Telemetry.planned.plan,
        deal=Telemetry.q(Telemetry.planned.deal),taken=Telemetry.q(Telemetry.planned.take)}end
    return mistakes
end
function Telemetry.death(reason)
    Telemetry.resolvePearl(true)
    Telemetry.event('death',{source=tostring(reason),plan=Brain.plan,
        hp=Telemetry.q(player:GetAttribute('Health') or 0),records=Telemetry.frames,events=Telemetry.events})
    Telemetry.finishPlan(true)
    Telemetry.flush(true)
end
function Telemetry.sample(state)
    if not options.learn or not state or player:GetAttribute('Alive')~=true then return end
    local now=os.clock()
    if now-Telemetry.lastSnapshot<.049 then return end -- nominal 20 Hz, avoid lag catchup
    Telemetry.lastSnapshot=now
    Telemetry.resolvePearl(false,state)
    -- Cheap 20-Hz frame, no full World.targets() or broad raycasts in this path.
    local hp=tonumber(player:GetAttribute('Health')) or 0
    local f={t=Telemetry.q(now,1000),e='frame',tick=Controller.tickCount,
        p=Telemetry.vec(state.pos,100),v=Telemetry.vec(state.vel,100),hp=Telemetry.q(hp,100),food=Telemetry.q(player:GetAttribute('Food') or 20,10),
        ground=state.onGround and 1 or 0,web=state.inWeb and 1 or 0,
        glide=state.gliding and 1 or 0,fall=Telemetry.q(state.fallDistance or 0),collide=state.hCollide and 1 or 0,
        yaw=Telemetry.q(Controller.yaw,1000),pitch=Telemetry.q(Controller.pitch,1000),
        charge=Telemetry.q(Hands.strength(Controller.alpha()),1000),
