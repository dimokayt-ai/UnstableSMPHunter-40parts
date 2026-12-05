                if type(data[field])=='number' then MaceAI[field]=math.clamp(data[field],0,10000000) end
            end
        end
    end
end
local function maceReward(key,amount,damage)
    local arm=MaceAI.arms[key]
    if not arm then return end
    arm.n=math.min(100000,arm.n+1)
    arm.reward=math.clamp(arm.reward+amount,-20000,20000)
    if damage and damage>0 then arm.damage+=damage;arm.success+=1 end
    MaceAI.dirty=true
end
local function maceFinish(outcome)
    local method=MaceAI.method
    if method and outcome=='miss' then
        maceReward(method,-.95,0)
        MaceAI.misses+=1
        if MaceAI.windVariant and not MaceAI.variantHit then
            local var=MaceAI.variants[MaceAI.windVariant]
            if var then var.reward=math.clamp(var.reward-.85,-5000,5000)end
        end
    end
    MaceAI.windVariant=nil
    MaceAI.variantHit=false
    MaceAI.pearlOrigin=nil
    MaceAI.pearlLastObserved=nil
    MaceAI.pearlDirection=nil
    MaceAI.pearlStartedTick=nil
    MaceAI.chainGlideStart=nil
    MaceAI.chainGlideRocketUsed=nil
    MaceAI.chainGlidePulse=nil
    MaceAI.glideStartedTick=nil
    MaceAI.glideExitReadyTick=nil
    MaceAI.rocketFlightStart=nil
    MaceAI.flightTargetId=nil
    MaceAI.flightLook=nil
    MaceAI.flightFirstGlide=nil
    MaceAI.flightLastScan=nil
    MaceAI.flightSafetyCache=nil
    MaceAI.method=nil
    MaceAI.phase=nil
    MaceAI.target=nil
    MaceAI.startTick=-1000
    MaceAI.stageTick=-1000
end
local function maceSelectVariant()
    local total=1
    for _,v in pairs(MaceAI.variants) do total+=v.n end
    local best,val=nil,-math.huge
    for _,kind in ipairs({'vertical','forward','lateral'}) do
        local arm=MaceAI.variants[kind]
        local score=arm.reward/math.max(1,arm.n)+
            math.sqrt(math.log(total+2)/(arm.n+1))*.74+
            (kind=='vertical' and .16 or 0)
        if score>val then best,val=kind,score end
    end
    return best or 'vertical'
end
local function macePick(allowWind,allowRocket)
    local best,score=nil,-math.huge
    local total=1+(MaceAI.arms.wind.n or 0)+(MaceAI.arms.rocket.n or 0)
    for _,method in ipairs({'wind','rocket'}) do
        if (method=='wind' and allowWind) or (method=='rocket' and allowRocket) then
            local arm=MaceAI.arms[method]
            local mean=arm.reward/math.max(2,arm.n)
            local explore=math.sqrt(math.log(total+3)/(arm.n+1))*.6
            local preference=method=='wind' and .38 or .15
            local val=math.clamp(mean,-2,2)+explore+preference
            if val>score then score,best=val,method end
        end
    end
    return best
end
local function maceBestSlot()
    return slotFor(function(it,def)
        return def.kind=='mace' and it.ench and (it.ench.wind_burst or 0)>0
    end) or slotFor(function(it,def)return def.kind=='mace' end)
end
local function maceAim(target,dt)
    local v=(motion[target.id] and motion[target.id].vel) or Vector3.zero
    local horizontalMotion=Vector3.new(v.X,0,v.Z)
    -- Measured enemy speed is blocks/second, native character velocity is
    -- blocks/tick. Lead fleeing targets by the forecast flight time, not their
    -- current position. Cap prediction across unreliable teleport snapshots.
    return target.feet+horizontalMotion*math.clamp(dt or .20,0,.75)
end
local function maceNearest(current,range)
    local s=Controller.state
    if not s then return current end
    local incumbent,incScore,best,bestScore=nil,math.huge,nil,math.huge
    local phase=MaceAI.phase
    local descending=not s.onGround and (s.vel.Y<-.015 or
        phase=='wind_drop' or phase=='chain_dive' or phase=='rocket_dive')
    for _,candidate in ipairs(World.targets()) do
        if refreshTargetInfo(candidate) then
            sampleVelocity(candidate,os.clock())
            local vel=motion[candidate.id] and motion[candidate.id].vel or Vector3.zero
            local flight=math.clamp((s.pos.Y-candidate.feet.Y)/12,.10,.70)
            local p=maceAim(candidate,flight)
            local horiz=Vector3.new(p.X-s.pos.X,0,p.Z-s.pos.Z).Magnitude
            local vertical=p.Y-s.pos.Y
            local enemyGliding=candidate.model:GetAttribute('Gliding')==true
            -- A downward mace swing can NEVER hit someone flying higher than
            -- the attacker. Do not waste the fall by targeting overhead gliders.
            local reachableY=not descending or vertical<.55
            if reachableY and horiz<(range or 18) and math.abs(vertical)<27 and
                not (descending and enemyGliding and vertical>-.4) then
                local selfLead=math.clamp(flight*20,2,11)
                local predictedMe=s.pos+Vector3.new(s.vel.X,0,s.vel.Z)*selfLead
                local travel=Vector3.new(p.X-predictedMe.X,0,p.Z-predictedMe.Z).Magnitude
                local verticalCost=descending and math.max(0,-vertical)*.15 or math.abs(vertical)*.48
                local score=travel+verticalCost
                if not los(candidate,Controller.eye(),at(candidate),true) then score+=7 end
                if descending and vel.Y>2 and vertical>-1.5 then score+=4 end
                if candidate.id==MaceAI.target or (not MaceAI.target and current and candidate.id==current.id) then
                    incumbent,incScore=candidate,score
                end
                if score<bestScore then best,bestScore=candidate,score end
            end
        end
    end
    -- Substantial hysteresis while the wings are open avoids jittering back
    -- and forth between multiple opponents, then missing all of them.
    local gliding=(phase=='chain_glide' or phase=='rocket_fly' or s.gliding)
    local nearImpact=descending and current and (s.pos.Y-current.feet.Y)<4.1
    local margin=gliding and 5.2 or (nearImpact and .42 or 2.3)
    if incumbent and incScore<=bestScore+margin then return incumbent end
    local chosen=best or incumbent
    if not chosen and current and refreshTargetInfo(current) then
        local dy=current.feet.Y-s.pos.Y
        if not descending or dy<.55 then chosen=current end
    end
    if chosen and MaceAI.target~=chosen.id then extra.maceChain.retargets+=1 end
    return chosen
end

-- Flight pilot: one target per glide segment, slow yaw/pitch changes, and
-- forward wall / roof / void predictions in MC block coordinates.
local function maceFlightTarget(fallback,tick)
    local saved=MaceAI.flightTargetId
    if saved then
        for _,enemy in ipairs(World.targets()) do
            if enemy.id==saved and refreshTargetInfo(enemy) then
                -- Keep the lock while the target is alive and not unreachably far.
                local d=(enemy.feet-Controller.state.pos).Magnitude
                if d<72 then return enemy end
            end
        end
    end
    if tick-(MaceAI.flightLastSwitch or -1000)<15 then return fallback end
    local chosen=maceNearest(fallback,48)
    if chosen and chosen.id~=saved then
        extra.mobility.flightSwitches+=1
        MaceAI.flightTargetId=chosen.id
        MaceAI.flightLastSwitch=tick
        diag('flightLock','Flight target locked '..tostring(chosen.id),1.5)
    end
