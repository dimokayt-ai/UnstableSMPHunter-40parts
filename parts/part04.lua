    if extra.buffPlan and extra.buffPlan.phase=='load' then
        -- Wait for inventory transaction acknowledgement.
        return nil
    end
    if options.buffs and not extra.buffPlan and os.clock()-extra.lastBuffAt>4 and clearToBuff() then
        local potion,effect,slot,src=missingBuff()
        if potion and not slot and src then
            extra.buffPlan={phase='load',potion=potion,effect=effect,src=src,
                oldId=Hands.inv.hotbar[9] and Hands.inv.hotbar[9].id or nil,loadedAt=os.clock()}
            return src,9,'buff load'
        end
    end
    -- Restore the sacrificed axe after the hunger has recovered.
    if extra.foodRestoreSlot and (tonumber(player:GetAttribute('Food')) or 20)>=18 then
        local dest=extra.foodRestoreHotbar or 2
        if Hands.inv.hotbar[dest] and Hands.inv.hotbar[dest].id=='cooked_beef'
            and Hands.inv.inventory[extra.foodRestoreSlot] and Hands.inv.inventory[extra.foodRestoreSlot].id~='cooked_beef' then
            return extra.foodRestoreSlot,dest,'restore food slot'
        end
        extra.foodRestoreSlot=nil
    end
    -- The food swap sometimes leaves steak in hotbar 2 across reinjects.
    -- Always restore a real axe once hunger is back to normal, otherwise shield
    -- breaking is impossible regardless of our combat logic.
    if options.axebreak and not options.macefocus and (tonumber(player:GetAttribute('Food')) or 20)>=18 and
        not slotFor(function(it,def)return def.kind=='axe' end) then
        local src=inventorySlot('netherite_axe') or inventorySlot('diamond_axe')
        if src then return src,2,'restore axe for shield breaks' end
    end
    -- Ensure a shield is accessible for the DEFAULT offhand, including after
    -- previous kit swaps where it ended up inside the backpack.
    if options.shield and not options.macefocus and not hotbarHasId('shield') and
        (not Hands.inv.offhand or Hands.inv.offhand.id~='shield') then
        local source=inventorySlot('shield')
        if source then return source,5,'restore shield' end
    end
    -- This kit keeps wind-charge reserves in the backpack. Restore them
    -- whenever the active stack runs out, using native inventory swaps.
    if options.maceai and options.macefocus and options.elytra and not hotbarHasId('elytra') and
        (not Hands.inv.armor or not Hands.inv.armor.chest or Hands.inv.armor.chest.id~='elytra') then
        local source=inventorySlot('elytra')
        local dest=source and extra.maceRestockDestination('elytra')
        if dest then return source,dest,'mace elytra chase' end
    end
    if options.maceai and not hotbarHasId('wind_charge') then
        local source=inventorySlot('wind_charge')
        if source then return source,options.macefocus and 3 or 7,'mace wind charges' end
    end
    if options.maceai and not hotbarHasId('firework_rocket') then
        local source=inventorySlot('firework_rocket')
        if source then return source,6,'mace rockets' end
    end
    -- Restock the defensive/offensive consumables only when really exhausted.
    if options.totem and not hotbarHasId('totem_of_undying') and
        (not Hands.inv.offhand or Hands.inv.offhand.id~='totem_of_undying') then
        local src=inventorySlot('totem_of_undying')
        if src then return src,5,'totem' end
    end
    if options.pearl and not hotbarHasId('ender_pearl') then
        local src=inventorySlot('ender_pearl')
        if src then return src,8,'pearls' end
    end
    if options.gapple and not (hotbarHasId('golden_apple') or hotbarHasId('enchanted_golden_apple')) then
        local src=inventorySlot('golden_apple') or inventorySlot('enchanted_golden_apple')
        if src then return src,options.macefocus and 1 or 7,'gapples' end
    end
    if options.webs and not options.macefocus and not hotbarHasId('cobweb') then
        local src=inventorySlot('cobweb')
        if src then return src,6,'cobweb' end
    end
    local hunger=tonumber(player:GetAttribute('Food')) or 20
    if options.food and hunger<=17 and not hotbarHasId('cooked_beef') then
        local src=inventorySlot('cooked_beef')
        local slot=options.macefocus and 4 or 2
        if src and Hands.inv.hotbar[slot] and Hands.inv.hotbar[slot].id~='cooked_beef' then
            return src,slot,'food'
        end
    end
end
local function inventoryWork()
    if not running or extra.restockBusy then return end
    local st=Controller.state
    local urgentWind=options.maceai and options.macefocus and
        not hotbarHasId('wind_charge') and inventorySlot('wind_charge')~=nil
    local scanCooldown=urgentWind and .60 or 2.1
    if os.clock()-extra.lastRestockScan<scanCooldown then return end
    extra.lastRestockScan=os.clock()
    local urgentPearls=options.pearl and not hotbarHasId('ender_pearl') and inventorySlot('ender_pearl')~=nil
    local imminent=false
    if (urgentPearls or urgentWind or options.macefocus) and st then
        for _,enemy in ipairs(World.targets()) do
            if (enemy.feet-st.pos).Magnitude<4.0 then imminent=true;break end
        end
    end
    local urgentApples=options.macefocus and options.gapple and
        not (hotbarHasId('golden_apple') or hotbarHasId('enchanted_golden_apple')) and
        (inventorySlot('golden_apple') or inventorySlot('enchanted_golden_apple'))~=nil
    -- Wind charges are mandatory for the mace set. Never let the AI remain
    -- permanently unarmed because enemies were detected within 12 blocks.
    local canEmergency=(urgentPearls or urgentApples or urgentWind) and st and
        st.onGround and not st.inWeb and not imminent
    local needWings=options.macefocus and options.elytra and
        not hotbarHasId('elytra') and inventorySlot('elytra')~=nil and
        (not Hands.inv.armor or not Hands.inv.armor.chest or Hands.inv.armor.chest.id~='elytra')
    local wingSafe=false
    if needWings and st and st.onGround and not st.inWeb and
        (tonumber(player:GetAttribute('Health')) or 20)>=12 then
        wingSafe=true
        for _,enemy in ipairs(World.targets()) do
            if (enemy.feet-st.pos).Magnitude<7.5 then wingSafe=false;break end
        end
    end
    if ((recentDanger() or (st and not st.onGround)) and not canEmergency and not wingSafe) then return end
    local src,dst,kind=decideRestock()
    if not src or not dst then return end
    -- Exact backend index: hotbar 1..9, backpack slot 10+i. Test verified in live arena.
    local item=Hands.inv.inventory[src]
    if not item then return end
    extra.restockBusy=true
    diag('inventory','swap '..tostring(item.id)..' from backpack '..src..' to '..dst,0)
    task.spawn(function()
        if type(setthreadidentity)=='function' then pcall(setthreadidentity,8) end
        local oldItem=Hands.inv.hotbar[dst] and Hands.inv.hotbar[dst].id
        local ok,err=pcall(function()
            if mode then stopUse() end
            Input.setVirtual('attack',false)
            extra.InventoryUI.open()
            task.wait(.18)
            if not running or not extra.InventoryUI.isOpen() then return end
            local complete=false
