        nav=string.sub(navMode,1,38),plan=Brain.plan,
        mode=mode or '',holding=Hands.held() and Hands.held().id or '',
        off=Hands.inv.offhand and Hands.inv.offhand.id or '',
        near=Telemetry.nearby,close=Telemetry.nearby5,risk=Telemetry.terrainRisk}
    local foe=target
    if foe and foe.model and foe.model.Parent then
        f.enemy=tostring(foe.id)
        f.distance=Telemetry.q((foe.feet-state.pos).Magnitude)
        f.enemyPos=Telemetry.vec(foe.feet,10)
        f.enemyHp=Telemetry.q(tonumber(foe.model:GetAttribute('Health')) or 0,10)
        f.enemyItem=learnWeapon(foe)
        f.enemyUse=tostring(foe.model:GetAttribute('Using') or '')
        f.enemyGlide=foe.model:GetAttribute('Gliding')==true and 1 or 0
        f.enemyVel=Telemetry.vec(motion[foe.id] and motion[foe.id].vel,10)
    end
    Telemetry.buffer[#Telemetry.buffer+1]=f
    Telemetry.frames+=1
    if state.inWeb and not Telemetry.wasWeb then
        if Telemetry.planned then Telemetry.planned.webFail=true end
        Telemetry.event('web_enter',{p=Telemetry.vec(state.pos,10),nav=navMode})
    elseif not state.inWeb and Telemetry.wasWeb then
        Telemetry.event('web_exit',{p=Telemetry.vec(state.pos,10)})
    end
    Telemetry.wasWeb=state.inWeb
    if Telemetry.lastNav~=navMode then
        Telemetry.event('nav_change',{from=Telemetry.lastNav or '',to=navMode})
        Telemetry.lastNav=navMode
    end
    -- High detail every .24s only: many game APIs allocate heavily at 20 Hz.
    if now-Telemetry.lastRich>.24 then
        Telemetry.lastRich=now
        local ok,all=pcall(World.targets)
        if ok and type(all)=='table' then
            local near5,near24=0,0
            local details={}
            for _,e in ipairs(all)do
                local dist=(e.feet-state.pos).Magnitude
                if dist<24 then near24+=1 end
                if dist<5.5 then near5+=1 end
                if dist<18 and #details<8 then
                    details[#details+1]={id=tostring(e.id),d=Telemetry.q(dist),hp=Telemetry.q(e.model:GetAttribute('Health') or 0),
                        pos=Telemetry.vec(e.feet,10),item=learnWeapon(e),use=e.model:GetAttribute('Using') or '',
                        glide=e.model:GetAttribute('Gliding')==true and 1 or 0}
                end
            end
            Telemetry.nearby,Telemetry.nearby5=near24,near5
            Telemetry.event('scan',{players=details,near=near24,close=near5})
        end
    end
    -- Slow expensive terrain probes, so micro-logging never starves combat.
    if now-Telemetry.lastRisk>1.25 then
        Telemetry.lastRisk=now
        local failed=0
        for _,delta in ipairs({Vector3.new(.8,0,0),Vector3.new(-.8,0,0),Vector3.new(0,0,.8),Vector3.new(0,0,-.8)})do
            local loc=state.pos+delta
            local hit=World.blockRay(loc+Vector3.new(0,1,0),Vector3.new(0,-1,0),5,{'Solid'})
            if not hit or hit.normal.Y<.62 then failed+=1 end
        end
        Telemetry.terrainRisk=failed
        Telemetry.event('terrain',{risk=failed,loc=Telemetry.vec(state.pos,10)})
    end
    if #Telemetry.buffer>=340 then Telemetry.flush(false) end
end
function Telemetry.snapshot()
    local n=0;for _ in pairs(Telemetry.patterns)do n+=1 end
    return {hz=20,richHz=4,frames=Telemetry.frames,events=Telemetry.events,
        pending=#Telemetry.buffer,files=Telemetry.seq,flushed=Telemetry.flushed,failures=Telemetry.failed,
        contexts=n,plan=Telemetry.planned and Telemetry.planned.plan,
        pearls=Brain.data.pearlMemory and {good=Brain.data.pearlMemory.good,bad=Brain.data.pearlMemory.bad} or nil,
        risk=Telemetry.terrainRisk,near=Telemetry.nearby,close=Telemetry.nearby5,
        lastFile=Telemetry.prefix..string.format('%06d',Telemetry.seq)..'.json',
        index=Telemetry.indexFile,session=Telemetry.session}
end
extra.telemetryFlush=Telemetry.flush
extra.telemetryScores=Telemetry.planScores
extra.telemetryOpenPlan=Telemetry.openPlan
extra.telemetryOnHit=Telemetry.onHit
extra.telemetryOnHurt=Telemetry.onHurt
extra.telemetryDeath=Telemetry.death
extra.telemetryMistakes=Telemetry.mistakes

local function los(t,origin,dest,web)
    local vec = dest-origin
    if vec.Magnitude < .1 then return true end
    local hit = World.blockRay(origin,vec.Unit,vec.Magnitude,web and {'Solid','Webs'} or {'Solid'})
    return not hit or hit.dist >= vec.Magnitude-.3
end
local function clearDistance(origin,dir,range)
    local hit=World.blockRay(origin,dir,range,{'Solid','Webs'})
    return hit and math.max(0,hit.dist) or range
end
-- Cobwebs are a navigation obstacle, not a reason to burn infinite pearls.
-- Remember recently escaped web zones so the bot cannot immediately walk back in.
extra.webAvoidPoint=function(pos,includeMemory)
    if not pos then return false end
    for _,height in ipairs({.24,.65,1.08,1.48}) do
        if extra.Physics.webAt(pos+Vector3.new(0,height,0)) then return true end
    end
    if includeMemory~=false then
        local now=os.clock()
        for i=#extra.webHazards,1,-1 do
            local area=extra.webHazards[i]
            if now>area.expire then
                table.remove(extra.webHazards,i)
            elseif math.abs(area.pos.Y-pos.Y)<2.1 and
                Vector3.new(area.pos.X-pos.X,0,area.pos.Z-pos.Z).Magnitude<area.radius then
                return true
            end
        end
    end
    return false
end
extra.webLineBlocked=function(from,to,maxRange)
    local delta=Vector3.new(to.X-from.X,0,to.Z-from.Z)
    if delta.Magnitude<.1 then return false end
    local distance=math.min(delta.Magnitude,maxRange or 5)
    for r=.55,distance,.5 do
        if extra.webAvoidPoint(from+delta.Unit*r) then return true end
    end
    return false
end
extra.markWebHazard=function(pos,ttl,radius)
    if not pos then return end
    extra.webHazards[#extra.webHazards+1]={pos=pos,expire=os.clock()+(ttl or 28),radius=radius or 2.5}
    if #extra.webHazards>12 then table.remove(extra.webHazards,1) end
end

-- Bounded, incremental A*: never aimlessly walk straight into a wall.
-- Nodes are in MC block coordinates, edges require a real walkable floor and body-clear rays.
extra.routeStep=function(from,t,now,force)
    local s=Controller.state
    if not s or not options.path or not t then return nil end
    local data=extra.route
    local horizontalDist=Vector3.new(t.feet.X-s.pos.X,0,t.feet.Z-s.pos.Z).Magnitude
    if not force and los(t,Controller.eye(),at(t),true) and not extra.webLineBlocked(s.pos,t.feet,5) then
        extra.route=nil
        return nil
    end
    if data and (data.targetId~=t.id or (data.goalPos-t.feet).Magnitude>4.8 or
        now-data.started>9 or (data.route and data.index>#data.route)) then
        extra.route=nil;data=nil
    end
    if not data then
        if now-extra.lastRouteStart<1.3 or (t.feet-s.pos).Magnitude<3.2 then return nil end
        extra.lastRouteStart=now
        local step=1.6
        local cx=math.floor(s.pos.X/step+.5)
        local cz=math.floor(s.pos.Z/step+.5)
        local start={gx=cx,gz=cz,x=s.pos.X,y=s.pos.Y,z=s.pos.Z,g=0,
