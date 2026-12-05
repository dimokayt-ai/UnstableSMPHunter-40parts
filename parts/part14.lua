    local learnedRisk=Brain.data.pearlMemory
    local required=learnedRisk and (learnedRisk.bad or 0)>=2 and 5 or 4
    local valid=safe>=required and
        not World.blockRay(dest+Vector3.new(0,.4,0),Vector3.new(0,1,0),1.45,{'Solid'})
    extra.pearlSafetyCache={t=os.clock(),pos=dest,ok=valid}
    if not valid and extra.telemetryEvent then
        extra.telemetryEvent('unsafe_pearl_blocked',{landing=Telemetry.vec(dest,10),safeCorners=safe})
    end
    return valid
end
local function chasePearl(t,now)
    local eye=Controller.eye()
    if not eye or not refreshTargetInfo(t) then return nil end
    local dest=at(t,math.min(t.height*.58,1.3))
    if not pearlLandingSafe(dest) then return nil end
    local vel=options.intercept and sampleVelocity(t,now) or Vector3.zero
    if vel.Magnitude>11 then vel=vel.Unit*11 end
    if not los(nil,eye,dest,true) then return nil end
    local dir,n=pearlTrajectory(eye,dest,vel)
    if not dir or not pearlPathClear(eye,dir,n) then return nil end
    return dir,n
end
-- Find a retreat landing with solid ground, empty headroom and no enemies.
local lastEscapeScan,cachedEscapeDir=-1000,nil
local function escapePearl(t,now)
    if now-lastEscapeScan<.24 then return cachedEscapeDir end
    lastEscapeScan=now
    cachedEscapeDir=nil
    local state=Controller.state
    if not state then return nil end
    local eye=Controller.eye()
    if not eye then return nil end
    local away=t and horizontal(state.pos-t.feet) or -horizontal(realLook())
    if away.Magnitude<.1 then away=Vector3.new(0,0,-1) end
    local people=World.targets()
    local bestDir,bestScore=nil,-math.huge
    for _,deg in ipairs({0,22,-22,45,-45,70,-70,95,-95}) do
        local a=math.rad(deg)
        local d=Vector3.new(away.X*math.cos(a)-away.Z*math.sin(a),0,
            away.X*math.sin(a)+away.Z*math.cos(a))
        local point=state.pos+d*math.clamp(19+math.abs(deg)*.025,19,23)
        local floorHit=World.blockRay(point+Vector3.new(0,10,0),Vector3.new(0,-1,0),24,{'Solid'})
        if floorHit then
            local dest=floorHit.pos+Vector3.new(0,1.7,0)
            local clearHead=not World.blockRay(dest,Vector3.new(0,1,0),1.3,{'Solid'})
            if clearHead and pearlLandingSafe(dest) and math.abs(dest.Y-state.pos.Y)<7 and los(nil,eye,dest,true) then
                local dir,n=pearlTrajectory(eye,dest,Vector3.zero)
                if dir and pearlPathClear(eye,dir,n) then
                    local enemyMin=math.huge
                    for _,other in ipairs(people) do
                        enemyMin=math.min(enemyMin,(other.feet-dest).Magnitude)
                    end
                    local free=clearDistance(dest,d,3.6)
                    local score=math.min(enemyMin,25)*3+free+away:Dot(d)*3-math.abs(dest.Y-state.pos.Y)*2
                    if enemyMin>7 and score>bestScore then bestDir,bestScore=dir,score end
                end
            end
        end
    end
    cachedEscapeDir=bestDir
    return bestDir
end

local function discAim(t)
    local aim=at(t)
    if options.predict then
        local v=sampleVelocity(t,os.clock())
        local flightT=math.clamp((aim-Controller.eye()).Magnitude/(1.6*20),0,.95)
        aim=aim+v*flightT
    end
    return aimTo(aim)
end

