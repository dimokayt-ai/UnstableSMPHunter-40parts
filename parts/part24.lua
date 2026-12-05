        if options.learn then Brain.recordAttack(target,charge,canSmash) end
        if extra.telemetryEvent then extra.telemetryEvent(canSmash and 'mace_smash' or 'mace_air_hit',{
            method=MaceAI.lastHitMethod,fall=math.floor(s.fallDistance*100)/100,
            charge=math.floor(charge*100)/100,target=tostring(target.id)}) end
        diag('maceSwing',string.format('Airborne mace %s: fall %.2f, charge %.2f',
            canSmash and 'SMASH' or 'normal',s.fallDistance,charge),.25)
        task.delay(.075,function()pcall(function()Input.setVirtual('attack',false)end)end)
        MaceAI.phase='afterstrike'
        MaceAI.stageTick=tick
    end
    return true
end
local function maceCombat(t,dist,tick,hp,now,smash,blast)
    if not options.maceai or not options.hunt or not t or not Controller.state then return false end
    local s=Controller.state
    local mace=maceBestSlot()
    if not mace then return false end
    local windSlot,windStack=slotFor(function(it)return it.id=='wind_charge' end)
    local pearlSlot,pearlStack=slotFor(function(it)return it.id=='ender_pearl' end)
    local rocketSlot,rocketStack=slotFor(function(it)return it.id=='firework_rocket' end)
    local wingSlot=slotFor(function(it)return it.id=='elytra' end)
    local chestSlot=slotFor(function(it)return it.id=='netherite_chestplate' end)
    local hasWings=Hands.inv.armor and Hands.inv.armor.chest and Hands.inv.armor.chest.id=='elytra'
    local state=MaceAI.phase
    -- In the air, RETARGET without losing the current Wind Burst chain.
    if state and (state=='wind_rise' or state=='wind_drop' or state=='afterstrike' or state=='rebound' or
        state=='rocket_dive' or state=='chain_glide_exit' or
        state=='chain_dive' or state=='pearl_wait' or state=='pearl_wind') then
        local old=t
        t=maceNearest(t,16)
        if t and old and t.id~=old.id then
            target=t
            dist=(t.feet-s.pos).Magnitude
            MaceAI.target=t.id
            diag('maceRetarget','Airborne: choosing closer intercept '..tostring(t.id),.8)
        end
    end
    if state and (tick-MaceAI.startTick>190 or hp<(options.rage and 4.2 or 5.5) or s.inWeb or
        (smash and smash.tt<.28 and smash.separation<3.2)) then
        maceFinish('miss');state=nil
    end
    if not state and hasWings and s.onGround and chestSlot then
        if not mode and equip(chestSlot) then
            if useInstant(Hands.inv.hotbar[chestSlot],realLook()) then
                navMode='MACE: RESTORE ARMOR';return true
            end
        end
        navMode='MACE: ARMOR RESTORE';return true
    end
    if not state then
        -- Falling from any source: don't waste that opportunity chasing a
        -- new wind-charge launch. Land the existing hit with the mace.
        if not s.onGround and not s.gliding and s.vel.Y<-.06 and s.fallDistance>.48 and dist<8.5 then
            MaceAI.phase='wind_drop'
            MaceAI.method='chain'
            MaceAI.target=t.id
            MaceAI.startTick=tick
            MaceAI.stageTick=tick
            state='wind_drop'
        else
            if hp<12 or blast or (smash and smash.tt<.6) or s.inWeb or mode or tick-MaceAI.lastMethod<20 then return false end
            -- The wind-charge launch is the PRIMARY weapon. Do not turn it off
            -- permanently just because earlier trajectories missed.
            local tVelocity=motion[t.id] and motion[t.id].vel or Vector3.zero
            local toward=horizontal(t.feet-s.pos)
            local awaySpeed=Vector3.new(tVelocity.X,0,tVelocity.Z):Dot(toward)
            local hGap=Vector3.new(t.feet.X-s.pos.X,0,t.feet.Z-s.pos.Z).Magnitude
            local enemyAbove=t.feet.Y-s.pos.Y>1.6 or
                (t.model:GetAttribute('Gliding')==true and t.feet.Y>=s.pos.Y) or
                (tVelocity.Y>2.5 and t.feet.Y>s.pos.Y+.5)
            -- A fleeing enemy must be caught by running first; a wind jump
            -- 3 blocks behind a sprinter has virtually zero intercept chance.
            local launchReach=awaySpeed>2.5 and 1.65 or
                (awaySpeed>1.0 and 2.55 or (awaySpeed<-.8 and 5.5 or 4.3))
            local predictedGap=hGap+math.max(0,awaySpeed)*.45
            local windOK=windSlot and windStack and (windStack.count or 0)>0 and
                s.onGround and not enemyAbove and hGap>.75 and
                hGap<launchReach and predictedGap<5.2 and
                math.abs(t.feet.Y-s.pos.Y)<3.8 and
                maceFloorAt(s.pos+horizontal(t.feet-s.pos)*math.clamp(hGap+2,3,7))
            local rarm=MaceAI.arms.rocket
            local rocketTrusted=rarm.n<6 or rarm.reward/math.max(1,rarm.n)>-.8 or
                tick-MaceAI.lastMethod>300
            local rocketOK=options.elytra and rocketTrusted and (wingSlot or hasWings) and
                rocketSlot and rocketStack and (rocketStack.count or 0)>3 and
                dist>13 and dist<37 and hp>16.5 and not s.inWater and
                math.abs(t.feet.Y-s.pos.Y)<8
            -- Pearl-catch is an experiment: the Minecraft trick might NOT be
            -- implemented by this Roblox game's server projectile collision.
            -- Stop after two failed tests rather than burning an entire stack.
            local pcTrials=MaceAI.pearlTests or 0
            local pcWins=MaceAI.pearlSuccess or 0
            local pearlOK=options.pearl and options.elytra and options.restock and
                pearlSlot and pearlStack and (pearlStack.count or 0)>2 and
                windSlot and windStack and (windStack.count or 0)>2 and
                (wingSlot or hasWings) and rocketSlot and s.onGround and
                dist>23 and dist<68 and hp>17 and tick-lastPearl>160 and
                (pcTrials<5 or (pcWins>0 and pcTrials-pcWins<7)) and
                clearDistance(Controller.eye(),Vector3.new(0,1,0),22)>20.5 and
                maceFloorAt(s.pos)
            local method=(pearlOK and 'pearlcatch') or (windOK and 'wind' or (rocketOK and 'rocket' or nil))
            if not method then return false end
            MaceAI.method=method
            MaceAI.phase=method=='wind' and 'wind_charge' or
                (method=='pearlcatch' and 'pearl_cast' or 'rocket_equip')
            MaceAI.target=t.id
            MaceAI.flightTargetId=(method=='rocket' or method=='pearlcatch') and t.id or nil
            MaceAI.flightLook=nil
            MaceAI.startTick=tick
            MaceAI.stageTick=tick
            MaceAI.launches+=1
            MaceAI.rocketsThisAttempt=0
            MaceAI.lastMethod=tick
            MaceAI.lastExploration=now
            state=MaceAI.phase
        end
    end
    if state=='pearl_cast' then
        if not pearlSlot or not pearlStack then maceFinish('miss');return false end
        local toward=horizontal(t.feet-s.pos)
        local dir=(Vector3.new(toward.X*.12,1,toward.Z*.12)).Unit
        if not MaceAI.pearlDirection then MaceAI.pearlDirection=dir end
        dir=MaceAI.pearlDirection
        desiredLook=dir;preciseAim=true
        if not mode and equip(pearlSlot) and angle(realLook(),dir)<math.rad(7) then
