    local ok=pcall(function() Input.setVirtual('swap',true) end)
    task.defer(function()
        pcall(function() Input.setVirtual('swap',false) end)
    end)
    return ok
end

-- Every inventory move is a native Action inventory hotkey operation.
-- The inventory MUST be open on the server and we verify the server's resulting item.
local function inventorySlot(id)
    for i=1,27 do
        local item=Hands.inv.inventory[i]
        if item and item.id==id and (item.count or 1)>0 then return i end
    end
end
local function hotbarHasId(id)
    return slotFor(function(it) return it.id==id end) ~= nil
end
-- Slots in Mace Focus are STABLE, not a rotating shared inventory slot.
-- Never sacrifice another core tool to bring in elytra or charges. First
-- take an actual empty slot; otherwise replace only disposable gear.
do
    local protected={
        mace=true,wind_charge=true,firework_rocket=true,ender_pearl=true,
        elytra=true,netherite_chestplate=true,golden_apple=true,
        enchanted_golden_apple=true
    }
    local function destination(id)
        local priorities={
            wind_charge={3,9,5,4,1},
            elytra={9,5,4,1},
            golden_apple={7,1,9,4,5},
            enchanted_golden_apple={7,1,9,4,5},
            ender_pearl={8,9,5,4,1},
            firework_rocket={6,9,5,4,1},
            totem_of_undying={5,9,4,1},
            cooked_beef={1,9,4,5}
        }
        local order=priorities[id] or {9,5,4,1}
        for _,i in ipairs(order) do
            if not Hands.inv.hotbar[i] or (Hands.inv.hotbar[i].count or 1)<=0 then return i end
        end
        for _,i in ipairs(order) do
            local item=Hands.inv.hotbar[i]
            if item and not protected[item.id] then
                local kind=item.id
                if kind~='totem_of_undying' or
                    (Hands.inv.offhand and Hands.inv.offhand.id=='totem_of_undying') then
                    return i
                end
            end
        end
        return nil
    end
    extra.maceRestockDestination=destination
    extra.maceCoreIds=protected
end
local buffOrder={
    {potion='strength',effect='strength'},
    {potion='swiftness',effect='speed'},
    {potion='fire_resistance',effect='fire_resistance'}
}
local function activeEffects()
    local raw=player:GetAttribute('Effects')
    local ok,decoded=pcall(Effects.decode,raw)
    return ok and type(decoded)=='table' and decoded or {}
end
local function clearToBuff()
    if not options.buffs or not alive() or mode then return false end
    local s=Controller.state
    if not s or not s.onGround or s.inWeb or s.inWater or s.gliding then return false end
    if os.clock()-lastHurtAt<5 or os.clock()-extra.lastMaceSeenAt<3 then return false end
    for _,enemy in ipairs(World.targets()) do
        if (enemy.feet-s.pos).Magnitude<16 then return false end
    end
    return true
end
local function missingBuff()
    local eff=activeEffects()
    for _,data in ipairs(buffOrder) do
        if not eff[data.effect] or (tonumber(eff[data.effect].ticks) or 0)<=0 then
            local slot=slotFor(function(it)return it.id=='splash_potion' and it.potion==data.potion end)
            local src
            for i=1,27 do
                local v=Hands.inv.inventory[i]
                if v and v.id=='splash_potion' and v.potion==data.potion and (v.count or 0)>0 then src=i;break end
            end
            if slot or src then return data.potion,data.effect,slot,src end
        end
    end
end
local function recentDanger()
    local state=Controller.state
    if not state then return true end
    local ok,players=pcall(World.targets)
    if not ok then return true end
    for _,enemy in ipairs(players) do
        if (enemy.feet-state.pos).Magnitude<12 and not (player:GetAttribute('Mode')=='practice' and enemy.id<0 and enemy.model:GetAttribute('Using')~='shield') then return true end
    end
    return os.clock()-lastHurtAt<3 or state.inWeb
end
local function decideRestock()
    if not options.restock or not alive() or mode or extra.restockBusy then return nil end
    if Hands.inv.cursor~=nil or extra.InventoryUI.isOpen() then return nil end
    -- The same native inventory swap is used for safe potion preparation and recovery.
    if extra.buffPlan and extra.buffPlan.phase=='restore' then
        local plan=extra.buffPlan
        if plan.oldId and Hands.inv.inventory[plan.src] and Hands.inv.inventory[plan.src].id==plan.oldId then
            return plan.src,9,'buff restore'
        end
        extra.buffPlan=nil
    end
    if options.macefocus then
        -- Absolute priority for the main weapon's ammo; this MUST happen
        -- before optional wings, potions or food. Do not swap out a key tool.
        if options.maceai and not hotbarHasId('wind_charge') then
            local src=inventorySlot('wind_charge')
            local dst=src and extra.maceRestockDestination('wind_charge')
            if dst then return src,dst,'mace wind charges' end
        end
        if options.gapple and not
            (hotbarHasId('golden_apple') or hotbarHasId('enchanted_golden_apple')) then
            local src=inventorySlot('golden_apple') or inventorySlot('enchanted_golden_apple')
            local dst=src and extra.maceRestockDestination('golden_apple')
            if dst then return src,dst,'mace emergency apples' end
        end
        if options.pearl and not hotbarHasId('ender_pearl') then
            local src=inventorySlot('ender_pearl')
            local dst=src and extra.maceRestockDestination('ender_pearl')
            if dst then return src,dst,'emergency pearls' end
        end
        if options.maceai and options.elytra and not hotbarHasId('elytra') and
            (not Hands.inv.armor or not Hands.inv.armor.chest or Hands.inv.armor.chest.id~='elytra') then
            local src=inventorySlot('elytra')
            local dst=src and extra.maceRestockDestination('elytra')
            if dst then return src,dst,'mace elytra chase' end
        end
        if options.maceai and not hotbarHasId('firework_rocket') then
            local src=inventorySlot('firework_rocket')
            local dst=src and extra.maceRestockDestination('firework_rocket')
            if dst then return src,dst,'mace rockets' end
        end
        if options.totem and not hotbarHasId('totem_of_undying') and
            (not Hands.inv.offhand or Hands.inv.offhand.id~='totem_of_undying') then
            local src=inventorySlot('totem_of_undying')
            local dst=src and extra.maceRestockDestination('totem_of_undying')
            if dst then return src,dst,'mace emergency totem' end
        end
        -- Avoid reloading temporary potion/food slots every few seconds.
        -- It can push essential charges into the backpack in live combat.
        return nil
    end
    -- Pearl recovery is a survival prerequisite: it also works while webbed.
    if options.pearl and not hotbarHasId('ender_pearl') then
        local src=inventorySlot('ender_pearl')
        if src then return src,8,'emergency pearls' end
    end