-- Smooth the actual game camera at display framerate (not at 20 Hz).
local function turnCamera(dt)
    if not running or not options.hunt or not desiredLook or not alive() then return end
    local aim=desiredLook
    local gliding=Controller.state and Controller.state.gliding and options.maceai
    if gliding then
        local pilot=extra.maceAI.flightLook
        if pilot and pilot.Magnitude>.1 then
            aim=pilot
        else
            -- First native glide frames: face largely forward rather than
            -- reusing a previous fall-smash look pointed at the ground.
            local ahead=horizontal(realLook())
            if ahead.Magnitude<.01 then ahead=Vector3.new(0,0,-1) end
            aim=(ahead+Vector3.new(0,.17,0)).Unit
        end
        extra.rage.flightLockFrames+=1
    end
    if target and target.model and target.model.Parent and Controller.state and not preciseAim and
        (target.feet-Controller.state.pos).Magnitude<6.5 and
        mode~='heal' and mode~='food' and mode~='bow' and mode~='shield' and mode~='instant' and
        not Controller.state.inWeb and not extra.trapMining then
        -- Never face backward during an active melee exchange just because
        -- pathfinding is retreating/side-stepping.
        aim=aimTo(at(target)) or aim
    end
    local yaw=math.atan2(-aim.X,-aim.Z)
    local pitch=math.asin(math.clamp(aim.Y,-1,1))
    if not options.smooth and not gliding then
        Controller.yaw,Controller.pitch=yaw,pitch
        return
    end
    -- 800-1100 degrees/s, smoothed every rendered frame. No snapping.
    dt=math.clamp(dt,0,.05)
    local err=deltaYaw(Controller.yaw,yaw)
    local perr=pitch-Controller.pitch
    local gain=1-math.exp(-dt*38)
    local yawCap=math.rad(gliding and (extra.maceAI.flightAvoiding and 360 or 225) or
        (math.abs(err)>math.rad(65) and 1050 or 780))*dt
    local pitchCap=math.rad(gliding and (extra.maceAI.flightAvoiding and 300 or 180) or 760)*dt
    Controller.yaw=Controller.yaw+math.clamp(err*gain,-yawCap,yawCap)
    Controller.pitch=math.clamp(Controller.pitch+math.clamp(perr*gain,-pitchCap,pitchCap),-math.pi/2,math.pi/2)
end

-- Collision-aware steering. Face the enemy but MOVE around walls with local input keys.
local function steer(moveDir)
    local f=horizontal(realLook())
    if f.Magnitude<.01 then return end
    local r=Vector3.new(-f.Z,0,f.X)
    local a=moveDir:Dot(f)
    local b=moveDir:Dot(r)
    wants.forward=a>.25
    wants.back=a<-.45
    wants.right=b>.26
    wants.left=b<-.26
    wants.sprint=wants.forward and not wants.back
end
local function navigate(t,dist,now)
    local s=Controller.state
    if not s or not options.path then
        wants.forward=dist>2.6
        wants.sprint=wants.forward
        return
    end
    local to=horizontal(t.feet-s.pos)
    if to.Magnitude<.1 then return end
    local origin=s.pos+Vector3.new(0,.85,0)
    local desired=to
    local direct=clearDistance(origin,to,math.min(6,dist))
    navMode='direct'
    local webField=extra.webLineBlocked(s.pos,t.feet,math.min(5,dist))
    local blocked=webField or direct<math.min(4.1,dist-.4)
    if blocked or s.hCollide or stuckCount>0 then
        navMode='flank'
        local tick=Controller.tickCount
        if flankHeading and tick<flankUntil then
            desired=flankHeading
        else
            local bestScore=-math.huge
            local choice=to
            for _,deg in ipairs({0,25,-25,45,-45,70,-70,95,-95,135,-135,175,-175}) do
                local theta=math.rad(deg*sideSign)
                local d=Vector3.new(to.X*math.cos(theta)-to.Z*math.sin(theta),0,
                    to.X*math.sin(theta)+to.Z*math.cos(theta))
                local free=clearDistance(origin,d,math.min(7,dist))
                local head=clearDistance(origin+Vector3.new(0,1.0,0),d,math.min(3.5,dist))
