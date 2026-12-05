    if emergency and (mode=='heal' or mode=='bow' or mode=='shield' or mode=='food') then stopUse(mode=='bow') end
    local smashUrgent=smash and smash.separation<(options.rage and 9.0 or 8.0) and smash.tt<(options.rage and 1.38 or 1.10)
    if smashUrgent then
        diag('maceIncoming',string.format('Predicted mace/spear ETA %.2fs, miss distance %.1f, altitude %.1f',
            smash.tt,smash.separation,smash.elevation),.8)
        if mode and mode~='instant' then stopUse(mode=='bow') end
        -- MOVE BEFORE any cobweb equipping, offhand swapping or aim adjustment.
        local didMove=extra.smashEvade(smash)
        if didMove and smash.tt<(options.rage and 1.38 or 1.02) and smash.separation<(options.rage and 8.4 or 6.4) then
            if options.rage then extra.rage.earlyDodge+=1 end
            extra.trapBatch=nil
            navMode=smash.spear and 'URGENT: DODGE FLYING SPEAR' or 'URGENT: DODGE MACE IMPACT'
            return -- Do not undo the lateral movement by retreat, bow or cobweb.
        end
    end
    if mode=='instant' then
        if tick-modeStart>=2 then stopUse() end
        return
    end
    if extra.trapBatch and tick-extra.trapBatch.start<42 and
        not smashUrgent and not (smash and smash.spear and smash.tt<1.35) and not emergency then
        if trySmashTrap(smash,tick) then return end
    elseif extra.trapBatch and smashUrgent then
        -- Do not freeze to complete an outdated web field during a lethal dive.
        extra.trapBatch=nil
    end
    if emergency and tick-lastPearl>=34 and tick>=nextPanicPearl and not mode then
        local slot,stack=slotFor(function(it) return it.id=='ender_pearl' end)
        local dir=escapePearl(currentThreat,now)
        if slot and dir then
            fleeFrom(currentThreat,true)
            desiredLook=dir
            preciseAim=true
            if equip(slot) and angle(realLook(),dir)<math.rad(5) then
                if useInstant(stack,dir) then
                    extra.diagStats.pearls+=1
                    diag('panic','Emergency escape pearl',0)
                    lastPearl=tick
                    nextPanicPearl=tick+70
                    lastPanicAt=now
                    panicUntil=tick+38
                    navMode='EMERGENCY PEARL ESCAPE'
                end
            end
            return
        end
    end
    -- No detection by proximity: only a real web physics state may trigger escape.
    if s.inWeb and options.webs then
        if webEscape(tick) then return end
    else
        webSince=-1000
        if extra.webMining then
            pcall(function()Input.setVirtual('attack',false)end)
            extra.webMining=false
        end
    end

    if stepFoodMode(currentThreat,tick) then return end
    -- Exclusive mace kit: never fall back to sword, bow, axe, webs, or disc
    -- for offensive damage. Emergency survival and native restock still run.
    if options.maceai and options.macefocus then
        if mode=='shield' or mode=='bow' then stopUse(mode=='bow') end
        if mode=='heal' then
            if tick-modeStart>=36 or hp>=19.5 or s.inWeb then stopUse() end
            fleeFrom(currentThreat,true)
            navMode='MACE: RECOVER HEALTH';return
        end
        if options.totem and not mode and hp<14.6 and not extra.maceAI.phase and Hands.inv.offhand and
            Hands.inv.offhand.id~='totem_of_undying' then
            if manageOffhand(hp,threat,false,true) then
                navMode='MACE: EQUIP TOTEM';return
            end
        end
        if options.gapple and hp<(options.rage and 8.5 or 10.6) and not s.inWeb and not mode then
            local apple=slotFor(function(it)return it.id=='golden_apple' or it.id=='enchanted_golden_apple'end)
            if apple then
                fleeFrom(currentThreat,true)
                if equip(apple) and (dist>5 or hp<7.4) then beginUse('heal','main',Hands.held().id,realLook()) end
                navMode='MACE: EMERGENCY APPLE';return
            end
        end
        -- Sneaking / stalled targets need an immediate close-range finisher.
        -- Checking after maceCombat caused a new wind-charge attempt to reset
        -- the timer before a single melee hit could ever happen.
        if options.rage and not extra.maceAI.phase and
            extra.rageMelee(target,dist,tick,hp,smash) then return end
        if extra.maceAI.combat(target,dist,tick,hp,now,smash,blast) then return end
        -- Position for the NEXT real wind-charge launch. Swinging a sword is
        -- not used as an emergency 'attack' in this set, per user kit intent.
        if not mode then local ms=extra.maceAI.bestSlot();if ms then equip(ms)end end
        if tick<retreatUntil and hp<10 then fleeFrom(currentThreat,true)
        else
            navigate(target,dist,now)
            if wants.sprint and wants.forward and not wants.back and
                dist>5.8 and dist<90 and not s.inWeb and not s.inWater and not s.gliding and
                (tonumber(player:GetAttribute('Food')) or 20)>6 and
                s.onGround and s.jumpDelay==0 and
                not smashUrgent and not emergency and
                clearDistance(s.pos+Vector3.new(0,.65,0),horizontal(target.feet-s.pos),3.4)>3.05 then
                wants.jump=true
                if tick-extra.mobility.lastHopTick>8 then
                    extra.mobility.sprintHops+=1
                    extra.mobility.lastHopTick=tick
                end
            end
        end
        if s.onGround and wants.forward then
            local travel=horizontal(target.feet-s.pos)
            local feetAhead=s.pos+travel*3.4
            local currentFloor=World.blockRay(s.pos+Vector3.new(0,.55,0),-Vector3.yAxis,4.8,{'Solid'})
            local nextFloor=World.blockRay(feetAhead+Vector3.new(0,1.25,0),-Vector3.yAxis,8.5,{'Solid'})
            if currentFloor and (not nextFloor or nextFloor.pos.Y<currentFloor.pos.Y-3.5) then
                wants.forward=false;wants.sprint=false;wants.jump=false
                -- Seek a safe flank; do not jump off a cliff just to reach a player.
                for _,side in ipairs({1,-1}) do
                    local flank=Vector3.new(-travel.Z,0,travel.X)*side
                    local spot=s.pos+flank*2.8
                    local floor=World.blockRay(spot+Vector3.new(0,1.0,0),-Vector3.yAxis,5.8,{'Solid'})
                    if floor and floor.normal.Y>.58 and
                        clearDistance(s.pos+Vector3.new(0,.9,0),flank,2.9)>2.6 then
                        steer(flank);wants.jump=false;break
                    end
                end
                extra.mobility.groundEdgeStops+=1
                navMode='MACE: EDGE AVOIDANCE / SAFE DETOUR'
                return
            end
        end
        navMode='MACE FOCUS: SPRINT JUMP / PREPARE AIR ATTACK'
        return
    end
    -- Offhand item is a persistent stance, not an occasional defense reaction.
    -- Respect low-HP totem safety before starting any new offensive action.
    if not mode and not s.inWeb and not emergency and not (smash and smash.tt<.52) then
