        desiredLook=dir
        preciseAim=true
        if equip(slot) and angle(realLook(),dir)<math.rad(9) then
            if useInstant(stack,dir) then
                lastPearl=tick
                extra.lastWebPearl=tick
                extra.lastWebAnchor=state.pos
                extra.lastWebAnchorAt=now
                extra.markWebHazard(state.pos,38,1.4)
                extra.diagStats.pearls+=1
                diag('webPearl','Short ender pearl out of web toward '..tostring(extra.webLand),1)
                navMode='WEB: PEARL ESCAPE'
            end
        end
    else
        -- Wait for a safe path / cooldown without aiming at every nearby web.
        if not slot or sameArea or (trappedLongEnough and not dir) then
            if not slot and inventorySlot('ender_pearl') then
                -- Allow inventoryWork to recover pearls even during a web emergency.
                wants.jump=false
                navMode='WEB: RECOVER PEARLS FROM BACKPACK'
                diag('webRestockNeeded','Cobweb: recovering spare pearl stack',2)
            else
                -- Genuine no-pearl fallback: destroy ONLY the web overlapping us.
                -- We never target arbitrary decorative webs outside our own hitbox.
                local webs=World.folder and World.folder:FindFirstChild('Webs')
                local nearest,best=nil,1.6
                if webs then
                    for _,part in ipairs(webs:GetChildren()) do
                        if part:IsA('BasePart') then
                            local pos=part.Position/(Config.BLOCK or 3)
                            local d=(pos-(state.pos+Vector3.new(0,.9,0))).Magnitude
                            if d<best then nearest,best=pos,d end
                        end
                    end
                end
                if nearest then
                    local sword=slotFor(function(it,def)return def.kind=='sword' end)
                    local miningDir=aimTo(nearest)
                    wants.jump=false
                    navMode=sameArea and 'WEB: REPEAT TRAP / BREAK LOCAL WEB' or 'WEB: MINE BLOCKING WEB'
                    if sword and miningDir then
                        desiredLook=miningDir
                        preciseAim=true
                        if equip(sword) and angle(realLook(),miningDir)<math.rad(12) then
                            extra.webMining=true
                            pcall(function()Input.setVirtual('attack',true)end)
                        end
                    end
                else
                    navMode='WEB: SEARCH EXIT'
                end
                diag('webNoPearl','Cannot safely pearl; breaking only blocking local web',5)
            end
        end
    end
    return true
end

-- Threat assessment: facing, distance, weapons, and visible incoming projectiles.
local bombCheckTick, bombCachePos, bombCacheDist=-1000,nil,math.huge
local function explosionThreat(now)
    if not options.tntguard or not Controller.state then return false end
    local state=Controller.state
    local origin=state.pos
    local closest,dist=nil,math.huge
    -- Cart explosives can detonate as soon as they are hit or primed.
    local carts=World.folder and World.folder:FindFirstChild('Carts')
    if carts then
        for _,c in ipairs(carts:GetChildren()) do
            local part=c:IsA('BasePart') and c or c.PrimaryPart
            if part and (c:GetAttribute('CartId') or string.lower(c.Name):find('tnt')) then
                local p=part.Position/(Config.BLOCK or 3)
                local d=(p-origin).Magnitude
                if d<11 and d<dist then closest,dist=p,d end
            end
        end
    end
    -- A server fuse event is stronger evidence than a static TNT block.
    if lastExplosivePos and now-lastExplosiveAt<2.4 then
        local d=(lastExplosivePos-origin).Magnitude
        if d<13 and d<dist then closest,dist=lastExplosivePos,d end
    end
    -- Also handle lit TNT blocks if the mode creates them as placed parts.
    if Controller.tickCount-bombCheckTick>=4 then
        bombCheckTick=Controller.tickCount
        bombCachePos,bombCacheDist=nil,math.huge
        local inc={}
        local solid=World.folder and World.folder:FindFirstChild('Solid')
        local placed=World.folder and World.folder:FindFirstChild('Placed')
        if solid then table.insert(inc,solid) end
        if placed then table.insert(inc,placed) end
        if #inc>0 then
            local overlap=OverlapParams.new()
            overlap.FilterType=Enum.RaycastFilterType.Include
            overlap.FilterDescendantsInstances=inc
            local ok,parts=pcall(workspace.GetPartBoundsInRadius,workspace,origin*(Config.BLOCK or 3),27,overlap)
            if ok then
                for _,v in ipairs(parts) do
                    local block=tostring(v:GetAttribute('Block') or v.Name):lower()
                    local primed=v:GetAttribute('Primed') or v:GetAttribute('Lit') or v:GetAttribute('Ignited') or
                        v:GetAttribute('Fusing') or type(v:GetAttribute('Fuse'))=='number'
                    if (block=='tnt' or block=='primedtnt') and primed then
                        local p=v.Position/(Config.BLOCK or 3)
                        local d=(origin-p).Magnitude
                        if d<bombCacheDist then bombCachePos,bombCacheDist=p,d end
                    end
                end
            end
        end
    end
    if bombCachePos and bombCacheDist<dist then closest,dist=bombCachePos,bombCacheDist end
    if closest then return true,closest,dist end
    return false
end
local projectileCache=setmetatable({}, {__mode='k'})
local function projectileThreat(pos,now)
    local w=workspace:FindFirstChild('MCWorld')
    local f=w and w:FindFirstChild('Projectiles')
    if not f then return false end
    local danger=false
    local dangerOrigin=nil
    for _,m in ipairs(f:GetChildren()) do
        local kind=tostring(m:GetAttribute('Kind') or '')
        if kind=='arrow' or kind=='trident' or kind=='disc' then
            local part=m:IsA('BasePart') and m or m.PrimaryPart
            if part then
                local p=part.Position/(Config.BLOCK or 3)
                local prev=projectileCache[m]
                if prev and now-prev.time>.03 then
                    local velocity=(p-prev.pos)/(now-prev.time)
                    local diff=pos-p
                    if diff.Magnitude<10 and velocity.Magnitude>1 and velocity:Dot(diff)>0 then
                        local passing=diff:Cross(velocity.Unit).Magnitude
                        if passing<2.1 then danger=true;dangerOrigin=p end
                    end
                end
                projectileCache[m]={pos=p,time=now}
            end
        end
    end
    return danger,dangerOrigin
end
local function dangerNear(t,dist,now)
    local s=Controller.state
    if not s then return false end
    local near,projectilePos=projectileThreat(s.pos,now)
    if near then return true,projectilePos,nil end
    local ok,people=pcall(World.targets)
    if not ok then return false end
