                local sword=slotFor(function(it,def)return def.kind=='sword' end)
                if sword and equip(sword) and desiredLook and angle(realLook(),desiredLook)<math.rad(55) then
                    if beginUse('shield','off','shield',realLook()) then
                        shieldDeadline=tick+math.max(9,math.ceil(smash.tt*20)+10)
                        lastShield=tick
                        extra.diagStats.glideShield+=1
                        diag('glideShield','Facing and raising shield against gliding spear',1)
                    end
                end
            end
            if smash.tt<.40 and (smash.closest or smash.separation)<2.2 and options.panicpearl then
                retreatUntil=tick+12
            end
            return
        end
        if now-extra.lastMaceDodgeAt>.8 then
            extra.diagStats.maceDodges+=1
            extra.lastMaceDodgeAt=now
        end
        local evade={feet=smash.point}
        extra.smashEvade(smash)
        navMode=smash.gliding and 'ELYTRA: INTERCEPT / EVADE' or 'MACE: PREDICT + EVADE'
        if smash.gliding and now-(extra.lastLogTimes.elytraDodge or -1000)>1.8 then
            extra.diagStats.elytraDodge+=1
            diag('elytraDodge',string.format('Glider approaching, ETA %.2fs, separation %.1f',smash.tt,smash.separation),1.8)
        end
        if smash.tt<.65 or smash.separation<2.8 then
            diag('maceUrgent','No trap setup: emergency lateral dodge first',2)
        end
        -- Strafe out of the landing zone WHILE preparing a web, rather than
        -- waiting until the incoming player is too close to equip cobwebs.
        if smash.tt>1.10 and smash.separation<8 and not smash.spear and
            Vector3.new(s.pos.X-smash.point.X,0,s.pos.Z-smash.point.Z).Magnitude>4.8 then
            local tried=trySmashTrap(smash,tick)
            if tried then return end
        end
        if smash.separation<3.7 or smash.tt<.4 then
            -- Let the normal emergency pearl system run when available next tick.
            if options.panicpearl and options.pearl and (hp<15 or smash.tt<.22) and tick-lastPearl>=34 then
                local idx,stack=slotFor(function(it) return it.id=='ender_pearl' end)
                local safe=escapePearl(evade,now)
                if idx and safe then
                    desiredLook=safe
                    preciseAim=true
                    if equip(idx) and angle(realLook(),safe)<math.rad(6) and useInstant(stack,safe) then
                        lastPearl=tick
                        nextPanicPearl=tick+70
                        panicUntil=tick+36
                        extra.diagStats.pearls+=1
                        diag('maceEscape','Emergency pearl from airborne mace',0)
                    end
                end
            end
            return
        end
    end
    -- Trap finishing is handled ahead of mace evasion above.
    if hunger<=16 and hp>10 and not s.inWeb and (not threat or hunger<=8) then
        if tryFood(currentThreat,tick,hunger,hp) then return end
    end
    -- High-priority offensive counter. Otherwise the default shield guard
    -- repeatedly interrupts the axe windup and the enemy never gets hit.
    if options.axebreak and target and target.model:GetAttribute('Using')=='shield'
        and dist<5.4 and hp>10 and not smash and not blast and not s.inWeb then
        desiredLook=aim
        preciseAim=true
        navigate(target,dist,now)
        if dist<3.75 then melee(target,dist,aim,tick) end
        navMode='AXE: BREAK ENEMY SHIELD'
        return
    end
    local imminentMace=smash and not smash.spear and smash.separation<9.5 and smash.tt<2.35
    -- The same mace player can chain wind-charge attacks, including during the
    -- time they briefly swap away from mace. Avoid relaxing the offhand every 2s.
    if imminentMace then
        extra.offhandTotemUntil=math.max(extra.offhandTotemUntil,tick+200)
    end
    if manageOffhand(hp,threat or blast,blast,imminentMace) then
        navMode='equipping offhand'
        return
    end
    -- Preserve totem while hurt, and equip main-hand sword before guarding.
    local incomingWeapon=enemyHeldId(threatActor or target) or ''
    local incomingAxe=incomingWeapon:find('axe',1,true)~=nil
    if options.shield and not incomingAxe and not macePrecaution and (blast or (threat and not exposed) or
        (options.learn and learnedPlan=='guard' and dist<3.7 and not exposed)) and Hands.inv.offhand and Hands.inv.offhand.id=='shield'
        and tick>=shieldRestUntil and tick-lastShield>=8 and hp>11.5 then
        local sword=slotFor(function(it,def) return def.kind=='sword' end)
        if sword and equip(sword) then
            local face=(blast and blastPos) or threatOrigin
            desiredLook=face and aimTo(face+Vector3.new(0,1,0)) or aim
            if desiredLook and angle(realLook(),desiredLook)<math.rad(35) then
                if beginUse('shield','off','shield',realLook()) then
                    lastShield=tick
                    shieldDeadline=blast and tick+30 or tick+math.clamp(math.floor(dist*1.9),7,15)
                    navMode='guard'
                end
            end
        end
        return
    end

    if options.gapple and hp<14.7 and not s.inWeb and hunger>9 then
        -- Before eating, switch to the totem; it cannot be swapped mid-consumption.
        if options.totem and Hands.inv.offhand and Hands.inv.offhand.id~='totem_of_undying' then
            local available=slotFor(function(it) return it.id=='totem_of_undying' end)
            if available and manageOffhand(hp,false,false,true) then
                fleeFrom(currentThreat,true)
                navMode='HEAL: EQUIP TOTEM'
                return
            end
        end
        local healing=slotFor(function(it) return it.id=='golden_apple' or it.id=='enchanted_golden_apple' end)
        if healing then
            -- Retreat even while an apple is being eaten; don't run into attackers.
            fleeFrom(currentThreat,true)
            if equip(healing) and (dist>5.5 or hp<8.5) and not smashUrgent then
                beginUse('heal','main',Hands.held().id,realLook())
            end
            return
        end
    end

    if blast and blastDist<8 then
        fleeFrom(currentThreat,true)
        navMode='TNT: EVASIVE MOVEMENT'
        if blastDist<5 then return end
    end
    if tick<panicUntil then
        fleeFrom(currentThreat,true)
        navMode='ESCAPING AFTER PEARL'
        return
    end
    if extra.maceAI.combat(target,dist,tick,hp,now,smash,blast) then return end
    if tick<retreatUntil and dist<9 then
        fleeFrom(currentThreat,false)
        if hp<13 then return end
    else
        navigate(target,dist,now)
        if (s.hCollide or stuckCount>0) and pitRescue(target,dist,tick,now) then return end
    end
    if options.learn and not s.inWeb and hp>12 and not smash and not blast and dist<4.7 then
        if learnedPlan=='flank' then
            local to=horizontal(target.feet-s.pos)
            local right=Vector3.new(-to.Z,0,to.X)
