        if manageOffhand(hp,threat,blast,false) then
            navMode=hp<14.7 and 'EQUIP TOTEM FOR HEAL' or 'RESTORE DEFAULT SHIELD'
            return
        end
    end
    -- Do not keep raising OUR shield while an enemy is blocking: that creates
    -- the observed oscillation sword/axe/sword/axe without any landed strike.
    if options.axebreak and target and target.model:GetAttribute('Using')=='shield'
        and dist<6 and hp>10 and not smash and not blast and mode=='shield' then
        stopUse()
        shieldRestUntil=tick+32
        diag('shieldBreakEngage','Dropping our guard to break the enemy shield with axe',1)
    end
    if mode=='heal' then
        fleeFrom(currentThreat,true)
        if tick-modeStart>=36 or hp>=19.7 or s.inWeb then stopUse() end
        return
    end
    if mode=='shield' then
        local incomingWeapon=enemyHeldId(threatActor or target) or ''
        if hp<14.7 or incomingWeapon:find('axe',1,true) or
            (exposed and not blast and not smash and (not threatActor or threatActor.id==target.id)) then
            stopUse()
            shieldRestUntil=tick+18
        elseif tick-modeStart>3 and (not Hands.using or Hands.using.kind~='shield') then
            stopUse() -- Guard failed (a bow/pearl was used instead); fix weapon next tick.
        elseif tick>=shieldDeadline or hp<=11.5 or (not threat and not blast and tick-modeStart>6) then
            stopUse()
            shieldRestUntil=tick+5
        else
            -- TNT faces the blast, not the player; retain block while retreating.
            if smash and smash.spear then extra.smashEvade(smash) else fleeFrom(currentThreat,false) end
            local face=(smash and smash.spear and at(smash.enemy)) or (blast and blastPos) or threatOrigin
            if face then desiredLook=aimTo(face+Vector3.new(0,1,0)) or desiredLook end
            navMode=blast and 'TNT: SHIELD + DODGE' or 'SHIELD BLOCK'
            return
        end
    end
    if mode=='bow' and extra.trapVictimId==target.id and now-extra.trapVictimSince<5 and
        extra.Physics.webAt(target.feet+Vector3.new(0,.4,0)) then
        stopUse()
        mode=nil
        diag('trapInterruptBow','Bow canceled: trapped enemy needs sword finish',0)
    end
    if mode=='bow' then
        local native=Hands.using
        if native and native.kind~='bow' then
            stopUse(true)
            extra.bowState.failedStarts+=1
            extra.bowState.retryAt=tick+9
            navMode='BOW: WRONG HELD ITEM / RETRY'
            diag('bowStartFailed','Native use opened '..tostring(native.kind)..' instead of bow',2)
            return
        end
        local actualTicks=native and native.kind=='bow' and tick-native.start or 0
        extra.bowState.lastTicks=actualTicks
        extra.bowState.lastCharge=Combat.bowPower(actualTicks)
        if (not native or native.kind~='bow') and tick-modeStart>6 then
            stopUse(true)
            extra.bowState.failedStarts+=1
            extra.bowState.retryAt=tick+10
            navMode='BOW: NATIVE DRAW FAILED / RETRY'
            diag('bowStartFailed','No actual game bow draw after 6 ticks',2)
            return
        end
        -- Do not fire weak arrows when a melee fighter or mace threatens us.
        if hp<11.5 or (threatActor and (threatActor.feet-s.pos).Magnitude<6.1) or
            (smash and smash.tt<1.45 and smash.separation<9) then
            stopUse(true)
            if smash then extra.smashEvade(smash) end
            retreatUntil=tick+13
            navMode='BOW: CANCEL / SURVIVE'
            return
        end
        -- Keep moving while charging. Otherwise a bow draw is a stationary
        -- target for sword, spear and mace attacks.
        if dist>10 and not smash and not s.inWeb then
            local away=horizontal(s.pos-target.feet)
            local side=Vector3.new(-away.Z,0,away.X)
            local sign=((tick//34)%2==0) and 1 or -1
            local move=horizontal(side*sign*.92+away*.34)
            if move.Magnitude>.01 and clearDistance(s.pos+Vector3.new(0,.85,0),move,2.4)>1.7
                and not extra.webLineBlocked(s.pos,s.pos+move*1.8,1.8) then
                local safe=World.blockRay(s.pos+move*1.25+Vector3.new(0,1.7,0),Vector3.new(0,-1,0),4.0,{'Solid'})
                if safe and safe.normal.Y>.62 then steer(move) end
            end
        end
        local d,n,clear=bowAim(target)
        if d then desiredLook=d;preciseAim=true end
        local error=d and angle(realLook(),d) or math.huge
        local ready=native and native.kind=='bow' and Combat.bowPower(actualTicks)>=.995
        if ready and d and clear and error<math.rad(3.2) then
            stopUse(false)
            extra.bowState.shots+=1
            diag('bowShot',string.format('Real fully charged bow shot; draw %d ticks, angle %.1f°',actualTicks,math.deg(error)),.1)
            navMode='BOW: FULL-POWER SHOT'
        elseif actualTicks>70 then
            stopUse(true)
            extra.bowState.retryAt=tick+10
            navMode='BOW: CANCEL NO SAFE SHOT'
            diag('bowCancel',string.format('No clear aim after %d ticks; preserving arrow',actualTicks),1)
        else
            navMode=string.format('BOW: DRAW %d%% / %dt%s',math.floor(extra.bowState.lastCharge*100),actualTicks,clear and '' or ' / blocked')
        end
        return
    end

    if macePrecaution and options.totem and Hands.inv.offhand and
        Hands.inv.offhand.id~='totem_of_undying' then
        local busy=manageOffhand(hp,true,false,true)
        if busy then
            fleeFrom(smash and {feet=smash.point} or target,true)
            navMode='MACE: PRE-EQUIP TOTEM'
            diag('maceTotem','Keeping totem in offhand vs. overhead smash',3)
            return
        end
    end
    -- A webbed mace attacker cannot perform a falling smash. Finish them first.
    -- However, a DIFFERENT incoming falling player still takes priority.
    if not (smash and smash.enemy and smash.enemy.id~=target.id and smash.separation<4.6 and smash.tt<1.1)
        and not emergency and trapFinisher(target,dist,tick,now) then
        diag('webFinish','Holding position on trapped mace opponent',3)
        return
    end
    local learnedAirLosses=0
    if options.learn and smash then
        local knownStyle=smash.spear and 'elytra_spear' or
            (smash.gliding and 'elytra_mace' or 'mace')
        learnedAirLosses=math.min(3,Brain.styleEntry(knownStyle).deaths or 0)
    end
    if smash and smash.separation<8+learnedAirLosses*.8 and
        smash.tt<1.8+learnedAirLosses*.15 then
        if smash.spear then
            -- Lateral escape + real shield facing the incoming spear.
            extra.smashEvade(smash)
            desiredLook=aimTo(at(smash.enemy)) or desiredLook
            preciseAim=true
            navMode='ELYTRA SPEAR: SIDE DODGE / SHIELD'
            diag('glideSpear',string.format('Spear glide %.1f blocks, hit ETA %.2fs',smash.closest or smash.separation,smash.tt),1.2)
            if options.shield and hp>10.5 and Hands.inv.offhand and Hands.inv.offhand.id=='shield' then
