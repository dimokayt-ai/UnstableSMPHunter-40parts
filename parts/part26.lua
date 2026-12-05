        if p then t=p;target=p;MaceAI.target=p.id end
        if not t then return true end
        local h=horizontal(t.feet-s.pos)
        local hGap=Vector3.new(t.feet.X-s.pos.X,0,t.feet.Z-s.pos.Z).Magnitude
        local mySpeed=Vector3.new(s.vel.X,0,s.vel.Z).Magnitude
        local flightTime=math.clamp(hGap/math.max(.12,mySpeed*20),.15,.72)
        local future=maceAim(t,flightTime)
        local delta=Vector3.new(future.X-s.pos.X,0,future.Z-s.pos.Z)
        local gap=delta.Magnitude
        local alt=s.pos.Y-t.feet.Y
        if not s.gliding then
            -- Wings are equipped but native flight has not yet started.
            -- NEVER decide to exit based on low altitude before a real glide.
            if tick-MaceAI.stageTick>32 or s.vel.Y<-.60 and alt<2 then
                extra.mobility.glideFailures+=1
                MaceAI.phase='chain_glide_exit';MaceAI.stageTick=tick
                navMode='MACE: GLIDE ABORT / RESTORE CHEST';return true
            end
            wants.jump=(tick%4>=2)
            desiredLook=maceStableFlightLook(delta.Magnitude>.1 and
                (delta.Unit+Vector3.new(0,.16,0)).Unit or realLook(),tick)
            preciseAim=true
            navMode='MACE: WAIT FOR ACTUAL ELYTRA GLIDE';return true
        end
        if not MaceAI.glideStartedTick then
            MaceAI.glideStartedTick=tick
            diag('maceGlideConfirmed','Native Controller.state.gliding=true',.2)
        end
        local glideTicks=tick-MaceAI.glideStartedTick
        local exitLead=math.clamp(mySpeed*16+3.0,6.8,19)
        -- Swapping armor and reselecting the mace requires about 10-14 native
        -- ticks. Start that sequence near the real INTERCEPT, not as soon as
        -- elytra is worn. Never exit just because a distant target is lower.
        local intercept=gap<=exitLead and alt>4.2 and glideTicks>=7
        local landingOK=maceFloorAt(s.pos+Vector3.new(s.vel.X,0,s.vel.Z)*8)
        local emergency=alt<1.75 and s.vel.Y<-.15 and glideTicks>=4 and landingOK
        local timeout=glideTicks>(options.rage and 110 or 85)
        if intercept or emergency or timeout then
            if timeout then extra.mobility.glideFailures+=1 end
            MaceAI.phase='chain_glide_exit';MaceAI.stageTick=tick
            MaceAI.glideExitReadyTick=tick
            diag('maceGlideExit',string.format('Exit at gap %.1f / altitude %.1f / flight %dt',gap,alt,glideTicks),.3)
            navMode=intercept and 'MACE: CLOSING IN / ARMOR THEN MACE' or 'MACE: EMERGENCY GLIDE EXIT'
            return true
        end
        -- Native elytra steering is CAMERA look. Do not pitch straight down
        -- while still dozens of blocks from the target.
        if gap>.25 then
            local tilt=alt<5.7 and .36 or (alt>13 and -.08 or .06)
            if gap<8 and alt>8 then tilt=-.12 end
            desiredLook=maceStableFlightLook((delta.Unit+Vector3.new(0,tilt,0)).Unit,tick)
            preciseAim=true
        end
        if gap>11 and alt>3.0 and glideTicks>6 and
            not MaceAI.chainGlideRocketUsed and rocketSlot and rocketStack and
            rocketStack.count>0 and s.rocketTicks<2 and not mode then
            if equip(rocketSlot) and angle(realLook(),desiredLook or realLook())<math.rad(15) then
                if useInstant(rocketStack,desiredLook or realLook()) then
                    MaceAI.chainGlideRocketUsed=true
                    MaceAI.glideRocketAt=tick
                    extra.mobility.glideRockets+=1
                    diag('maceGlideRocket','Verified glider boosting toward predicted target',.5)
                end
            end
            navMode='MACE: BOOST TOWARD TARGET / KEEP ELYTRA';return true
        end
        -- Once the rocket-use input has completed, put the mace in our hands
        -- *while gliding* so it is already charged before the dive.
        if not mode then
            local ms=maceBestSlot()
            if ms and tick-(MaceAI.glideRocketAt or -1000)>=4 then equip(ms) end
        end
        navMode='MACE: TRACK TARGET / STAY GLIDING';return true
    elseif state=='chain_glide_exit' then
        if not hasWings and not s.gliding then
            MaceAI.phase='chain_dive';MaceAI.stageTick=tick
            state='chain_dive'
        elseif not hasWings then
            -- Chestplate is already on; native physics will clear Gliding
            -- on the next tick. Do not abort merely because chestSlot vanished.
            navMode='MACE: CHEST ON / WAIT FOR GLIDE TO END'
            return true
        else
            if not chestSlot then
                extra.mobility.glideFailures+=1
                maceFinish('miss');return false
            end
            if not mode and equip(chestSlot) then
                if useInstant(Hands.inv.hotbar[chestSlot],realLook()) then
                    extra.mobility.glideExits+=1
                    diag('maceArmorRestore','Elytra off, chestplate on before mace impact',1)
                end
            end
            if tick-MaceAI.stageTick>36 then
                extra.mobility.glideFailures+=1
                maceFinish('miss')
            end
            navMode='MACE: WAIT FOR CHESTPLATE SERVER CONFIRMATION';return true
        end
    end
    if state=='chain_dive' then
        if s.gliding or hasWings then
            MaceAI.phase='chain_glide_exit';MaceAI.stageTick=tick
            return true
        end
        -- Do not leave this state until the mace is visibly held: otherwise
        -- the bot falls with the elytra/chestplate in its hand and misses.
        local ms=maceBestSlot()
        if ms and not mode and not equip(ms) then
            navMode='MACE: ARM MACE DURING FREEFALL';return true
        end
        MaceAI.phase='wind_drop';MaceAI.stageTick=tick
        state='wind_drop'
    end
    if state=='rocket_equip' then
        if not hasWings then
            if not wingSlot then maceFinish('miss');return false end
            if not mode and equip(wingSlot) then
                if useInstant(Hands.inv.hotbar[wingSlot],realLook()) then MaceAI.stageTick=tick end
            end
            navMode='MACE: EQUIP ELYTRA';return true
        end
        MaceAI.phase='rocket_takeoff';MaceAI.stageTick=tick;state='rocket_takeoff'
    end
    if state=='rocket_takeoff' then
        maceSteer(t,.8)
        if s.gliding then MaceAI.phase='rocket_fly';MaceAI.stageTick=tick;return true end
        if s.onGround then
            wants.jump=true;navMode='MACE: ROCKET TAKEOFF'
        else
            if not MaceAI.takeoffRelease or MaceAI.takeoffRelease<MaceAI.stageTick then
                wants.jump=false;MaceAI.takeoffRelease=tick
            else
                wants.jump=true
            end
            navMode='MACE: OPEN ELYTRA'
        end
        if tick-MaceAI.stageTick>30 then maceFinish('miss') end
        return true
    elseif state=='rocket_fly' then
        local locked=maceFlightTarget(t,tick)
        if locked then t=locked;target=locked;MaceAI.target=locked.id end
        if not s.gliding then
