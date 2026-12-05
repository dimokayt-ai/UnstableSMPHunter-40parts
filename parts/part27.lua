            MaceAI.phase='rocket_dive';MaceAI.stageTick=tick;return true
        end
        if not MaceAI.rocketFlightStart then MaceAI.rocketFlightStart=tick end
        local elapsed=tick-MaceAI.rocketFlightStart
        local hGap=Vector3.new(t.feet.X-s.pos.X,0,t.feet.Z-s.pos.Z).Magnitude
        local hSpeed=Vector3.new(s.vel.X,0,s.vel.Z).Magnitude
        local lead=math.clamp(hGap/math.max(.1,hSpeed*20),.15,.72)
        local future=maceAim(t,lead)
        local v=Vector3.new(future.X-s.pos.X,0,future.Z-s.pos.Z)
        local gap=v.Magnitude
        local alt=s.pos.Y-t.feet.Y
        local tilt=alt<5 and .52 or (alt>13 and -.08 or .15)
        if gap<9 and alt>7 then tilt=-.12 end
        local raw=gap>.2 and (v.Unit+Vector3.new(0,tilt,0)).Unit or realLook()
        local look=maceStableFlightLook(raw,tick)
        desiredLook=look;preciseAim=true
        if MaceAI.rocketsThisAttempt<1 and s.rocketTicks<2 and
            rocketSlot and rocketStack and rocketStack.count>0 and elapsed<32 and not mode then
            if equip(rocketSlot) and angle(realLook(),look)<math.rad(14) then
                if useInstant(rocketStack,look) then
                    MaceAI.rocketLaunches+=1;MaceAI.rocketsThisAttempt+=1
                    MaceAI.glideRocketAt=tick
                end
            end
            navMode='MACE: ROCKET ACCELERATION TOWARD TARGET';return true
        end
        if not mode and tick-(MaceAI.glideRocketAt or -1000)>=4 then
            local ms=maceBestSlot()
            if ms then equip(ms) end
        end
        local exitLead=math.clamp(hSpeed*15+3,6.2,19)
        local intercept=elapsed>=12 and gap<exitLead and alt>4.2
        local landingOK=maceFloorAt(s.pos+Vector3.new(s.vel.X,0,s.vel.Z)*8)
        local emergency=alt<1.8 and s.vel.Y<-.16 and landingOK
        if intercept or emergency or elapsed>(options.rage and 118 or 93) then
            MaceAI.phase='rocket_dive';MaceAI.stageTick=tick
            navMode='MACE: ROCKET INTERCEPT / PREPARE DIVE';return true
        end
        navMode='MACE: FLY TOWARD ENEMY / PRESERVE ALTITUDE';return true
    elseif state=='rocket_dive' then
        if not hasWings and s.gliding then
            navMode='MACE: WAIT FOR NATIVE GLIDE EXIT'
            return true
        end
        if hasWings then
            if not chestSlot then maceFinish('miss');return false end
            if not mode and equip(chestSlot) then
                if useInstant(Hands.inv.hotbar[chestSlot],realLook()) then
                    navMode='MACE: ROCKET GLIDE EXIT / RESTORE ARMOR';return true
                end
            end
            navMode='MACE: ROCKET WAIT ARMOR SWAP';return true
        end
        local ms=maceBestSlot()
        if ms and not mode and not equip(ms) then
            navMode='MACE: ROCKET DIVE / TAKE MACE';return true
        end
        MaceAI.phase='wind_drop';MaceAI.stageTick=tick;state='wind_drop'
    end
    if state=='afterstrike' then
        local confirmed=Controller.tickCount-(extra.maceChain.lastConfirmedTick or -1000)<12
        if not s.onGround and s.vel.Y>.045 and confirmed then
            -- This is an actual Wind Burst rise. Keep airborne target selection,
            -- retain the current tactic and look for the next enemy.
            MaceAI.phase='rebound';MaceAI.stageTick=tick
            extra.maceChain.launches+=1
            MaceAI.method='chain'
            navMode='MACE: WIND BURST / NEXT VICTIM'
            return true
        end
        if tick-MaceAI.stageTick>7 or s.onGround then
            MaceAI.phase='wind_drop';state='wind_drop'
        else
            navMode='MACE: WAIT SERVER HIT';return true
        end
    end
    if state=='wind_drop' then
        t=maceNearest(t,21)
        if not t then
            if s.onGround then maceFinish('miss') end
            return true
        end
        -- Only fall onto players BELOW us, never aim at gliders overhead.
        if t.feet.Y>s.pos.Y+.5 then
            if s.onGround then maceFinish('miss') end
            navMode='MACE: HIGH ENEMY / SKIP OVERHEAD TARGET'
            return true
        end
        local delta=s.pos.Y-t.feet.Y
        local vy=math.max(.11,-s.vel.Y)
        local eta=math.clamp((delta-1.10)/vy/20,.10,.70)
        maceSteer(t,eta)
        local distance=(maceAim(t,.07)-s.pos).Magnitude
        if not mode then
            local ms=maceBestSlot()
            if ms then equip(ms) end
        end
        if not s.onGround and s.vel.Y<-.018 then
            local old=MaceAI.phase
            maceStrike(t,distance,tick)
            if MaceAI.phase=='afterstrike' and old~='afterstrike' then
                navMode='MACE: FALLING SMASH / WIND BURST';return true
            end
        end
        if s.onGround and tick-MaceAI.stageTick>3 then
            maceFinish('miss');return false
        end
        if tick-MaceAI.startTick>148 then maceFinish('miss');return false end
        navMode='MACE: PREDICTED FALL / NEAREST TARGET';return true
    end
    return false
end


MaceAI.save=maceSave
MaceAI.reward=maceReward
MaceAI.combat=maceCombat
MaceAI.bestSlot=maceBestSlot
end

local function tryBuffs(tick)
    if not options.buffs or not alive() then return false end
    local plan=extra.buffPlan
    if plan and plan.phase=='consuming' then
        local since=tick-(plan.usedTick or tick)
        local effect=activeEffects()[plan.effect]
        local applied=effect and (tonumber(effect.ticks) or 0)>0
        if since>=6 and (applied or since>32 or not (Hands.inv.hotbar[9] and
            Hands.inv.hotbar[9].id=='splash_potion' and Hands.inv.hotbar[9].potion==plan.potion)) then
            if applied then
                diag('buffConfirmed',plan.potion..' applied, ticks '..tostring(effect.ticks),0)
                extra.buffConfirm[plan.effect]=effect.ticks
            end
            plan.phase='restore'
        end
        return false
    end
    if not clearToBuff() then return false end
    if os.clock()-extra.lastBuffAt<3.5 then return false end
    local potion,effect,slot=missingBuff()
    if not potion then return false end
    if plan and plan.phase=='ready' then
        if plan.potion~=potion then
            plan.phase='restore'
            return false
        end
        slot=9
    end
    if not slot then return false end
    local stack=Hands.inv.hotbar[slot]
    if not stack or stack.id~='splash_potion' or stack.potion~=potion then return false end
    desiredLook=Vector3.new(0,-1,0)
    preciseAim=true
    navMode='BUFF: '..potion..' (safe area)'
    if equip(slot) and angle(realLook(),desiredLook)<math.rad(14) then
        if useInstant(stack,desiredLook) then
            extra.lastBuffAt=os.clock()
            extra.potionStats.used+=1
            diag('buffUse','Using '..potion..' only after effect expired, no enemies nearby',0)
            if plan and plan.phase=='ready' then
                plan.phase='consuming'
                plan.usedTick=tick
            end
        end
    end
    return true
end
local function tryFood(t,tick,food,hp)
