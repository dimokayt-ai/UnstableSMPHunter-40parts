local function trySmashTrap(threat,tick)
    if not options.smashguard or not Controller.state then return false end
    local s=Controller.state
    if s.inWeb then extra.trapBatch=nil;return false end
    local batch=extra.trapBatch
    if batch and (tick-batch.start>42 or not alive() or
        (threat and (threat.enemy.id~=batch.victim or threat.tt<.95 or
        Vector3.new((threat.landing or threat.point).X-batch.ref.X,0,
            (threat.landing or threat.point).Z-batch.ref.Z).Magnitude>2.0))) then
        diag('trapBatchCancel','Trap expired or new urgent attacker',2)
        extra.trapBatch=nil
        batch=nil
    end
    if not batch then
        if not threat or tick-extra.lastTrapAt<18 or threat.spear then return false end
        -- Never stop for web placement inside the final second before impact.
        -- The bot must first get OUT of the predicted mace radius.
        if threat.tt<1.10 or threat.tt>2.15 or threat.separation>8 then return false end
        local landing=threat.landing or threat.point
        local bx=math.floor(landing.X-.5)
        local bz=math.floor(landing.Z-.5)
        local aimCells={}
        local eye=Controller.eye()
        if not eye then return false end
        -- A 2x2 footprint centered on predicted landing, prioritized by reach.
        for dx=0,1 do for dz=0,1 do
            local landingRay=World.blockRay(Vector3.new(bx+dx+.5,threat.point.Y+5,bz+dz+.5),
                Vector3.new(0,-1,0),11,{'Solid'})
            if landingRay and landingRay.normal.Y>.65 then
                local cell=landingRay.cell+Vector3.new(0,1,0)
                local loc=cell+Vector3.new(.5,.1,.5)
                local selfFuture=s.pos+Vector3.new(s.vel.X,0,s.vel.Z)*math.min(12,threat.tt*20)
                if not extra.Physics.webAt(loc) and (loc-s.pos).Magnitude>2.05 and
                    Vector3.new(loc.X-selfFuture.X,0,loc.Z-selfFuture.Z).Magnitude>1.8 and (loc-s.pos).Magnitude<4.55 then
                    aimCells[#aimCells+1]={cell=cell,pos=loc,floor=landingRay.cell,
                        aim=landingRay.pos,score=Vector3.new(loc.X-landing.X,0,loc.Z-landing.Z).Magnitude*2+(loc-s.pos).Magnitude*.25}
                end
            end
        end end
        if #aimCells==0 then return false end
        table.sort(aimCells,function(a,b)return a.score<b.score end)
        batch={cells=aimCells,index=1,sent=0,start=tick,victim=threat.enemy.id,
            ref=landing,lastAction=-1000}
        extra.trapBatch=batch
        extra.diagStats.trapAttempt+=1
        diag('trapPlan',string.format('2x2 cobweb field %d/4 cells, ETA %.2fs',#aimCells,threat.tt),1)
    end
    local id,stack=slotFor(function(it)return it.id=='cobweb' end)
    if not id or (stack.count or 1)<=0 then extra.trapBatch=nil;return false end
    if mode then return true end
    if not equip(id) then
        navMode='WEB x4: EQUIP'
        return true
    end
    local eye=Controller.eye()
    if not eye then extra.trapBatch=nil;return false end
    -- Skip a cell if the enemy/web/floor moved or the ray would hit another web.
    while batch.index<=#batch.cells do
        local c=batch.cells[batch.index]
        local dir=aimTo(c.aim)
        local blocked=not dir or (c.pos-s.pos).Magnitude>4.65 or extra.Physics.webAt(c.pos)
        if not blocked then
            local hit=World.blockRay(eye,dir,4.5,{'Solid','Rails','Webs'})
            blocked=not hit or hit.normal.Y<.6 or (hit.cell-c.floor).Magnitude>.1
        end
        if not blocked then
            desiredLook=dir
            preciseAim=true
            navMode=string.format('WEB FIELD: %d/%d',batch.index,#batch.cells)
            if angle(realLook(),dir)<math.rad(11) then
                if useInstant(stack,dir) then
                    extra.lastTrapAt=tick
                    batch.lastAction=tick
                    extra.recentTrapPos=c.pos
                    extra.trapVictimId=batch.victim
                    extra.trapVictimSince=os.clock()
                    extra.lastTrapLife=os.clock()
                    extra.ownWebs[#extra.ownWebs+1]={pos=c.pos,at=os.clock()}
                    extra.diagStats.traps+=1
                    batch.sent+=1
                    diag('maceTrap',string.format('2x2 web %d/%d at %s',batch.index,#batch.cells,tostring(c.pos)),.02)
                    batch.index+=1
                end
            end
            return true
        end
        batch.index+=1
    end
    local confirmed=0
    for _,c in ipairs(batch.cells) do
        if extra.Physics.webAt(c.pos) then confirmed+=1 end
    end
    extra.trapBatch=nil
    navMode='WEB FIELD: COMPLETE'
    if batch.sent>0 then extra.diagStats.webFields+=1 end
    diag('webField',string.format('2x2: sent %d/%d, replicated webs %d/%d',
        batch.sent,#batch.cells,confirmed,#batch.cells),.2)
    return true
end
local function snapshot(look)
    local s=Controller.state
    return {fall=s.fallDistance,ground=s.onGround,sprint=s.sprinting,
        water=s.inWater,gliding=s.gliding,vel=s.vel,pos=s.pos,look=look,
        swap=false,predicted=true}
end
local function melee(t,dist,aim,tick)
    if mode or dist>4 then return false end
    local s=Controller.state
    if not s or math.abs(t.feet.Y-s.pos.Y)>2.5 then return false end
    local now=os.clock()
    local blocking=options.axebreak and t.model:GetAttribute('Using')=='shield'
    local weapon=slotFor(function(it,def) return def.kind==(blocking and 'axe' or 'sword') end)
    if not weapon and blocking then blocking=false;weapon=slotFor(function(it,def)return def.kind=='sword' end) end
    if not weapon or not equip(weapon) then return true end
    local speed=Hands.heldDef().speed or 4
    local delay=math.max(5,math.ceil(20/speed))
    local charge=Hands.strength(Controller.alpha()) -- EXACT input of center-screen HUD
    local vulnerable,why=extra.exposure(t,now)
    local hp=tonumber(player:GetAttribute('Health')) or 20
    local critical=not s.onGround and s.fallDistance>.024 and s.vel.Y<-.003 and
        not s.inWater and not s.inWeb and not s.sprinting
    local webVictim=(extra.trapVictimId==t.id and now-extra.trapVictimSince<6) or
        extra.Physics.webAt(t.feet+Vector3.new(0,.45,0)) or
        extra.Physics.webAt(t.feet+Vector3.new(0,1.0,0))
    local proactiveCrit=hp>=15.5 and dist<3.12 and
        not (extra.maceAI and extra.maceAI.phase) and not s.gliding
    local canCrit=options.crit and (vulnerable or proactiveCrit) and not blocking and not webVictim and hp>13.2 and
        not s.inWater and not s.inWeb and not
        (extra.smashCached and extra.smashCached.separation<9 and extra.smashCached.tt<2.1)
    -- Keep the jump key held while healthy and in melee reach. The native
    -- Physics.tick repeats jumps on the FIRST landing tick (JUMP_DELAY=10);
    -- jumping must never wait for the sword's separate charge timer.
    if canCrit and dist<3.18 and dist>.6 and not s.gliding then
        local roof=World.blockRay(s.pos+Vector3.new(0,1.65,0),Vector3.yAxis,1.05,{'Solid'})
        if not roof then wants.jump=true;wants.sprint=false end
    end
