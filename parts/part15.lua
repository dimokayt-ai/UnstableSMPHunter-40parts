                local penalty=extra.webLineBlocked(s.pos,s.pos+d*math.min(dist,4),math.min(dist,4)) and 60 or 0
                local score=free*.9+head*.5+d:Dot(to)*1.7-math.abs(deg)*.009-penalty
                if deg*sideSign>0 then score=score+.6 end
                if score>bestScore then bestScore,choice=score,d end
            end
            desired=choice
            if blocked or s.hCollide then
                flankHeading=choice
                flankUntil=tick+math.max(10,math.floor(math.min(dist,8)*4))
            end
        end
    else
        flankHeading=nil
        flankUntil=-1000
    end
    local pathPoint=extra.routeStep(s.pos,t,now,blocked or s.hCollide or stuckCount>0 or extra.route~=nil)
    if pathPoint then
        local pathDir=horizontal(pathPoint-s.pos)
        if pathDir.Magnitude>.05 then
            desired=pathDir
            navMode='A* DETOUR / '..tostring(extra.route and extra.route.index or 0)
            flankHeading=nil
            flankUntil=-1000
        end
    end
    if dist>2.4 then
        local vec=horizontal(desired)
        if vec.Magnitude>.1 and extra.webLineBlocked(s.pos,s.pos+vec.Unit*1.85,1.85) then
            -- The route search can continue, but do not blindly walk into a web.
            navMode='WEB FIELD: FIND SAFE DETOUR'
            wants.forward=false;wants.back=false;wants.left=false;wants.right=false
            wants.sprint=false
        else
            steer(desired)
        end
    end
    if s.inWeb then wants.jump=true;wants.sprint=false;navMode='web escape' end
    local low=clearDistance(s.pos+Vector3.new(0,.4,0),desired,1.4)
    local high=clearDistance(s.pos+Vector3.new(0,1.6,0),desired,1.4)
    if s.onGround and low<1.2 and high>=1.2 then wants.jump=true end
    if s.onGround and s.hCollide then wants.jump=true end
    local tnow=Controller.tickCount
    if not lastMoved then lastMoved={pos=s.pos,tick=tnow} end
    if tnow-lastMoved.tick>=22 then
        if (s.pos-lastMoved.pos).Magnitude<.65 and dist>4 and (wants.forward or wants.left or wants.right) then
            if stuckCount==0 then stuckSince=tnow end
            stuckCount=math.min(3,stuckCount+1)
            sideSign=-sideSign
            flankHeading=nil
            flankUntil=-1000
            nextUnstick=tnow+25
        else
            stuckCount=math.max(0,stuckCount-1)
        end
        lastMoved={pos=s.pos,tick=tnow}
    end
    if stuckCount>=2 and s.onGround and not s.hCollide then wants.jump=true end
    if stuckCount>=3 and tnow-stuckSince>46 then
        skippedTargets[t.id]=now+5
        target=nil
        stuckCount=0
    end
end

local function fleeFrom(t,urgent)
    local s=Controller.state
    if not s then return end
    local away=horizontal(s.pos-t.feet)
    if away.Magnitude<.01 then away=-horizontal(realLook()) end
    local origin=s.pos+Vector3.new(0,.9,0)
    -- Pick a viable retreat direction, avoiding walls and cobwebs.
    local right=Vector3.new(-away.Z,0,away.X)
    local optionsDir={away, horizontal(away+right), horizontal(away-right), right, -right}
    local best,score=away,-math.huge
    for _,v in ipairs(optionsDir) do
        local free=clearDistance(origin,v,5)
        local value=free*1.5+away:Dot(v)*1.5
        if value>score then score,best=value,v end
    end
    steer(best)
    wants.sprint=true
    if s.onGround and clearDistance(s.pos+Vector3.new(0,.4,0),best,1.25)<1.1 then wants.jump=true end
    -- Movement is independent from aim: don't spin 180 degrees in the middle
    -- of combat just because we're walking backward.
    if t and t.model and t.model.Parent then
        desiredLook=aimTo(at(t)) or desiredLook
    elseif not target then
        desiredLook=(best+Vector3.new(0,.04,0)).Unit
    end
    navMode=urgent and 'RETREAT / HEAL' or 'TACTICAL RETREAT'
end

-- Detect accessible elevated ledges and solve a safe pearl arc above the pit rim.
-- No fake Y-teleports: only native jump, legitimate pearl or navigating away.
local function pitLanding(now,t)
    if now-extra.lastPitScan<.32 then return extra.pitCached end
    extra.lastPitScan=now
    extra.pitCached=nil
    local s=Controller.state
    if not s or s.inWeb then return nil end
    local eye=Controller.eye()
    if not eye then return nil end
    local targetDir=t and horizontal(t.feet-s.pos) or horizontal(realLook())
    if targetDir.Magnitude<.1 then targetDir=Vector3.new(0,0,-1) end
    local bestScore=-math.huge
    for _,radius in ipairs({3.5,5.5,8,11,14}) do
        for i=0,11 do
            local phi=i*math.pi/6
            local d=Vector3.new(math.cos(phi),0,math.sin(phi))
            local guess=s.pos+d*radius
            local ray=World.blockRay(guess+Vector3.new(0,10,0),Vector3.new(0,-1,0),18,{'Solid'})
            if ray and ray.normal.Y>.6 then
                local elevation=ray.pos.Y-s.pos.Y
                if elevation>1.45 and elevation<8.2 then
                    local dest=ray.pos+Vector3.new(0,1.1,0)
                    local headFree=not World.blockRay(dest+Vector3.new(0,.15,0),Vector3.new(0,1,0),1.5,{'Solid'})
                    local nearCliff=clearDistance(dest,d,1.2)>1
                    if headFree and nearCliff then
                        local dir,n=pearlTrajectory(eye,dest,Vector3.zero)
                        if not dir or not pearlPathClear(eye,dir,n) then
                            dir,n=pearlHighArc(eye,dest)
                        end
                        if dir and pearlPathClear(eye,dir,n) then
                            local score=elevation*2.1-radius*.35+d:Dot(targetDir)*2.5
                            if score>bestScore then
                                extra.pitCached={dir=dir,n=n,point=dest,height=elevation,score=score}
                                bestScore=score
                            end
                        end
                    end
                end
            end
        end
    end
    return extra.pitCached
end
local function pitRescue(t,dist,tick,now)
    local s=Controller.state
    if not options.pit or not s or s.inWeb or mode then return false end
    local higher=t and t.feet.Y-s.pos.Y>2.5
    -- A repeated collision AND higher ground or a prolonged failed route indicate a pit.
    local trapped=(higher and (s.hCollide or stuckCount>=1)) or (stuckCount>=2 and dist>5)
    if not trapped and tick>extra.pitUntil then return false end
    local floor=pitLanding(now,t)
    if floor and options.pearl and tick-lastPearl>32 and tick-extra.lastPitPearl>64 then
        local idx,stack=slotFor(function(it) return it.id=='ender_pearl' end)
        if idx then
            desiredLook=floor.dir
            preciseAim=true
            wants.sprint=false
            navMode='PIT: AIMING SAFE LEDGE'
            if equip(idx) and angle(realLook(),floor.dir)<math.rad(6.2) then
                if useInstant(stack,floor.dir) then
                    extra.lastPitPearl=tick
                    lastPearl=tick
                    extra.pitUntil=tick+24
                    extra.pitPending={y=s.pos.Y,tick=tick,height=floor.height}
