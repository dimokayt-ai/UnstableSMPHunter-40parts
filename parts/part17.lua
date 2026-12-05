extra.route=nil -- The old path led INTO the web. Discard it.
extra.lastRouteStart=-1000
diag('webAvoid','Web entered: discarding unsafe route and memorizing obstacle',1)
end
if mode and mode~='instant' then stopUse() end
navMode='WEB: BACKTRACK / CHECK EXIT'
wants.jump=false
wants.sprint=false
if mode=='instant' then return true end
local now=os.clock()
local away=target and horizontal(state.pos-target.feet) or -horizontal(realLook())
if away.Magnitude>.1 then steer(away) end
local dir=extra.webEscapeDir(now,target)
local slot,stack=slotFor(function(it) return it.id=='ender_pearl' end)
local sameArea=extra.lastWebAnchor and tick-extra.lastWebPearl<330 and
Vector3.new(state.pos.X-extra.lastWebAnchor.X,0,state.pos.Z-extra.lastWebAnchor.Z).Magnitude<8
local trappedLongEnough=tick-webSince>=36 -- brush against a web != immediately pearl
local mustMine=sameArea or (trappedLongEnough and not dir) or
(not slot and not inventorySlot('ender_pearl'))
if extra.webMining and not mustMine then
pcall(function()Input.setVirtual('attack',false)end)
extra.webMining=false
end
if dir and slot and options.pearl and trappedLongEnough and not sameArea and
tick-lastPearl>=28 and tick-extra.lastWebPearl>=28 then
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
if not slot or sameArea or (trappedLongEnough and not dir) then
if not slot and inventorySlot('ender_pearl') then
wants.jump=false
navMode='WEB: RECOVER PEARLS FROM BACKPACK'
diag('webRestockNeeded','Cobweb: recovering spare pearl stack',2)
else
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

local bombCheckTick, bombCachePos, bombCacheDist=-1000,nil,math.huge
local function explosionThreat(now)
if not options.tntguard or not Controller.state then return false end
local state=Controller.state
local origin=state.pos
local closest,dist=nil,math.huge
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
if lastExplosivePos and now-lastExplosiveAt<2.4 then
local d=(lastExplosivePos-origin).Magnitude
if d<13 and d<dist then closest,dist=lastExplosivePos,d end
end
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
