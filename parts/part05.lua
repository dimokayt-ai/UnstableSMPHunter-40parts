            for attempts=1,3 do
                -- Stop if another interaction moved our source, or if a
                -- protected weapon/consumable appeared in the destination.
                local sourceNow=Hands.inv.inventory[src]
                if not sourceNow or sourceNow.id~=item.id then break end
                local destNow=Hands.inv.hotbar[dst]
                if destNow and destNow.id==item.id and (destNow.count or 1)>0 then complete=true;break end
                if options.macefocus and destNow and (destNow.count or 1)>0 and extra.maceCoreIds[destNow.id] then break end
                -- Avoid issuing more than one Action event per frame.
                while running and tokens<1 do task.wait(.035) end
                if not running then break end
                send({a='inv',op='key',slot=src+10,target=dst})
                task.wait(.32)
                if Hands.inv.hotbar[dst] and Hands.inv.hotbar[dst].id==item.id then
                    complete=true
                    break
                end
                -- If state changed while packets were in flight, do not repeat swaps.
                if not Hands.inv.inventory[src] or Hands.inv.inventory[src].id~=item.id then break end
            end
            if complete then
                extra.diagStats.rests+=1
                if kind=='mace wind charges' then
                    extra.mobility.windRestocks=(extra.mobility.windRestocks or 0)+1
                    diag('windRestock','Wind charges loaded from backpack into stable slot '..dst,0)
                end
                if kind=='food' then extra.foodRestoreSlot=src;extra.foodRestoreHotbar=dst
                elseif kind=='restore food slot' then extra.foodRestoreSlot=nil
                elseif kind=='emergency pearls' then
                    extra.webRestocks+=1
                    diag('pearlRestock','Recovered pearls from backpack',0)
                elseif kind=='buff load' and extra.buffPlan then
                    extra.buffPlan.phase='ready'
                elseif kind=='buff restore' then
                    extra.potionStats.restored+=1
                    extra.buffPlan=nil
                end
                diag('restock',kind..' done',0)
            else
                if kind=='buff load' then extra.buffPlan=nil end
                diag('restockFail',kind..' not acknowledged',0)
            end
        end)
        pcall(function() if extra.InventoryUI.isOpen() then extra.InventoryUI.close() end end)
        if not ok then diag('inventoryError',tostring(err),0) end
        extra.lastRestockAt=os.clock()
        extra.restockBusy=false
    end)
end

local function manageOffhand(hp, threat, explosive, forceTotem)
    if not (options.shield or options.totem) or mode then return false end
    local off=Hands.inv.offhand
    local offId=off and off.id
    local tick=Controller.tickCount
    -- A falling mace can one-shot at full health. Override the swap cooldown
    -- when the attack is imminent; otherwise preserve the normal shield stance.
    if tick-lastSwap<(forceTotem and 5 or 35) then return false end
    -- Default offhand is shield. A predicted lethal mace drop takes precedence:
    -- unlike an ordinary sword hit, its damage can exceed full health.
    local healing=options.gapple and hp<14.7 and not (Controller.state and Controller.state.inWeb)
        and slotFor(function(it) return it.id=='golden_apple' or it.id=='enchanted_golden_apple' end)~=nil
    local dangerHP=hp<=14.4
    if dangerHP or healing or mode=='heal' or forceTotem then
        -- Remain in the defensive stance while the attacker can wind-charge
        -- back into another mace smash. The old 48-tick hold caused continuous
        -- totem/shield swaps every 2-4 seconds, wasting the reaction window.
        extra.offhandTotemUntil=math.max(extra.offhandTotemUntil,
            tick+(forceTotem and 200 or 55))
    end
    local need
    if options.totem and (dangerHP or healing or forceTotem or tick<extra.offhandTotemUntil) then
        need='totem_of_undying'
    elseif options.shield then
        need='shield'
    elseif options.totem then
        need='totem_of_undying'
    end
    if not need or offId==need then return false end
    local slot=slotFor(function(it) return it.id==need end)
    if not slot then
        diag('offhandMissing','No hotbar slot for '..need,5)
        return false
    end
    if not equip(slot) then return true end
    if swapOffhand(slot) then
        lastOffhandWish,lastOffhandTick=need,tick
        diag('offhand',need=='shield' and 'Shield in offhand (default)' or 'Totem in offhand (healing/low HP)',2)
        return true
    end
    return false
end

local function refreshTargetInfo(t)
    if not t or not t.model or not t.model.Parent then return false end
    if not t.model:GetAttribute('Alive') then return false end
    local feet = World.feet(t.model)
    if not feet then return false end
    t.feet = feet
    t.height = World.height(t.model)
    t.width = World.width(t.model)
    return true
end
local function sampleVelocity(t, now)
    if not t then return Vector3.zero end
    local m = motion[t.id]
    if not m then
        m = {pos=t.feet,time=now,vel=Vector3.zero}
        motion[t.id] = m
        return Vector3.zero
    end
    local dt = now - m.time
    if dt > .028 then
        local newVel = (t.feet-m.pos)/dt
        local moved=(t.feet-m.pos).Magnitude
        if moved>math.max(11,dt*62) and dt<.5 then
            -- Replicated ender-pearl arrival: snap to the NEW position immediately.
            m.teleportAt=now
            m.teleportPos=t.feet
            if target and target.id==t.id then
                lastTeleportChase=now
                lockedTargetId=t.id
            end
            m.vel=Vector3.zero
        elseif newVel.Magnitude < 82 then
            local factor = 1-math.exp(-dt*8)
            m.vel = m.vel:Lerp(newVel,math.clamp(factor,.1,.55))
        else
            m.vel = Vector3.zero
        end
        m.pos, m.time = t.feet,now
    end
    if m.vel.Magnitude > 46 then return m.vel.Unit*46 end
    return m.vel
end
-- BATTLE MEMORY / opponent imitation. Real event data, never client-invented kills.
-- Files live in the executor's writable folder; the bot never sends them to the internet.
local Brain={file='UnstableSMPFFA_brain.json',dirty=false,lastSave=-1000,lastSample=-1000,
    lastSeen={},pending={},frames={},fileWritten=false,lastAlive=player:GetAttribute('Alive')==true,
    -- The MC controller disappears BEFORE its onTick callbacks when a player dies.
    -- The independent health/Alive attribute events and heartbeat own life detection.
    life={armed=player:GetAttribute('Alive')==true and
        (tonumber(player:GetAttribute('Health')) or 0)>.05,
        recorded=false,spawnCount=0,detected=0,lastSource='none',lastDeathAt=-1000,
        confirmedSave=false,archiveVerified=false,archiveFile=nil,saveError=nil},
    lastKills=tonumber(player:GetAttribute('TotalKills')) or 0,opponent=nil,plan='pressure',
