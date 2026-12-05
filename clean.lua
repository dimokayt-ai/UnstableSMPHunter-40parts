
local Players = game:GetService('Players')
local RS = game:GetService('ReplicatedStorage')
local Run = game:GetService('RunService')
local UIS = game:GetService('UserInputService')
local Http = game:GetService('HttpService')
local VirtualUser = game:GetService('VirtualUser')
local player = Players.LocalPlayer
local env = (type(getgenv) == 'function' and getgenv()) or _G
local KEY = 'UnstableSMPHunter'
if env[KEY] and type(env[KEY].unload) == 'function' then
pcall(env[KEY].unload)
end

local MC = RS:WaitForChild('MC', 15)
local mcScripts = player:WaitForChild('PlayerScripts'):WaitForChild('MC', 15)
if not MC or not mcScripts then return warn('[Hunter] MC not loaded') end
local okay, Controller, Hands, World, Input, Items, Combat = pcall(function()
return require(mcScripts.Controller), require(mcScripts.Hands), require(mcScripts.World),
require(mcScripts.Input), require(MC.Items), require(MC.Combat)
end)
if not okay then return warn('[Hunter] Modules missing: ' .. tostring(Controller)) end
local Action = MC:WaitForChild('Remotes'):WaitForChild('Action')
local Config = require(MC.Config)
local Effects = require(MC.Effects)

local defaults = {
hunt = true, respawn = true, smooth = true, shield = true, totem = true,
predict = true, path = true, crit = true, webs = true, hpview = true, learn = true,
bow = true, disc = true, pearl = true, lunge = true, macefocus = true, rage = true,
gapple = true, antikb = false, tntguard = true, intercept = true,
panicpearl = true, food = true, restock = true, buffs = true, pit = true, smashguard = true, axebreak = true, elytra = true, maceai = true, practice = true
}
local settingsPath = 'UnstableSMPFFA.json'
local options = table.clone(defaults)
if type(readfile) == 'function' then
local ok, raw = pcall(readfile, settingsPath)
if ok and type(raw) == 'string' then
local good, data = pcall(Http.JSONDecode, Http, raw)
if good and type(data) == 'table' then
for k in pairs(options) do
if type(data[k]) == 'boolean' then options[k] = data[k] end
end
end
end
end
local function save()
if type(writefile) == 'function' then
pcall(function() writefile(settingsPath, Http:JSONEncode(options)) end)
end
end

local running, links = true, {}
local originalIsDown = Input.isDown
local target, motion, skippedTargets = nil, {}, {}
local actions, tokens = 0, 1
local lastScan, lastAttack, lastPearl, lastDisc, lastLunge = -1000, -1000, -1000, -1000, -1000
local lastCritJump = -1000
local lastSwap, lastWebHit, lastShield, nextUnstick = -1000, -1000, -1000, -1000
local equipReadyAt = 0
local mode, modeStart, modeItem, modeHand = nil, 0, nil, nil
local shieldDeadline, shieldRestUntil = 0, 0
local webBreak = nil
local lastMoved, stuckSince, stuckCount, sideSign = nil, 0, 0, 1
local recentAttackerId, lastHurtAt, retreatUntil = nil, -1000, 0
local lastOffhandWish, lastOffhandTick, shieldKeepUntil = nil, -1000, 0
local lastMeleePulse, webAttack = -1000, false
local webSince, lastWebLunge = -1000, -1000
local panicUntil, nextPanicPearl, lastPanicAt = 0, -1000, -1000
local lastExplosivePos, lastExplosiveAt = nil, -1000
local lastTeleportChase, lockedTargetId = -1000, nil
local flankUntil, flankHeading = -1000, nil
local navMode = 'direct'
local desiredLook, preciseAim = nil, false
local wants = {forward=false, back=false, left=false, right=false, jump=false, sprint=false, sneak=false, use=false}
local gui, main, statusBar, summary, detail
local extra = {
InventoryUI=require(mcScripts.InventoryScreen), Physics=require(MC.Physics), Settings=require(mcScripts.Settings),
restockBusy=false,lastRestockScan=-1000,lastRestockAt=-1000,
foodRestoreSlot=nil,foodRestoreHotbar=2,lastFoodAt=-1000,lungePrepAt=-1000,lungePrepId=nil,
lastPitScan=-1000,pitCached=nil,pitUntil=-1000,lastPitPearl=-1000,
lastSmashScan=-1000,smashCached=nil,lastTrapAt=-1000,lastMaceDodgeAt=-1000,
recentTrapPos=nil,lastTrapLife=-1000,lastMaceSeenAt=-1000,pitPending=nil,
trapMining=false,trapMineStart=-1000,lastTrapBreak=-1000,lastReportSaved=-1000,
diagnosticEvents={},lastLogTimes={},
diagStats={injuries=0,kills=0,swings=0,pearls=0,traps=0,rests=0,pitEscapes=0,maceDodges=0,webEscapes=0,pathPlans=0,trapFinish=0,axeSwings=0,shieldOpened=0,elytraDodge=0,trapAttempt=0,glideShield=0,webFields=0},
trapVictimId=nil,trapVictimSince=-1000,lastTrapApproachAt=-1000,
route=nil,lastRouteStart=-1000,lastRouteTarget=nil,routeFailAt=-1000,
maceLastSeen={},lastMaceEscapeAt=-1000,shieldLast={},recentShieldAttempt=nil,eliLastSeen=-1000,trapIntent=nil,
practice={attempts=0,hits=0,damage=0,misses=0,pending={},reach=3.14,threshold=.91,lastTune=0},
freecam={active=false,dragging=false,held={},yaw=1,pitch=.28,speed=42,position=nil,
targetYaw=1,targetPitch=.28,velocity=Vector3.zero,lookSensitivity=.0032},
offhandTotemUntil=-1000,critCycle=nil,critWhy=nil,critLastTargetId=nil,
maceAI={file="UnstableSMPFFA_mace_ai.json",phase=nil,method=nil,target=nil,
startTick=-1000,stageTick=-1000,lastMethod=-1000,lastDamageTick=-1000,
launches=0,windLaunches=0,rocketLaunches=0,smashes=0,confirmedSmashes=0,
fallWindows=0,reachWindows=0,lowChargeWindows=0,
misses=0,damage=0,damageTaken=0,savedAt=-1000,dirty=false,
arms={wind={n=0,reward=0,damage=0,success=0},rocket={n=0,reward=0,damage=0,success=0},
chain={n=0,reward=0,damage=0,success=0},pearlcatch={n=0,reward=0,damage=0,success=0}},
variants={vertical={n=0,reward=0,success=0},forward={n=0,reward=0,success=0},
lateral={n=0,reward=0,success=0}}},
lastWebPearl=-1000,webPearlDirection=nil,webPearlScan=-1000,critAttempts=0,
mobility={sprintHops=0,lastHopTick=-1000,pearlCasts=0,pearlCharges=0,pearlCatch=0,pearlFailed=0,glideChases=0,glideExits=0,glideRockets=0,glideFailures=0,windRestocks=0,flightAvoids=0,flightWalls=0,flightRoof=0,flightVoids=0,flightSwitches=0,groundEdgeStops=0,farPearls=0},
maceChain={hits=0,retargets=0,normalSwings=0,launches=0,lastConfirmedTick=-1000},
rage={lockId=nil,lockSince=-1000,pressureSince=-1000,closePunches=0,rangeInterrupts=0,defenseReads=0,earlyDodge=0,flightLockFrames=0,blockedMelee=0,lastPunish=-1000,lastHit=-1000,meleeUntil=-1000,defensiveUntil=-1000},
trapBatch=nil,ownWebs={},glideSpearCache={},glideLastSeen=-1000,glideSpearCount=0,webLand=nil,
noLungeIntoWeb=0,observerBlocked=false,
webHazards={},lastWebAnchor=nil,lastWebAnchorAt=-1000,webEntryPos=nil,
buffPlan=nil,lastBuffAt=-1000,lastBuffScan=-1000,buffConfirm={},
potionStats={used=0,restored=0},webRestocks=0,webMining=false,
bowState={draws=0,shots=0,cancelled=0,failedStarts=0,lastCharge=0,lastTicks=0,retryAt=-1000},
maceState={detections=0,urgentDodges=0,blockedRetreats=0,predictionTests=0,lastSeparation=nil,lastEta=nil},
smashMeleeEvadeAt=-1000,
autoRespawn={startedDead=nil,lastRequest=-1000,attempts=0,successes=0,lastError=nil,lastKit=nil,wasDead=false},
critStats={started=0,actualJumps=0,landMiss=0,groundFallback=0,confirmedCrits=0},
dodgeLock=nil,dodgeLockUntil=-1000
}
local function repairObserverBinds()
local repaired=0
for _,action in ipairs(extra.Settings.ACTIONS or {}) do
if extra.Settings.binds[action.id]=='__HUNTER_OBSERVER_BLOCKED__' then
extra.Settings.binds[action.id]=action.default
repaired+=1
end
end
if repaired>0 then pcall(extra.Settings.save) end
return repaired
end
repairObserverBinds()

local function diag(kind,desc,interval)
local now=os.clock()
if extra.lastLogTimes[kind] and now-extra.lastLogTimes[kind]<(interval or 1.4) then return end
extra.lastLogTimes[kind]=now
extra.diagnosticEvents[#extra.diagnosticEvents+1]={t=math.floor(now*10)/10,kind=kind,what=desc}
if extra.telemetryEvent then extra.telemetryEvent(kind,{message=desc}) end
if #extra.diagnosticEvents>150 then table.remove(extra.diagnosticEvents,1) end
end

if type(readfile)=='function' then
local ok,raw=pcall(readfile,'UnstableSMPFFA_training.json')
if ok and type(raw)=='string' then
local parsed,data=pcall(Http.JSONDecode,Http,raw)
if parsed and type(data)=='table' then
local tr=extra.practice
if type(data.reach)=='number' then tr.reach=math.clamp(data.reach,2.65,3.16) end
if type(data.threshold)=='number' then tr.threshold=math.clamp(data.threshold,.88,.995) end
end
end
end

local uiRows = {}

local function connect(signal, callback)
local c = signal:Connect(callback)
links[#links+1] = c
return c
end
local function alive()
return player.Character and player.Character:GetAttribute('Alive') == true and Controller.state ~= nil
end
local function send(t)
if not running or tokens < 1 then return false end
tokens = tokens - 1
t.k = Controller.tickCount
local ok = pcall(function() Action:FireServer(t) end)
if ok then actions = actions + 1 end
return ok
end
local function horizontal(v)
local a = Vector3.new(v.X,0,v.Z)
return a.Magnitude > 1e-5 and a.Unit or Vector3.zero
end
local function angle(a,b)
return math.acos(math.clamp(a:Dot(b),-1,1))
end
local function deltaYaw(a,b)
return math.atan2(math.sin(b-a), math.cos(b-a))
end
local function realLook()
return Controller.look()
end
local function aimTo(point)
local eye = Controller.eye()
if not eye then return nil end
local d = point - eye
if d.Magnitude < .01 then return nil end
return d.Unit
end
local function at(t, vertical)
return t.feet + Vector3.new(0, vertical or math.clamp(t.height * .58, .8, 1.25), 0)
end
local function slotFor(predicate)
for i=1,9 do
local it = Hands.inv.hotbar[i]
if it and it.count ~= 0 and predicate(it, Items.def(it)) then
return i,it
end
end
return nil
end
local lastEquipRequest, pendingEquipSlot = -1000, nil
local function serverHeldId()
local c = player.Character
local raw = c and c:GetAttribute('Held')
if type(raw) ~= 'string' then return nil end
local ok,v=pcall(Http.JSONDecode,Http,raw)
return ok and type(v)=='table' and v.id or nil
end
local function equip(index)
if not index or not alive() or mode then return false end
local it=Hands.inv.hotbar[index]
if not it then return false end
local tick=Controller.tickCount
if Hands.inv.selected~=index or serverHeldId()~=it.id then
if tick-lastEquipRequest>=9 or pendingEquipSlot~=index then
pendingEquipSlot=index
lastEquipRequest=tick
equipReadyAt=tick+5
local key='hotbar'..tostring(index)
pcall(function() Input.setVirtual(key,true) end)
task.defer(function() pcall(function() Input.setVirtual(key,false) end) end)
end
return false
end
return tick>=equipReadyAt
end
local function feedback()
for _, callback in ipairs(Hands.onChanged or {}) do task.spawn(callback) end
end
local function stopUse(cancel)
if not mode then return end
if mode=='bow' and cancel then
pcall(function() Hands.stopUsing(true) end)
extra.bowState.cancelled+=1
end
pcall(function() Input.setVirtual('use', false) end)
mode, modeItem, modeHand = nil, nil, nil
end
local function beginUse(kind,hand,item,dir)
if mode or not alive() or not dir then return false end
if kind=='bow' and (Controller.tickCount<extra.bowState.retryAt or
(Hands.using and Hands.using.kind~='bow')) then return false end
if hand == 'main' and (not Hands.held() or Hands.held().id ~= item) then return false end
if hand == 'off' and (not Hands.inv.offhand or Hands.inv.offhand.id ~= item) then return false end
mode, modeStart, modeItem, modeHand = kind, Controller.tickCount, item, hand
local ok = pcall(function() Input.setVirtual('use', true) end)
if not ok then mode, modeItem, modeHand = nil, nil, nil end
return ok
end
local function useInstant(stack,dir)
if not stack or not dir then return false end
return beginUse('instant','main',stack.id,dir)
end

local function swapOffhand(slot)
if not slot or not equip(slot) or mode then return false end
if Controller.tickCount-lastSwap < 35 then return false end
local held = Hands.inv.hotbar[slot]
local char = player.Character
if not held or not char then return false end
local encoded = char:GetAttribute('Held')
if type(encoded) ~= 'string' then return false end
local good,serverHeld=pcall(Http.JSONDecode,Http,encoded)
if not good or type(serverHeld)~='table' or serverHeld.id~=held.id then return false end
lastSwap=Controller.tickCount
local ok=pcall(function() Input.setVirtual('swap',true) end)
task.defer(function()
pcall(function() Input.setVirtual('swap',false) end)
end)
return ok
end

local function inventorySlot(id)
for i=1,27 do
local item=Hands.inv.inventory[i]
if item and item.id==id and (item.count or 1)>0 then return i end
end
end
local function hotbarHasId(id)
return slotFor(function(it) return it.id==id end) ~= nil
end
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
if extra.buffPlan and extra.buffPlan.phase=='restore' then
local plan=extra.buffPlan
if plan.oldId and Hands.inv.inventory[plan.src] and Hands.inv.inventory[plan.src].id==plan.oldId then
return plan.src,9,'buff restore'
end
extra.buffPlan=nil
end
if options.macefocus then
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
return nil
end
if options.pearl and not hotbarHasId('ender_pearl') then
local src=inventorySlot('ender_pearl')
if src then return src,8,'emergency pearls' end
end
if extra.buffPlan and extra.buffPlan.phase=='load' then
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
if extra.foodRestoreSlot and (tonumber(player:GetAttribute('Food')) or 20)>=18 then
local dest=extra.foodRestoreHotbar or 2
if Hands.inv.hotbar[dest] and Hands.inv.hotbar[dest].id=='cooked_beef'
and Hands.inv.inventory[extra.foodRestoreSlot] and Hands.inv.inventory[extra.foodRestoreSlot].id~='cooked_beef' then
return extra.foodRestoreSlot,dest,'restore food slot'
end
extra.foodRestoreSlot=nil
end
if options.axebreak and not options.macefocus and (tonumber(player:GetAttribute('Food')) or 20)>=18 and
not slotFor(function(it,def)return def.kind=='axe' end) then
local src=inventorySlot('netherite_axe') or inventorySlot('diamond_axe')
if src then return src,2,'restore axe for shield breaks' end
end
if options.shield and not options.macefocus and not hotbarHasId('shield') and
(not Hands.inv.offhand or Hands.inv.offhand.id~='shield') then
local source=inventorySlot('shield')
if source then return source,5,'restore shield' end
end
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
for attempts=1,3 do
local sourceNow=Hands.inv.inventory[src]
if not sourceNow or sourceNow.id~=item.id then break end
local destNow=Hands.inv.hotbar[dst]
if destNow and destNow.id==item.id and (destNow.count or 1)>0 then complete=true;break end
if options.macefocus and destNow and (destNow.count or 1)>0 and extra.maceCoreIds[destNow.id] then break end
while running and tokens<1 do task.wait(.035) end
if not running then break end
send({a='inv',op='key',slot=src+10,target=dst})
task.wait(.32)
if Hands.inv.hotbar[dst] and Hands.inv.hotbar[dst].id==item.id then
complete=true
break
end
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
if tick-lastSwap<(forceTotem and 5 or 35) then return false end
local healing=options.gapple and hp<14.7 and not (Controller.state and Controller.state.inWeb)
and slotFor(function(it) return it.id=='golden_apple' or it.id=='enchanted_golden_apple' end)~=nil
local dangerHP=hp<=14.4
if dangerHP or healing or mode=='heal' or forceTotem then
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
local Brain={file='UnstableSMPFFA_brain.json',dirty=false,lastSave=-1000,lastSample=-1000,
lastSeen={},pending={},frames={},fileWritten=false,lastAlive=player:GetAttribute('Alive')==true,
life={armed=player:GetAttribute('Alive')==true and
(tonumber(player:GetAttribute('Health')) or 0)>.05,
recorded=false,spawnCount=0,detected=0,lastSource='none',lastDeathAt=-1000,
confirmedSave=false,archiveVerified=false,archiveFile=nil,saveError=nil},
lastKills=tonumber(player:GetAttribute('TotalKills')) or 0,opponent=nil,plan='pressure',
planAt=-1000,planTarget=nil,planStyle=nil,dodge=nil,hitTick=0,saveError=nil,
data={version=3,created=os.time(),global={deaths=0,kills=0,damageTaken=0,observedDamage=0,
attempts=0,observedHits=0,episodes=0,samples=0,confirmedHits=0,confirmedDamage=0,unmatchedConfirmedHits=0,unverifiedHpDrops=0},opponents={},styles={},deaths={}}}
local function learnClamp(x,a,b)return math.clamp(tonumber(x) or 0,a,b) end
local function learnWeapon(t)
if not t or not t.model then return '' end
local raw=t.model:GetAttribute('Held')
if type(raw)~='string' or #raw>800 then return '' end
local ok,v=pcall(Http.JSONDecode,Http,raw)
return ok and type(v)=='table' and tostring(v.id or '') or ''
end
function Brain.style(t)
if not t or not t.model then return 'unknown' end
local item=learnWeapon(t)
local glide=t.model:GetAttribute('Gliding')==true
if glide and item:find('spear',1,true) then return 'elytra_spear' end
if glide and (item=='mace' or item=='wind_charge') then return 'elytra_mace' end
if item=='mace' or item=='wind_charge' then return 'mace' end
if item:find('spear',1,true) then return 'spear' end
if item:find('axe',1,true) then return 'axe' end
if item:find('sword',1,true) then return 'sword' end
if item=='bow' or item=='crossbow' or item:find('trident',1,true) then return 'ranged' end
if t.model:GetAttribute('Using')=='shield' then return 'shield' end
return 'utility'
end
function Brain.entry(t)
if not t then return nil end
local id=tostring(t.id)
local a=Brain.data.opponents[id]
if not a then
a={id=id,name=t.model and t.model.Name or id,seen=0,hits=0,misses=0,
hurt=0,deaths=0,kills=0,damageIn=0,damageOut=0,attackSwitches=0,
weaponCounts={},styles={},strafeL=0,strafeR=0,shield=0,air=0,
firstSeen=os.time(),lastSeen=os.time()}
Brain.data.opponents[id]=a
Brain.dirty=true
end
if t.model then a.name=string.sub(t.model.Name,1,45) end
return a
end
function Brain.styleEntry(style)
local a=Brain.data.styles[style]
if not a then
a={seen=0,deaths=0,hurt=0,damageIn=0,observedDamage=0,arms={},dodge={left={n=0,w=0},right={n=0,w=0}},charge=.955}
Brain.data.styles[style]=a
end
return a
end
function Brain.arm(style,plan)
local a=Brain.styleEntry(style)
local b=a.arms[plan]
if not b then b={n=0,reward=0,success=0};a.arms[plan]=b end
return b
end
function Brain.reward(style,plan,reward,positive)
if not options.learn then return end
local b=Brain.arm(style,plan)
b.n=math.min(10000,(b.n or 0)+1)
b.reward=learnClamp((b.reward or 0)*.999+reward,-1000,1000)
if positive then b.success=(b.success or 0)+1 end
Brain.dirty=true
end
function Brain.save(force)
if not options.learn or type(writefile)~='function' then return false end
if not force and (not Brain.dirty or os.clock()-Brain.lastSave<8) then return false end
Brain.lastSave=os.clock()
local keys={}
for k,v in pairs(Brain.data.opponents) do keys[#keys+1]={id=k,last=v.lastSeen or 0} end
if #keys>85 then
table.sort(keys,function(a,b)return a.last>b.last end)
for i=86,#keys do Brain.data.opponents[keys[i].id]=nil end
end
while #Brain.data.deaths>15 do table.remove(Brain.data.deaths,1)end
if type(Brain.data.micro)=='table' then
local order={}
for k,e in pairs(Brain.data.micro) do order[#order+1]={k=k,at=e.updated or 0} end
if #order>480 then
table.sort(order,function(a,b)return a.at>b.at end)
for i=481,#order do Brain.data.micro[order[i].k]=nil end
end
end
local ok,err=pcall(function()writefile(Brain.file,Http:JSONEncode(Brain.data))end)
if ok then Brain.dirty=false;Brain.saveError=nil;Brain.fileWritten=true
else Brain.saveError=tostring(err) end
return ok
end
function Brain.load()
if type(readfile)~='function' then return false end
local ok,raw=pcall(readfile,Brain.file)
if not ok or type(raw)~='string' or #raw>1800000 then return false end
local parsed,old=pcall(Http.JSONDecode,Http,raw)
if not parsed or type(old)~='table' or old.version~=3 then return false end
if type(old.opponents)~='table' or type(old.styles)~='table' or type(old.global)~='table' then return false end
Brain.data=old
Brain.fileWritten=true
if type(old.deaths)~='table' then Brain.data.deaths={} end
return true
end
Brain.restored=Brain.load()
local hitGlobal=Brain.data.global
if type(hitGlobal.confirmedHits)~='number' then
hitGlobal.legacyHpHits=tonumber(hitGlobal.observedHits) or 0
hitGlobal.legacyHpDamage=tonumber(hitGlobal.observedDamage) or 0
hitGlobal.confirmedHits=0;hitGlobal.confirmedDamage=0
hitGlobal.unmatchedConfirmedHits=0;hitGlobal.unverifiedHpDrops=0
Brain.dirty=true
end
function Brain.policy(t,dist,hp)
if not options.learn or not t then return 'baseline' end
local style=Brain.style(t)
local now=os.clock()
if Brain.planTarget==t.id and Brain.planStyle==style and now-Brain.planAt<1.3 then return Brain.plan end
Brain.planAt=now;Brain.planTarget=t.id;Brain.planStyle=style
local entry=Brain.entry(t)
local old=Brain.styleEntry(style)
local aggressive=('sword'==style or style=='axe' or style=='spear' or style=='elytra_spear')
local flying=style=='elytra_spear' or style=='elytra_mace'
local low=hp<13 or (hp<15.5 and entry and entry.deaths>=3 and
(entry.damageIn or 0)>math.max(1,(entry.serverDamage or entry.damageOut or 0))*1.35)
local priors={pressure=low and -.65 or .65,guard=aggressive and .25 or -.35,
flank=low and .10 or .85,space=low and 1.3 or -.30}
if dist>7 then priors.pressure=.65;priors.flank=-.20;priors.space=-.50 end
if style=='mace' or style=='elytra_mace' or style=='elytra_spear' then
priors.pressure=-.70;priors.guard=-.85
priors.flank=low and .45 or 1.05
priors.space=low and 1.75 or .35
elseif style=='spear' then
priors.flank=low and .45 or 1.15
priors.space=low and 1.35 or .05
priors.guard=-.2
elseif style=='axe' then
priors.guard=-.65 -- an axe disables a shield
priors.flank=low and .35 or 1.05
elseif style=='sword' then
priors.flank=low and .2 or .92
priors.guard=low and .65 or .10
elseif style=='ranged' or style=='utility' then
priors.pressure=low and -.15 or 1.10
priors.guard=-.65
end
local rememberedLosses=(old.deaths or 0)+(entry and entry.deaths or 0)*.22
local caution=math.min(.70,.14*rememberedLosses)
priors.space+=low and caution or caution*.28
priors.flank+=low and -.08 or caution*.30
if options.learn and extra.telemetryScores then
local micro,key=extra.telemetryScores(style,dist,hp)
extra.lastMicroContext=key
for plan,bias in pairs(micro) do
priors[plan]=(priors[plan] or 0)+math.clamp(bias,-.85,.85)
end
end
local total=0
for _,v in pairs(old.arms) do total+=(v.n or 0) end
local pick,score=nil,-math.huge
for _,plan in ipairs({'pressure','guard','flank','space'}) do
local arm=Brain.arm(style,plan)
local n=arm.n or 0
local avg=(arm.reward or 0)/math.max(3,n)
local payoff=math.clamp(avg*1.45,-1.25,1.05)
local exploration=math.min(1.10,math.sqrt(math.log(total+4)/(n+2))*.58)
local value=(priors[plan] or 0)+payoff+exploration
if value>score then pick,score=plan,value end
end
Brain.plan=pick or 'pressure'
if options.learn and extra.telemetryOpenPlan then extra.telemetryOpenPlan(style,Brain.plan,extra.lastMicroContext) end
return Brain.plan
end
function Brain.recordAttack(t,charge,critical)
if not options.learn or not t or t.id<0 then return end
local e=Brain.entry(t)
local hp=tonumber(t.model:GetAttribute('Health'))
if not hp then return end
if #Brain.pending>12 then table.remove(Brain.pending,1) end
Brain.pending[#Brain.pending+1]={id=t.id,model=t.model,hp=hp,t=os.clock(),
style=Brain.style(t),plan=Brain.plan,charge=charge,crit=critical,name=e.name}
Brain.data.global.attempts+=1
Brain.dirty=true
if extra.telemetryEvent then extra.telemetryEvent('attack_attempt',{target=tostring(t.id),charge=math.floor(charge*1000)/1000,crit=critical and 1 or 0,plan=Brain.plan}) end
end
function Brain.confirmServerHit(victim,damage)
if not options.learn then return end
local amount=tonumber(damage) or 0
if amount<=0 then return end
local id=tostring(victim)
local now=os.clock()
local match
for i=#Brain.pending,1,-1 do
local attempt=Brain.pending[i]
if tostring(attempt.id)==id and now-attempt.t<1.6 then
match=attempt
table.remove(Brain.pending,i)
break
end
end
local global=Brain.data.global
global.confirmedHits=(global.confirmedHits or 0)+1
global.confirmedDamage=(global.confirmedDamage or 0)+amount
if not match then
global.unmatchedConfirmedHits=(global.unmatchedConfirmedHits or 0)+1
end
local entry=Brain.data.opponents[id]
if not entry then
local ok,all=pcall(World.targets)
if ok and type(all)=='table' then
for _,e in ipairs(all)do
if tostring(e.id)==id then entry=Brain.entry(e);break end
end
end
end
if entry then
entry.serverHits=(entry.serverHits or 0)+1
entry.serverDamage=(entry.serverDamage or 0)+amount
entry.damageOut=(entry.damageOut or 0)+amount -- align legacy opponent aggression stats with confirmed server hits
entry.lastSeen=os.time()
end
local last=Brain.lastSeen[id]
local style=match and match.style or (last and last.style) or 'unknown'
local st=Brain.styleEntry(style)
st.serverHits=(st.serverHits or 0)+1
st.serverDamage=(st.serverDamage or 0)+amount
if match then
Brain.reward(style,match.plan,math.min(2,amount*.27),true)
if match.crit then
st.charge=math.clamp((st.charge or .955)-.002,.93,.99)
end
end
Brain.dirty=true
if extra.telemetryOnHit then extra.telemetryOnHit(victim,amount) end
end
function Brain.hurt(attacker,amount)
if not options.learn or amount<=0 then return end
Brain.data.global.damageTaken+=amount
local a=attacker and Brain.lastSeen[tostring(attacker)]
local style=a and a.style or (Brain.planStyle or 'unknown')
local name=a and a.name or '?'
local entry=attacker and Brain.data.opponents[tostring(attacker)]
if entry then
entry.hurt+=1;entry.damageIn+=amount
entry.lastSeen=os.time()
end
local st=Brain.styleEntry(style)
st.hurt+=1;st.damageIn+=amount
Brain.reward(style,Brain.plan,-math.min(2.5,amount*.3),false)
if Brain.dodge and os.clock()-Brain.dodge.t<1.1 and Brain.dodge.id==attacker then
local side=Brain.styleEntry(Brain.dodge.style).dodge[Brain.dodge.side]
side.n+=1;side.w-=1.3
Brain.dodge=nil
end
Brain.dirty=true
if extra.telemetryOnHurt then extra.telemetryOnHurt(attacker,amount) end
end
function Brain.dodgeAttempt(enemy,side,style)
if options.learn and enemy then
Brain.dodge={id=enemy.id,style=style or Brain.style(enemy),side=side,t=os.clock()}
end
end
function Brain.dodgeScore(enemy,side)
if not options.learn or not enemy then return 0 end
local st=Brain.styleEntry(Brain.style(enemy)).dodge[side]
return math.clamp((st.w or 0)/math.max(2,st.n or 0),-1,1)*1.9
end
function Brain.tick(state,damage)
if not options.learn or not state then return end
local now=os.clock()
if Brain.dodge and now-Brain.dodge.t>1.1 then
local a=Brain.styleEntry(Brain.dodge.style).dodge[Brain.dodge.side]
a.n+=1;a.w+=.38
Brain.dodge=nil
Brain.dirty=true
end
for i=#Brain.pending,1,-1 do
local attempt=Brain.pending[i]
local model=attempt.model
local remaining=model and model.Parent and tonumber(model:GetAttribute('Health'))
if remaining and remaining<attempt.hp-.07 then
attempt.hpDrop=math.max(attempt.hpDrop or 0,attempt.hp-remaining)
end
if now-attempt.t>1.6 then
local ep=Brain.data.opponents[tostring(attempt.id)]
if attempt.hpDrop and attempt.hpDrop>.07 then
Brain.data.global.unverifiedHpDrops=(Brain.data.global.unverifiedHpDrops or 0)+1
if ep then ep.unverifiedHpDrops=(ep.unverifiedHpDrops or 0)+1 end
else
if ep then ep.misses=(ep.misses or 0)+1 end
Brain.reward(attempt.style,attempt.plan,-.16,false)
end
local st=Brain.styleEntry(attempt.style)
if attempt.crit then st.charge=math.clamp((st.charge or .955)+.005,.93,.99) end
Brain.dirty=true
table.remove(Brain.pending,i)
end
end
if now-Brain.lastSample<.20 then return end
Brain.lastSample=now
local foe=target
local frame={t=math.floor(now*10)/10,h=math.floor((tonumber(player:GetAttribute('Health')) or 0)*10)/10,
x=math.floor(state.pos.X*10)/10,y=math.floor(state.pos.Y*10)/10,z=math.floor(state.pos.Z*10)/10,
w=state.inWeb and 1 or 0,a=string.sub(navMode,1,43),p=Brain.plan}
if foe and foe.model and foe.model.Parent then
local style=Brain.style(foe)
local e=Brain.entry(foe)
local id=tostring(foe.id)
local previous=Brain.lastSeen[id]
local vel=motion[foe.id] and motion[foe.id].vel or Vector3.zero
local offset=horizontal(state.pos-foe.feet)
local cross=offset.X*vel.Z-offset.Z*vel.X
if cross>.35 then e.strafeR+=1 elseif cross<-.35 then e.strafeL+=1 end
if previous and previous.weapon~=learnWeapon(foe) then e.attackSwitches+=1 end
if foe.model:GetAttribute('Using')=='shield' then e.shield+=1 end
if foe.model:GetAttribute('Gliding')==true then e.air+=1 end
e.seen+=1;e.lastSeen=os.time()
e.styles[style]=(e.styles[style] or 0)+1
local weapon=learnWeapon(foe)
if weapon~='' then e.weaponCounts[weapon]=(e.weaponCounts[weapon] or 0)+1 end
Brain.styleEntry(style).seen+=1
Brain.lastSeen[id]={name=e.name,style=style,t=now,weapon=weapon}
Brain.opponent=e.name
frame.f=id;frame.s=style
frame.d=math.floor((foe.feet-state.pos).Magnitude*10)/10
frame.e=math.floor((tonumber(foe.model:GetAttribute('Health')) or 0)*10)/10
frame.v=math.floor(vel.Magnitude*10)/10
Brain.dirty=true
end
local okOthers,others=pcall(World.targets)
if okOthers and type(others)=='table' then
local visited=0
for _,other in ipairs(others) do
if other and other.id~=(foe and foe.id) and (other.feet-state.pos).Magnitude<24 then
local e=Brain.entry(other)
local style=Brain.style(other)
local weapon=learnWeapon(other)
local prev=Brain.lastSeen[tostring(other.id)]
if prev and prev.weapon~=weapon then e.attackSwitches+=1 end
e.seen+=1
e.lastSeen=os.time()
e.styles[style]=(e.styles[style] or 0)+1
if weapon~='' then e.weaponCounts[weapon]=(e.weaponCounts[weapon] or 0)+1 end
Brain.lastSeen[tostring(other.id)]={name=e.name,style=style,t=now,weapon=weapon}
visited+=1
if visited>=6 then break end
end
end
end
Brain.frames[#Brain.frames+1]=frame
if #Brain.frames>110 then table.remove(Brain.frames,1) end
Brain.data.global.samples+=1
end
function Brain.death(reason)
if not options.learn then return end
if extra.telemetryDeath then extra.telemetryDeath(reason) end
local attacker=os.clock()-lastHurtAt<4 and recentAttackerId or nil
local last=attacker and Brain.lastSeen[tostring(attacker)]
local id=attacker and tostring(attacker) or (target and tostring(target.id))
local entry=id and Brain.data.opponents[id]
local mostSeen=nil
if entry and type(entry.styles)=='table' then
local n=-1
for kind,v in pairs(entry.styles)do
if type(v)=='number' and v>n then mostSeen=kind;n=v end
end
end
local style=last and last.style or mostSeen or Brain.planStyle or 'unknown'
local why=style=='elytra_spear' and 'Intercept high-speed spear before impact' or
(style=='mace' or style=='elytra_mace') and 'Evade predicted smash, protect totem' or
style=='sword' and 'Avoid prolonged unshielded melee' or
'Reduce exposure and avoid repeating the fatal route'
if entry then entry.deaths+=1 end
Brain.styleEntry(style).deaths+=1
Brain.data.global.deaths+=1
Brain.reward(style,Brain.plan,-4,false)
local copy={}
for _,frame in ipairs(Brain.frames)do copy[#copy+1]=frame end
local record={at=os.time(),by=entry and entry.name or last and last.name or 'unknown',
id=id,style=style,plan=Brain.plan,cause=reason or 'health zero',lesson=why,frames=copy,
source=Brain.life.lastSource,life=Brain.life.spawnCount,
lastHp=tonumber(player:GetAttribute('Health')) or 0,
recentAttacker=attacker and tostring(attacker) or nil,
mistakes=extra.telemetryMistakes and extra.telemetryMistakes() or nil,
archive='UnstableSMPFFA_death_'..tostring(Brain.data.global.deaths)..'.json'}
local deaths=Brain.data.deaths
deaths[#deaths+1]=record
if #deaths>15 then table.remove(deaths,1) end
Brain.data.global.episodes+=1
Brain.frames={};Brain.dirty=true
diag('brainDeath','Learned death vs '..style..' → '..why,0)
local wrote=Brain.save(true)
local verified=false
if wrote and type(readfile)=='function' then
local ok,contents=pcall(readfile,Brain.file)
if ok and type(contents)=='string' then
local parsed,data=pcall(Http.JSONDecode,Http,contents)
verified=parsed and type(data)=='table' and type(data.global)=='table'
and data.global.deaths==Brain.data.global.deaths
and type(data.deaths)=='table' and #data.deaths==#Brain.data.deaths
and data.deaths[#data.deaths] and data.deaths[#data.deaths].at==record.at
end
end
local archiveOK=false
if type(writefile)=='function' and type(readfile)=='function' then
local aok=pcall(function()
writefile(record.archive,Http:JSONEncode(record))
end)
if aok then
local ok,archRaw=pcall(readfile,record.archive)
if ok and type(archRaw)=='string' then
local decoded,arch=pcall(Http.JSONDecode,Http,archRaw)
archiveOK=decoded and type(arch)=='table' and arch.id==record.id
and arch.at==record.at and #((arch.frames or {}))==#copy
end
end
end
Brain.life.archiveVerified=archiveOK and true or false
Brain.life.archiveFile=record.archive
Brain.life.confirmedSave=verified and true or false
Brain.life.saveError=not verified and (Brain.saveError or 'main brain JSON readback mismatch') or
(not archiveOK and 'separate death archive not verified') or nil
diag('brainDeathSave',verified and (archiveOK and 'Main + archive death JSON verified on disk' or
'Main JSON saved; individual archive verification failed') or
'Death counted but disk verification failed: '..tostring(Brain.life.saveError),0)
end
function Brain.kill(n)
if not options.learn then return end
local count=math.clamp(n or 1,1,20)
Brain.data.global.kills+=count
local style=Brain.planStyle or 'unknown'
Brain.reward(style,Brain.plan,3*count,true)
local e=target and Brain.entry(target)
if e then e.kills+=count end
Brain.dirty=true
diag('brainKill','Server kills increased; rewarding '..Brain.plan..' vs '..style,1)
end
function Brain.snapshot()
local global=Brain.data.global
local n=0;for _ in pairs(Brain.data.opponents)do n+=1 end
local style=Brain.planStyle or 'unknown'
local e=Brain.data.styles[style]
local best={}
if e and e.arms then
for plan,a in pairs(e.arms) do best[#best+1]={plan=plan,tries=a.n,score=math.floor((a.reward or 0)*100)/100} end
table.sort(best,function(a,b)return a.score>b.score end)
end
return {file=Brain.file,loaded=Brain.restored,saved=Brain.fileWritten,
saveError=Brain.saveError,enabled=options.learn,opponents=n,deaths=global.deaths,
kills=global.kills,observedHits=global.observedHits,attempts=global.attempts,
confirmedHits=global.confirmedHits or 0,
confirmedDamage=math.floor((global.confirmedDamage or 0)*10)/10,
legacyEstimatedHits=global.legacyHpHits or global.observedHits or 0,
legacyEstimatedDamage=math.floor((global.legacyHpDamage or global.observedDamage or 0)*10)/10,
unmatchedServerHits=global.unmatchedConfirmedHits or 0,
unverifiedHpDrops=global.unverifiedHpDrops or 0,
damageTaken=math.floor(global.damageTaken*10)/10,
observedDamage=math.floor(global.observedDamage*10)/10,samples=global.samples,
current=Brain.opponent,style=style,plan=Brain.plan,learnedStyle=best,
detector={armed=Brain.life.armed,recorded=Brain.life.recorded,
spawns=Brain.life.spawnCount,events=Brain.life.detected,
lastSource=Brain.life.lastSource,lastDeathAt=Brain.life.lastDeathAt,
savedAndVerified=Brain.life.confirmedSave,
archiveVerified=Brain.life.archiveVerified,archiveFile=Brain.life.archiveFile,
saveError=Brain.life.saveError},
lastDeath=Brain.data.deaths[#Brain.data.deaths] and {
by=Brain.data.deaths[#Brain.data.deaths].by,
style=Brain.data.deaths[#Brain.data.deaths].style,
lesson=Brain.data.deaths[#Brain.data.deaths].lesson,
source=Brain.data.deaths[#Brain.data.deaths].source,
archive=Brain.data.deaths[#Brain.data.deaths].archive,
replayFrames=#(Brain.data.deaths[#Brain.data.deaths].frames or {})} or nil}

end


local Telemetry={indexFile='UnstableSMPFFA_telemetry_index.json',prefix='UnstableSMPFFA_telemetry_',
seq=0,session=tostring(os.time())..'-'..tostring(math.floor(os.clock()*1000)),
buffer={},events=0,frames=0,flushed=0,failed=0,lastFlush=os.clock(),
lastSnapshot=-1000,lastRich=-1000,lastRisk=-1000,nearby=0,nearby5=0,
terrainRisk=0,wasWeb=false,wasGround=true,lastNav=nil,pearl=nil,
planned=nil,patterns=nil,debug={},recentErrors={},pearlOutcome=nil}
function Telemetry.q(x,precision)
if type(x)~='number' or x~=x then return 0 end
return math.floor(x*(precision or 100)+.5)/(precision or 100)
end
function Telemetry.vec(v,p)
if not v then return nil end
return {Telemetry.q(v.X,p),Telemetry.q(v.Y,p),Telemetry.q(v.Z,p)}
end
Telemetry.patterns=Brain.data.micro
if type(Telemetry.patterns)~='table' then
Brain.data.micro={}
Telemetry.patterns=Brain.data.micro
Brain.dirty=true
end
if type(readfile)=='function' then
local ok,raw=pcall(readfile,Telemetry.indexFile)
if ok and type(raw)=='string' then
local good,d=pcall(Http.JSONDecode,Http,raw)
if good and type(d)=='table' then Telemetry.seq=math.max(0,math.floor(tonumber(d.seq) or 0)) end
end
end
function Telemetry.event(kind,attrs)
if not options.learn then return end
local important={unsafe_pearl_blocked=true,web_enter=true,routeFail=true,
webPearl=true,maceEscape=true,panic=true,chasePearl=true,
damage_taken=true,critMiss=true,webNoPearl=true,pitFailed=true}
if important[kind] then
Telemetry.recentErrors[#Telemetry.recentErrors+1]={at=Telemetry.q(os.clock(),10),kind=kind,
nav=string.sub(navMode,1,42),detail=attrs and attrs.message or nil}
while #Telemetry.recentErrors>36 do table.remove(Telemetry.recentErrors,1)end
end
if kind=='webPearl' or kind=='panic' or kind=='chasePearl' or
kind=='maceEscape' or kind=='pitPearl' or kind=='pitRescue' then
local state=Controller.state
if state and not Telemetry.pearl then
Telemetry.pearl={t=os.clock(),kind=kind,from=state.pos,
health=tonumber(player:GetAttribute('Health')) or 20,
expected=extra.webLand or (extra.pitPending and extra.pitPending.pos),
moved=false,landing=nil}
end
end
if #Telemetry.buffer>=1700 then Telemetry.flush(false) end
local data={t=Telemetry.q(os.clock(),1000),e=kind}
if type(attrs)=='table' then for k,v in pairs(attrs) do data[k]=v end end
Telemetry.buffer[#Telemetry.buffer+1]=data
Telemetry.events+=1
if #Telemetry.buffer>=340 then Telemetry.flush(false) end
end
extra.telemetryEvent=Telemetry.event
function Telemetry.flush(force)
if type(writefile)~='function' then return false end
if #Telemetry.buffer==0 then return true end
local now=os.clock()
if not force and #Telemetry.buffer<310 and now-Telemetry.lastFlush<18 then return false end
local batch=Telemetry.buffer
local fn=Telemetry.prefix..string.format('%06d',Telemetry.seq+1)..'.json'
local payload={v=1,session=Telemetry.session,seq=Telemetry.seq+1,
created=os.time(),duration=Telemetry.q(now-Telemetry.lastFlush),records=batch}
local ok,raw=pcall(Http.JSONEncode,Http,payload)
if not ok then Telemetry.failed+=1;return false end
local saved=pcall(writefile,fn,raw)
if not saved then Telemetry.failed+=1;return false end
Telemetry.seq+=1
Telemetry.buffer={}
Telemetry.flushed+=#batch
Telemetry.lastFlush=now
local index={v=1,seq=Telemetry.seq,flushed=Telemetry.flushed,session=Telemetry.session,
lastFile=fn,bytes=#raw,lastSaved=os.time()}
pcall(writefile,Telemetry.indexFile,Http:JSONEncode(index))
return true
end
function Telemetry.context(style,dist,hp)
local d=dist<3.2 and 'touch' or dist<7 and 'close' or dist<18 and 'mid' or 'far'
local h=hp<10 and 'low' or hp<16 and 'wounded' or 'healthy'
local crowd=Telemetry.nearby5>=2 and 'crowd' or 'solo'
local web=Controller.state and Controller.state.inWeb and 'web' or 'free'
local risk=Telemetry.terrainRisk>=2 and 'edge' or 'floor'
return table.concat({style or 'unknown',d,h,crowd,web,risk},'|')
end
function Telemetry.contextArm(key,plan)
local bag=Telemetry.patterns[key]
if not bag then
bag={n=0,arms={},updated=os.time(),style=string.match(key,'^[^|]+')}
Telemetry.patterns[key]=bag
end
local arm=bag.arms[plan]
if not arm then arm={n=0,ema=0,deal=0,take=0,deaths=0};bag.arms[plan]=arm end
return bag,arm
end
function Telemetry.finishPlan(isDeath)
local p=Telemetry.planned
if not p then return end
local elapsed=math.max(.1,os.clock()-p.t)
local reward=math.clamp((p.deal*1.6-p.take*1.85)/math.max(.8,elapsed),-5,5)
if p.webFail then reward-=1.0 end
if p.badPearl then reward-=1.7 end
if isDeath then reward-=5 end
local bag,arm=Telemetry.contextArm(p.key,p.plan)
arm.n=math.min(30000,(arm.n or 0)+1)
arm.ema=(arm.ema or 0)*.82+reward*.18
arm.deal=(arm.deal or 0)+p.deal
arm.take=(arm.take or 0)+p.take
if isDeath then arm.deaths=(arm.deaths or 0)+1 end
bag.n=(bag.n or 0)+1
bag.updated=os.time()
Brain.dirty=true
Telemetry.event('learn',{key=p.key,plan=p.plan,score=Telemetry.q(reward),dmg=Telemetry.q(p.deal),hurt=Telemetry.q(p.take),death=isDeath and 1 or 0})
Telemetry.planned=nil
end
function Telemetry.planScores(style,dist,hp)
local key=Telemetry.context(style,dist,hp)
if Telemetry.planned and (Telemetry.planned.key~=key or os.clock()-Telemetry.planned.t>1.3) then
Telemetry.finishPlan(false)
end
local bag=Telemetry.patterns[key]
local out={pressure=0,guard=0,flank=0,space=0}
if bag and bag.arms then
for plan,arm in pairs(bag.arms) do
if out[plan]~=nil then
local n=arm.n or 0
out[plan]=math.clamp((arm.ema or 0)*math.min(1,n/3)*.5,-1.7,1.7)
end
end
end
return out,key
end
function Telemetry.openPlan(style,plan,key)
if not options.learn then return end
if Telemetry.planned and Telemetry.planned.key==key and Telemetry.planned.plan==plan then return end
Telemetry.finishPlan(false)
Telemetry.planned={t=os.clock(),style=style,key=key,plan=plan,deal=0,take=0,webFail=false,badPearl=false}
Telemetry.event('decision',{key=key,plan=plan,style=style,nav=string.sub(navMode,1,44)})
end
function Telemetry.onHit(victim,damage)
local p=Telemetry.planned
if p then p.deal+=math.max(0,tonumber(damage) or 0) end
Telemetry.event('server_hit',{victim=tostring(victim),dmg=Telemetry.q(tonumber(damage) or 0),plan=Brain.plan})
end
function Telemetry.onHurt(attacker,damage)
local p=Telemetry.planned
if p then p.take+=math.max(0,tonumber(damage) or 0) end
Telemetry.event('damage_taken',{attacker=tostring(attacker or ''),dmg=Telemetry.q(damage),plan=Brain.plan})
end
function Telemetry.resolvePearl(died,state)
local p=Telemetry.pearl
if not p then return end
local now=os.clock()
local here=state and state.pos or (Controller.state and Controller.state.pos)
if here and not p.moved and (here-p.from).Magnitude>6.1 then
p.moved=true
p.landing=here
p.landedAt=now
Telemetry.event('pearl_displacement',{kind=p.kind,from=Telemetry.vec(p.from,10),actual=Telemetry.vec(here,10),
error=p.expected and Telemetry.q((p.expected-here).Magnitude) or nil})
end
local elapsed=now-p.t
if not died and (not p.moved and elapsed<3.8 or p.moved and now-p.landedAt<.75) then return end
local risky=false
if p.moved and here then
local floor=World.blockRay(here+Vector3.new(0,.3,0),Vector3.new(0,-1,0),5.1,{'Solid'})
risky=not floor or floor.normal.Y<.65 or
(state and state.inWeb==true) or (here.Y<-38)
end
local failed=died or (not p.moved) or risky
local memory=Brain.data.pearlMemory or {good=0,bad=0,byKind={}}
Brain.data.pearlMemory=memory
local by=memory.byKind[p.kind]
if not by then by={good=0,bad=0};memory.byKind[p.kind]=by end
if failed then
memory.bad=(memory.bad or 0)+1;by.bad=(by.bad or 0)+1
if Telemetry.planned then Telemetry.planned.badPearl=true end
else
memory.good=(memory.good or 0)+1;by.good=(by.good or 0)+1
end
Brain.dirty=true
Telemetry.event('pearl_result',{kind=p.kind,from=Telemetry.vec(p.from,10),
actual=Telemetry.vec(here,10),expected=Telemetry.vec(p.expected,10),
moved=p.moved and 1 or 0,unsafe=risky and 1 or 0,died=died and 1 or 0,
success=not failed and 1 or 0,elapsed=Telemetry.q(elapsed)})
Telemetry.pearl=nil
end
function Telemetry.mistakes()
local mistakes={}
local now=os.clock()
for i=#Telemetry.recentErrors,1,-1 do
local x=Telemetry.recentErrors[i]
if now-x.at<=12 and #mistakes<13 then mistakes[#mistakes+1]=x end
end
if Telemetry.terrainRisk>=2 then mistakes[#mistakes+1]={kind='edge_danger',risk=Telemetry.terrainRisk}end
if Telemetry.planned then mistakes[#mistakes+1]={kind='last_plan',name=Telemetry.planned.plan,
deal=Telemetry.q(Telemetry.planned.deal),taken=Telemetry.q(Telemetry.planned.take)}end
return mistakes
end
function Telemetry.death(reason)
Telemetry.resolvePearl(true)
Telemetry.event('death',{source=tostring(reason),plan=Brain.plan,
hp=Telemetry.q(player:GetAttribute('Health') or 0),records=Telemetry.frames,events=Telemetry.events})
Telemetry.finishPlan(true)
Telemetry.flush(true)
end
function Telemetry.sample(state)
if not options.learn or not state or player:GetAttribute('Alive')~=true then return end
local now=os.clock()
if now-Telemetry.lastSnapshot<.049 then return end -- nominal 20 Hz, avoid lag catchup
Telemetry.lastSnapshot=now
Telemetry.resolvePearl(false,state)
local hp=tonumber(player:GetAttribute('Health')) or 0
local f={t=Telemetry.q(now,1000),e='frame',tick=Controller.tickCount,
p=Telemetry.vec(state.pos,100),v=Telemetry.vec(state.vel,100),hp=Telemetry.q(hp,100),food=Telemetry.q(player:GetAttribute('Food') or 20,10),
ground=state.onGround and 1 or 0,web=state.inWeb and 1 or 0,
glide=state.gliding and 1 or 0,fall=Telemetry.q(state.fallDistance or 0),collide=state.hCollide and 1 or 0,
yaw=Telemetry.q(Controller.yaw,1000),pitch=Telemetry.q(Controller.pitch,1000),
charge=Telemetry.q(Hands.strength(Controller.alpha()),1000),
nav=string.sub(navMode,1,38),plan=Brain.plan,
mode=mode or '',holding=Hands.held() and Hands.held().id or '',
off=Hands.inv.offhand and Hands.inv.offhand.id or '',
near=Telemetry.nearby,close=Telemetry.nearby5,risk=Telemetry.terrainRisk}
local foe=target
if foe and foe.model and foe.model.Parent then
f.enemy=tostring(foe.id)
f.distance=Telemetry.q((foe.feet-state.pos).Magnitude)
f.enemyPos=Telemetry.vec(foe.feet,10)
f.enemyHp=Telemetry.q(tonumber(foe.model:GetAttribute('Health')) or 0,10)
f.enemyItem=learnWeapon(foe)
f.enemyUse=tostring(foe.model:GetAttribute('Using') or '')
f.enemyGlide=foe.model:GetAttribute('Gliding')==true and 1 or 0
f.enemyVel=Telemetry.vec(motion[foe.id] and motion[foe.id].vel,10)
end
Telemetry.buffer[#Telemetry.buffer+1]=f
Telemetry.frames+=1
if state.inWeb and not Telemetry.wasWeb then
if Telemetry.planned then Telemetry.planned.webFail=true end
Telemetry.event('web_enter',{p=Telemetry.vec(state.pos,10),nav=navMode})
elseif not state.inWeb and Telemetry.wasWeb then
Telemetry.event('web_exit',{p=Telemetry.vec(state.pos,10)})
end
Telemetry.wasWeb=state.inWeb
if Telemetry.lastNav~=navMode then
Telemetry.event('nav_change',{from=Telemetry.lastNav or '',to=navMode})
Telemetry.lastNav=navMode
end
if now-Telemetry.lastRich>.24 then
Telemetry.lastRich=now
local ok,all=pcall(World.targets)
if ok and type(all)=='table' then
local near5,near24=0,0
local details={}
for _,e in ipairs(all)do
local dist=(e.feet-state.pos).Magnitude
if dist<24 then near24+=1 end
if dist<5.5 then near5+=1 end
if dist<18 and #details<8 then
details[#details+1]={id=tostring(e.id),d=Telemetry.q(dist),hp=Telemetry.q(e.model:GetAttribute('Health') or 0),
pos=Telemetry.vec(e.feet,10),item=learnWeapon(e),use=e.model:GetAttribute('Using') or '',
glide=e.model:GetAttribute('Gliding')==true and 1 or 0}
end
end
Telemetry.nearby,Telemetry.nearby5=near24,near5
Telemetry.event('scan',{players=details,near=near24,close=near5})
end
end
if now-Telemetry.lastRisk>1.25 then
Telemetry.lastRisk=now
local failed=0
for _,delta in ipairs({Vector3.new(.8,0,0),Vector3.new(-.8,0,0),Vector3.new(0,0,.8),Vector3.new(0,0,-.8)})do
local loc=state.pos+delta
local hit=World.blockRay(loc+Vector3.new(0,1,0),Vector3.new(0,-1,0),5,{'Solid'})
if not hit or hit.normal.Y<.62 then failed+=1 end
end
Telemetry.terrainRisk=failed
Telemetry.event('terrain',{risk=failed,loc=Telemetry.vec(state.pos,10)})
end
if #Telemetry.buffer>=340 then Telemetry.flush(false) end
end
function Telemetry.snapshot()
local n=0;for _ in pairs(Telemetry.patterns)do n+=1 end
return {hz=20,richHz=4,frames=Telemetry.frames,events=Telemetry.events,
pending=#Telemetry.buffer,files=Telemetry.seq,flushed=Telemetry.flushed,failures=Telemetry.failed,
contexts=n,plan=Telemetry.planned and Telemetry.planned.plan,
pearls=Brain.data.pearlMemory and {good=Brain.data.pearlMemory.good,bad=Brain.data.pearlMemory.bad} or nil,
risk=Telemetry.terrainRisk,near=Telemetry.nearby,close=Telemetry.nearby5,
lastFile=Telemetry.prefix..string.format('%06d',Telemetry.seq)..'.json',
index=Telemetry.indexFile,session=Telemetry.session}
end
extra.telemetryFlush=Telemetry.flush
extra.telemetryScores=Telemetry.planScores
extra.telemetryOpenPlan=Telemetry.openPlan
extra.telemetryOnHit=Telemetry.onHit
extra.telemetryOnHurt=Telemetry.onHurt
extra.telemetryDeath=Telemetry.death
extra.telemetryMistakes=Telemetry.mistakes

local function los(t,origin,dest,web)
local vec = dest-origin
if vec.Magnitude < .1 then return true end
local hit = World.blockRay(origin,vec.Unit,vec.Magnitude,web and {'Solid','Webs'} or {'Solid'})
return not hit or hit.dist >= vec.Magnitude-.3
end
local function clearDistance(origin,dir,range)
local hit=World.blockRay(origin,dir,range,{'Solid','Webs'})
return hit and math.max(0,hit.dist) or range
end
extra.webAvoidPoint=function(pos,includeMemory)
if not pos then return false end
for _,height in ipairs({.24,.65,1.08,1.48}) do
if extra.Physics.webAt(pos+Vector3.new(0,height,0)) then return true end
end
if includeMemory~=false then
local now=os.clock()
for i=#extra.webHazards,1,-1 do
local area=extra.webHazards[i]
if now>area.expire then
table.remove(extra.webHazards,i)
elseif math.abs(area.pos.Y-pos.Y)<2.1 and
Vector3.new(area.pos.X-pos.X,0,area.pos.Z-pos.Z).Magnitude<area.radius then
return true
end
end
end
return false
end
extra.webLineBlocked=function(from,to,maxRange)
local delta=Vector3.new(to.X-from.X,0,to.Z-from.Z)
if delta.Magnitude<.1 then return false end
local distance=math.min(delta.Magnitude,maxRange or 5)
for r=.55,distance,.5 do
if extra.webAvoidPoint(from+delta.Unit*r) then return true end
end
return false
end
extra.markWebHazard=function(pos,ttl,radius)
if not pos then return end
extra.webHazards[#extra.webHazards+1]={pos=pos,expire=os.clock()+(ttl or 28),radius=radius or 2.5}
if #extra.webHazards>12 then table.remove(extra.webHazards,1) end
end

extra.routeStep=function(from,t,now,force)
local s=Controller.state
if not s or not options.path or not t then return nil end
local data=extra.route
local horizontalDist=Vector3.new(t.feet.X-s.pos.X,0,t.feet.Z-s.pos.Z).Magnitude
if not force and los(t,Controller.eye(),at(t),true) and not extra.webLineBlocked(s.pos,t.feet,5) then
extra.route=nil
return nil
end
if data and (data.targetId~=t.id or (data.goalPos-t.feet).Magnitude>4.8 or
now-data.started>9 or (data.route and data.index>#data.route)) then
extra.route=nil;data=nil
end
if not data then
if now-extra.lastRouteStart<1.3 or (t.feet-s.pos).Magnitude<3.2 then return nil end
extra.lastRouteStart=now
local step=1.6
local cx=math.floor(s.pos.X/step+.5)
local cz=math.floor(s.pos.Z/step+.5)
local start={gx=cx,gz=cz,x=s.pos.X,y=s.pos.Y,z=s.pos.Z,g=0,
f=(t.feet-s.pos).Magnitude*1.25,key=cx..':'..cz}
local walkGoal=t.feet
local flat=horizontal(walkGoal-s.pos)
if flat.Magnitude>26 then walkGoal=s.pos+flat.Unit*25 end
data={targetId=t.id,goalPos=t.feet,goal=walkGoal,step=step,root=s.pos,
open={start},nodes={[start.key]=start},closed={},route=nil,index=1,
started=now,visited=0,best=start,bestH=math.huge,done=false,lastFrame=-1000}
extra.route=data
diag('routeSearch','Planning a path around occlusion ('..math.floor((t.feet-s.pos).Magnitude)..' blocks)',5)
end
if not data.done and Controller.tickCount-data.lastFrame>=2 then
data.lastFrame=Controller.tickCount
for rep=1,8 do
if #data.open==0 or data.visited>430 then data.done=true;break end
local atIndex=1
for i=2,#data.open do
if data.open[i].f<data.open[atIndex].f then atIndex=i end
end
local node=table.remove(data.open,atIndex)
if not data.closed[node.key] then
data.closed[node.key]=true
data.visited+=1
local d=(Vector3.new(node.x,0,node.z)-Vector3.new(data.goal.X,0,data.goal.Z)).Magnitude
local height=math.abs(node.y-data.goal.Y)
local h=d+height*3
if h<data.bestH then data.best=node;data.bestH=h end
local targetReached=d<2.5 and height<2.1
local aimFrom=Vector3.new(node.x,node.y+1.2,node.z)
if targetReached and los(t,aimFrom,at(t),true) then
data.best=node
data.done=true
data.reached=true
break
end
for _,offset in ipairs({{1,0},{-1,0},{0,1},{0,-1},{1,1},{1,-1},{-1,1},{-1,-1}}) do
local ix,iz=node.gx+offset[1],node.gz+offset[2]
local key=ix..':'..iz
if not data.closed[key] and math.abs(ix*data.step-data.root.X)<27 and math.abs(iz*data.step-data.root.Z)<27 then
local x,z=ix*data.step,iz*data.step
local floor=World.blockRay(Vector3.new(x,node.y+2.0,z),Vector3.new(0,-1,0),4.8,{'Solid'})
if floor and floor.normal.Y>.6 then
local yy=floor.pos.Y
if yy-node.y<1.1 and yy-node.y>-1.7 and
not extra.webAvoidPoint(Vector3.new(x,yy,z)) then
local v=Vector3.new(x-node.x,0,z-node.z)
local dstep=v.Magnitude
local blocked=false
if dstep>.05 then
for _,elevation in ipairs({.6,1.42}) do
local start=Vector3.new(node.x,math.max(node.y,yy)+elevation,node.z)
local hit=World.blockRay(start,v.Unit,dstep+.16,{'Solid','Webs'})
if hit and hit.dist<dstep-.2 then blocked=true;break end
end
end
if not blocked then
local g=node.g+dstep+(yy>node.y and (yy-node.y)*2 or 0)
local old=data.nodes[key]
if not old or g<old.g then
local candidate={gx=ix,gz=iz,x=x,y=yy,z=z,key=key,g=g,parent=node}
local hh=(Vector3.new(x,0,z)-Vector3.new(data.goal.X,0,data.goal.Z)).Magnitude+math.abs(yy-data.goal.Y)*3
candidate.f=g+hh*1.25
data.nodes[key]=candidate
data.open[#data.open+1]=candidate
end
end
end
end
end
end
end
end
end
if data.done and not data.route then
local finish=data.best
local path={}
while finish and finish.parent and #path<75 do
table.insert(path,1,Vector3.new(finish.x,finish.y,finish.z))
finish=finish.parent
end
data.route=path
data.index=1
extra.diagStats.pathPlans+=1
if #path>0 then
diag('routeReady',string.format('A* waypoints %d, expanded %d, reached=%s',#path,data.visited,tostring(data.reached)),1)
else
diag('routeFail',string.format('No viable detour (%d nodes)',data.visited),4)
end
end
if data.route and #data.route>0 then
while data.index<=#data.route and (s.pos-data.route[data.index]).Magnitude<1.35 do
data.index+=1
end
local point=data.route[data.index]
if point then
local direction=horizontal(point-s.pos)
if direction.Magnitude>.01 then
local blocked=clearDistance(s.pos+Vector3.new(0,.9,0),direction,1.8)
if blocked<.9 and data.done then
extra.route=nil
extra.lastRouteStart=now-1
diag('routeStale','Path blocked by newly placed block; recalculating',4)
return nil
end
return point
end
else
extra.route=nil
end
end
return nil
end

local function chooseTarget(now)
local s=Controller.state
if not s then return nil end
local ok,ts=pcall(World.targets)
if not ok or type(ts)~='table' then return nil end
local best,bestScore
local locked=nil
if options.intercept and lockedTargetId and now-lastTeleportChase<3.6 then
for _,q in ipairs(ts) do
if q.id==lockedTargetId and (q.feet-s.pos).Magnitude<120 then locked=q;break end
end
end
for _,v in ipairs(ts) do sampleVelocity(v,now) end
if options.rage and Controller.state and Controller.state.gliding and extra.maceAI.flightTargetId then
for _,foe in ipairs(ts) do
if foe.id==extra.maceAI.flightTargetId and refreshTargetInfo(foe) and
(foe.feet-s.pos).Magnitude<70 then return foe end
end
end
for _,v in ipairs(ts) do
if v.id~=player:GetAttribute('EntityId') and (skippedTargets[v.id] or 0)<now then
local d=(v.feet-s.pos).Magnitude
if d>.1 and d<200 then
local eye=Controller.eye()
local visible=eye and los(v,eye,at(v),true)
local elevated=math.max(0,math.abs(v.feet.Y-s.pos.Y)-2)
local score=d+(visible and 0 or 12)+elevated*5
local hp=tonumber(v.model:GetAttribute('Health')) or 20
score=score-math.clamp(20-hp,0,15)*.15
if target and target.id==v.id then score=score-5 end
if extra.route and extra.route.targetId==v.id and now-extra.route.started<7 then
score=score-16 -- complete a planned detour instead of re-targeting every 150ms
end
if extra.trapVictimId==v.id and now-extra.trapVictimSince<5.5 and
(v.feet-s.pos).Magnitude<10 and extra.Physics.webAt(v.feet+Vector3.new(0,.45,0)) then
score=score-160
end
if locked and locked.id==v.id then score=score-95 end
if locked and locked.id~=v.id and d<4.8 then score=score-35 end
if d<5 then score=score-32 end
if d<2.5 then score=score-20 end
if recentAttackerId==v.id and now-lastHurtAt<4 and d<19 then
score=score-48
end
if not bestScore or score<bestScore then best,bestScore=v,score end
end
end
end
return best
end

local ARROW_V,ARROW_DRAG,ARROW_G = 3, .99, .05
local function flight(n)
local f=(1-ARROW_DRAG^n)/(1-ARROW_DRAG)
local drop=ARROW_G*ARROW_DRAG/(1-ARROW_DRAG)*(n-f)
return f,drop
end
local function arrowArc(eye,point,velocity)
local n=math.clamp((point-eye).Magnitude/ARROW_V,1,90)
local launch, future
for _=1,4 do
future = point+velocity*(n*.05)
local d = future-eye
local function requiredPower(ticks)
local f,drop=flight(ticks)
return math.sqrt(d.X*d.X+d.Z*d.Z+(d.Y+drop)^2)/math.max(.01,f)
end
local lo,hi=1,95
if requiredPower(hi)>ARROW_V then
local found=false
for tt=2,95,2 do
if requiredPower(tt)<=ARROW_V then hi=tt;lo=math.max(1,tt-2);found=true;break end
end
if not found then return nil end
else
hi=95
end
if requiredPower(lo)<ARROW_V then lo=1 end
for _=1,18 do
local mid=(lo+hi)*.5
if requiredPower(mid)>ARROW_V then lo=mid else hi=mid end
end
n=hi
local f,drop=flight(n)
local vec=Vector3.new(d.X/f,(d.Y+drop)/f,d.Z/f)
if vec.Magnitude<1e-4 then return nil end
launch=vec.Unit
end
return launch,n,future
end
local function arcUnblocked(eye,dir,n)
if not dir or not n then return false end
local prev=eye
local step=math.max(2,math.floor(n/12))
for k=step,math.ceil(n),step do
local f,drop=flight(math.min(n,k))
local pos=eye+dir*(ARROW_V*f)-Vector3.new(0,drop,0)
if not los(nil,prev,pos,true) then return false end
prev=pos
end
local f,drop=flight(n)
local dest=eye+dir*(ARROW_V*f)-Vector3.new(0,drop,0)
return los(nil,prev,dest,true)
end
local function bowAim(t)
local eye=Controller.eye()
if not eye then return nil end
local velocity=options.predict and sampleVelocity(t,os.clock()) or Vector3.zero
local dir,ticks=arrowArc(eye,at(t,math.min(t.height*.74,1.4)),velocity)
if not dir then return nil end
return dir,ticks,arcUnblocked(eye,dir,ticks)
end
local PEARL_SPEED,PEARL_G,PEARL_DRAG=1.5,.03,.99
local function pearlFlight(ticks)
local mult=(1-PEARL_DRAG^ticks)/(1-PEARL_DRAG)
return mult, PEARL_G*PEARL_DRAG/(1-PEARL_DRAG)*(ticks-mult)
end
local function pearlTrajectory(start,finish,velocity)
local flightTicks=math.clamp((finish-start).Magnitude/PEARL_SPEED,2,65)
local dir
for _=1,4 do
local predicted=finish+velocity*(flightTicks*.05)
local d=predicted-start
local function power(n)
local f,drop=pearlFlight(n)
return math.sqrt(d.X*d.X+d.Z*d.Z+(d.Y+drop)^2)/math.max(f,.01)
end
local lo,hi=1,80
local found=false
for i=2,80 do
if power(i)<=PEARL_SPEED then hi=i;lo=i-1;found=true;break end
end
if not found then return nil end
for _=1,12 do
local mid=(lo+hi)*.5
if power(mid)>PEARL_SPEED then lo=mid else hi=mid end
end
flightTicks=hi
local f,drop=pearlFlight(flightTicks)
local aim=Vector3.new(d.X/f,(d.Y+drop)/f,d.Z/f)
if aim.Magnitude<.01 then return nil end
dir=aim.Unit
end
return dir,flightTicks
end
local function pearlHighArc(start,finish)
local d=finish-start
local candidate=nil
local previous=nil
for ticks=2,85 do
local f,drop=pearlFlight(ticks)
local speed=(Vector3.new(d.X,d.Y+drop,d.Z)).Magnitude/math.max(.01,f)
if previous and previous.speed<=PEARL_SPEED and speed>PEARL_SPEED then
local lo,hi=ticks-1,ticks
for _=1,12 do
local mid=(hi+lo)/2
local a,b=pearlFlight(mid)
local required=Vector3.new(d.X,d.Y+b,d.Z).Magnitude/math.max(.01,a)
if required<=PEARL_SPEED then lo=mid else hi=mid end
end
local ff,gg=pearlFlight(lo)
local aim=Vector3.new(d.X/ff,(d.Y+gg)/ff,d.Z/ff)
if aim.Magnitude>.01 then candidate={dir=aim.Unit,ticks=lo} end
break
end
previous={speed=speed}
end
return candidate and candidate.dir or nil,candidate and candidate.ticks or nil
end
local function pearlPathClear(start,dir,n)
if not dir or not n or n>70 then return false end
local prev=start
local segments=math.max(8,math.ceil(n/2.5))
for i=1,segments do
local ticks=n*i/segments
local f,drop=pearlFlight(ticks)
local point=start+dir*(PEARL_SPEED*f)-Vector3.new(0,drop,0)
if not los(nil,prev,point,true) then return false end
prev=point
end
return true
end
local function pearlLandingSafe(dest)
if not dest then return false end
local recent=extra.pearlSafetyCache
if recent and os.clock()-recent.t<.28 and (recent.pos-dest).Magnitude<1.1 then
return recent.ok
end
local safe=0
for _,off in ipairs({Vector3.zero,Vector3.new(.75,0,0),Vector3.new(-.75,0,0),
Vector3.new(0,0,.75),Vector3.new(0,0,-.75)})do
local probe=dest+off
local floor=World.blockRay(probe+Vector3.new(0,.2,0),Vector3.new(0,-1,0),3.7,{'Solid'})
if floor and floor.normal.Y>.65 and floor.pos.Y>dest.Y-3.7 and
not extra.Physics.webAt(probe) and not extra.Physics.webAt(probe+Vector3.new(0,1,0)) then
safe+=1
end
end
local learnedRisk=Brain.data.pearlMemory
local required=learnedRisk and (learnedRisk.bad or 0)>=2 and 5 or 4
local valid=safe>=required and
not World.blockRay(dest+Vector3.new(0,.4,0),Vector3.new(0,1,0),1.45,{'Solid'})
extra.pearlSafetyCache={t=os.clock(),pos=dest,ok=valid}
if not valid and extra.telemetryEvent then
extra.telemetryEvent('unsafe_pearl_blocked',{landing=Telemetry.vec(dest,10),safeCorners=safe})
end
return valid
end
local function chasePearl(t,now)
local eye=Controller.eye()
if not eye or not refreshTargetInfo(t) then return nil end
local dest=at(t,math.min(t.height*.58,1.3))
if not pearlLandingSafe(dest) then return nil end
local vel=options.intercept and sampleVelocity(t,now) or Vector3.zero
if vel.Magnitude>11 then vel=vel.Unit*11 end
if not los(nil,eye,dest,true) then return nil end
local dir,n=pearlTrajectory(eye,dest,vel)
if not dir or not pearlPathClear(eye,dir,n) then return nil end
return dir,n
end
local lastEscapeScan,cachedEscapeDir=-1000,nil
local function escapePearl(t,now)
if now-lastEscapeScan<.24 then return cachedEscapeDir end
lastEscapeScan=now
cachedEscapeDir=nil
local state=Controller.state
if not state then return nil end
local eye=Controller.eye()
if not eye then return nil end
local away=t and horizontal(state.pos-t.feet) or -horizontal(realLook())
if away.Magnitude<.1 then away=Vector3.new(0,0,-1) end
local people=World.targets()
local bestDir,bestScore=nil,-math.huge
for _,deg in ipairs({0,22,-22,45,-45,70,-70,95,-95}) do
local a=math.rad(deg)
local d=Vector3.new(away.X*math.cos(a)-away.Z*math.sin(a),0,
away.X*math.sin(a)+away.Z*math.cos(a))
local point=state.pos+d*math.clamp(19+math.abs(deg)*.025,19,23)
local floorHit=World.blockRay(point+Vector3.new(0,10,0),Vector3.new(0,-1,0),24,{'Solid'})
if floorHit then
local dest=floorHit.pos+Vector3.new(0,1.7,0)
local clearHead=not World.blockRay(dest,Vector3.new(0,1,0),1.3,{'Solid'})
if clearHead and pearlLandingSafe(dest) and math.abs(dest.Y-state.pos.Y)<7 and los(nil,eye,dest,true) then
local dir,n=pearlTrajectory(eye,dest,Vector3.zero)
if dir and pearlPathClear(eye,dir,n) then
local enemyMin=math.huge
for _,other in ipairs(people) do
enemyMin=math.min(enemyMin,(other.feet-dest).Magnitude)
end
local free=clearDistance(dest,d,3.6)
local score=math.min(enemyMin,25)*3+free+away:Dot(d)*3-math.abs(dest.Y-state.pos.Y)*2
if enemyMin>7 and score>bestScore then bestDir,bestScore=dir,score end
end
end
end
end
cachedEscapeDir=bestDir
return bestDir
end

local function discAim(t)
local aim=at(t)
if options.predict then
local v=sampleVelocity(t,os.clock())
local flightT=math.clamp((aim-Controller.eye()).Magnitude/(1.6*20),0,.95)
aim=aim+v*flightT
end
return aimTo(aim)
end

local function turnCamera(dt)
if not running or not options.hunt or not desiredLook or not alive() then return end
local aim=desiredLook
local gliding=Controller.state and Controller.state.gliding and options.maceai
if gliding then
local pilot=extra.maceAI.flightLook
if pilot and pilot.Magnitude>.1 then
aim=pilot
else
local ahead=horizontal(realLook())
if ahead.Magnitude<.01 then ahead=Vector3.new(0,0,-1) end
aim=(ahead+Vector3.new(0,.17,0)).Unit
end
extra.rage.flightLockFrames+=1
end
if target and target.model and target.model.Parent and Controller.state and not preciseAim and
(target.feet-Controller.state.pos).Magnitude<6.5 and
mode~='heal' and mode~='food' and mode~='bow' and mode~='shield' and mode~='instant' and
not Controller.state.inWeb and not extra.trapMining then
aim=aimTo(at(target)) or aim
end
local yaw=math.atan2(-aim.X,-aim.Z)
local pitch=math.asin(math.clamp(aim.Y,-1,1))
if not options.smooth and not gliding then
Controller.yaw,Controller.pitch=yaw,pitch
return
end
dt=math.clamp(dt,0,.05)
local err=deltaYaw(Controller.yaw,yaw)
local perr=pitch-Controller.pitch
local gain=1-math.exp(-dt*38)
local yawCap=math.rad(gliding and (extra.maceAI.flightAvoiding and 360 or 225) or
(math.abs(err)>math.rad(65) and 1050 or 780))*dt
local pitchCap=math.rad(gliding and (extra.maceAI.flightAvoiding and 300 or 180) or 760)*dt
Controller.yaw=Controller.yaw+math.clamp(err*gain,-yawCap,yawCap)
Controller.pitch=math.clamp(Controller.pitch+math.clamp(perr*gain,-pitchCap,pitchCap),-math.pi/2,math.pi/2)
end

local function steer(moveDir)
local f=horizontal(realLook())
if f.Magnitude<.01 then return end
local r=Vector3.new(-f.Z,0,f.X)
local a=moveDir:Dot(f)
local b=moveDir:Dot(r)
wants.forward=a>.25
wants.back=a<-.45
wants.right=b>.26
wants.left=b<-.26
wants.sprint=wants.forward and not wants.back
end
local function navigate(t,dist,now)
local s=Controller.state
if not s or not options.path then
wants.forward=dist>2.6
wants.sprint=wants.forward
return
end
local to=horizontal(t.feet-s.pos)
if to.Magnitude<.1 then return end
local origin=s.pos+Vector3.new(0,.85,0)
local desired=to
local direct=clearDistance(origin,to,math.min(6,dist))
navMode='direct'
local webField=extra.webLineBlocked(s.pos,t.feet,math.min(5,dist))
local blocked=webField or direct<math.min(4.1,dist-.4)
if blocked or s.hCollide or stuckCount>0 then
navMode='flank'
local tick=Controller.tickCount
if flankHeading and tick<flankUntil then
desired=flankHeading
else
local bestScore=-math.huge
local choice=to
for _,deg in ipairs({0,25,-25,45,-45,70,-70,95,-95,135,-135,175,-175}) do
local theta=math.rad(deg*sideSign)
local d=Vector3.new(to.X*math.cos(theta)-to.Z*math.sin(theta),0,
to.X*math.sin(theta)+to.Z*math.cos(theta))
local free=clearDistance(origin,d,math.min(7,dist))
local head=clearDistance(origin+Vector3.new(0,1.0,0),d,math.min(3.5,dist))
local penalty=extra.webLineBlocked(s.pos,s.pos+d*math.min(dist,4),math.min(dist,4)) and 60 or 0
local score=free*.9+head*.5+d:Dot(to)*1.7-math.abs(deg)*.009-penalty
if deg*sideSign>0 then score=score+.6 end
if score>bestScore then bestScore,choice=score,d end
end
desired=choice
if blocked or s.hCollide then
flankHeading=choice
flankUntil=tick+math.max(10,math.floor(math.min(dist,8)*4))
end
end
else
flankHeading=nil
flankUntil=-1000
end
local pathPoint=extra.routeStep(s.pos,t,now,blocked or s.hCollide or stuckCount>0 or extra.route~=nil)
if pathPoint then
local pathDir=horizontal(pathPoint-s.pos)
if pathDir.Magnitude>.05 then
desired=pathDir
navMode='A* DETOUR / '..tostring(extra.route and extra.route.index or 0)
flankHeading=nil
flankUntil=-1000
end
end
if dist>2.4 then
local vec=horizontal(desired)
if vec.Magnitude>.1 and extra.webLineBlocked(s.pos,s.pos+vec.Unit*1.85,1.85) then
navMode='WEB FIELD: FIND SAFE DETOUR'
wants.forward=false;wants.back=false;wants.left=false;wants.right=false
wants.sprint=false
else
steer(desired)
end
end
if s.inWeb then wants.jump=true;wants.sprint=false;navMode='web escape' end
local low=clearDistance(s.pos+Vector3.new(0,.4,0),desired,1.4)
local high=clearDistance(s.pos+Vector3.new(0,1.6,0),desired,1.4)
if s.onGround and low<1.2 and high>=1.2 then wants.jump=true end
if s.onGround and s.hCollide then wants.jump=true end
local tnow=Controller.tickCount
if not lastMoved then lastMoved={pos=s.pos,tick=tnow} end
if tnow-lastMoved.tick>=22 then
if (s.pos-lastMoved.pos).Magnitude<.65 and dist>4 and (wants.forward or wants.left or wants.right) then
if stuckCount==0 then stuckSince=tnow end
stuckCount=math.min(3,stuckCount+1)
sideSign=-sideSign
flankHeading=nil
flankUntil=-1000
nextUnstick=tnow+25
else
stuckCount=math.max(0,stuckCount-1)
end
lastMoved={pos=s.pos,tick=tnow}
end
if stuckCount>=2 and s.onGround and not s.hCollide then wants.jump=true end
if stuckCount>=3 and tnow-stuckSince>46 then
skippedTargets[t.id]=now+5
target=nil
stuckCount=0
end
end

local function fleeFrom(t,urgent)
local s=Controller.state
if not s then return end
local away=horizontal(s.pos-t.feet)
if away.Magnitude<.01 then away=-horizontal(realLook()) end
local origin=s.pos+Vector3.new(0,.9,0)
local right=Vector3.new(-away.Z,0,away.X)
local optionsDir={away, horizontal(away+right), horizontal(away-right), right, -right}
local best,score=away,-math.huge
for _,v in ipairs(optionsDir) do
local free=clearDistance(origin,v,5)
local value=free*1.5+away:Dot(v)*1.5
if value>score then score,best=value,v end
end
steer(best)
wants.sprint=true
if s.onGround and clearDistance(s.pos+Vector3.new(0,.4,0),best,1.25)<1.1 then wants.jump=true end
if t and t.model and t.model.Parent then
desiredLook=aimTo(at(t)) or desiredLook
elseif not target then
desiredLook=(best+Vector3.new(0,.04,0)).Unit
end
navMode=urgent and 'RETREAT / HEAL' or 'TACTICAL RETREAT'
end

local function pitLanding(now,t)
if now-extra.lastPitScan<.32 then return extra.pitCached end
extra.lastPitScan=now
extra.pitCached=nil
local s=Controller.state
if not s or s.inWeb then return nil end
local eye=Controller.eye()
if not eye then return nil end
local targetDir=t and horizontal(t.feet-s.pos) or horizontal(realLook())
if targetDir.Magnitude<.1 then targetDir=Vector3.new(0,0,-1) end
local bestScore=-math.huge
for _,radius in ipairs({3.5,5.5,8,11,14}) do
for i=0,11 do
local phi=i*math.pi/6
local d=Vector3.new(math.cos(phi),0,math.sin(phi))
local guess=s.pos+d*radius
local ray=World.blockRay(guess+Vector3.new(0,10,0),Vector3.new(0,-1,0),18,{'Solid'})
if ray and ray.normal.Y>.6 then
local elevation=ray.pos.Y-s.pos.Y
if elevation>1.45 and elevation<8.2 then
local dest=ray.pos+Vector3.new(0,1.1,0)
local headFree=not World.blockRay(dest+Vector3.new(0,.15,0),Vector3.new(0,1,0),1.5,{'Solid'})
local nearCliff=clearDistance(dest,d,1.2)>1
if headFree and nearCliff then
local dir,n=pearlTrajectory(eye,dest,Vector3.zero)
if not dir or not pearlPathClear(eye,dir,n) then
dir,n=pearlHighArc(eye,dest)
end
if dir and pearlPathClear(eye,dir,n) then
local score=elevation*2.1-radius*.35+d:Dot(targetDir)*2.5
if score>bestScore then
extra.pitCached={dir=dir,n=n,point=dest,height=elevation,score=score}
bestScore=score
end
end
end
end
end
end
end
return extra.pitCached
end
local function pitRescue(t,dist,tick,now)
local s=Controller.state
if not options.pit or not s or s.inWeb or mode then return false end
local higher=t and t.feet.Y-s.pos.Y>2.5
local trapped=(higher and (s.hCollide or stuckCount>=1)) or (stuckCount>=2 and dist>5)
if not trapped and tick>extra.pitUntil then return false end
local floor=pitLanding(now,t)
if floor and options.pearl and tick-lastPearl>32 and tick-extra.lastPitPearl>64 then
local idx,stack=slotFor(function(it) return it.id=='ender_pearl' end)
if idx then
desiredLook=floor.dir
preciseAim=true
wants.sprint=false
navMode='PIT: AIMING SAFE LEDGE'
if equip(idx) and angle(realLook(),floor.dir)<math.rad(6.2) then
if useInstant(stack,floor.dir) then
extra.lastPitPearl=tick
lastPearl=tick
extra.pitUntil=tick+24
extra.pitPending={y=s.pos.Y,tick=tick,height=floor.height}
diag('pitPearl',string.format('Pearl attempt toward ledge +%.1f at distance %.1f',floor.height,(floor.point-s.pos).Magnitude),0)
navMode='PIT: PEARL ASCENT'
end
end
return true
end
end
if trapped and s.hCollide then
local away=t and horizontal(s.pos-t.feet) or -horizontal(realLook())
if away.Magnitude<.1 then away=Vector3.new(0,0,-1) end
local side=Vector3.new(-away.Z,0,away.X)*(tick%44<22 and 1 or -1)
local preferred=horizontal(away*.7+side*.8)
if clearDistance(s.pos+Vector3.new(0,.7,0),preferred,2.7)>1.8 then
steer(preferred)
wants.jump=false
wants.sprint=true
navMode='PIT: BACKTRACK / FIND RAMP'
diag('pitNoPearl','No safe elevated pearl trajectory, moving away from wall',5)
return true
end
end
return false
end

extra.webEscapeDir=function(now,t)
if now-extra.webPearlScan<.22 then return extra.webPearlDirection end
extra.webPearlScan=now
extra.webPearlDirection=nil
extra.webLand=nil
local state=Controller.state
local eye=Controller.eye()
if not state or not eye then return nil end
local base=t and horizontal(state.pos-t.feet) or -horizontal(realLook())
if base.Magnitude<.01 then base=Vector3.new(0,0,-1) end
local best,bestScore=nil,math.huge
local enemies=World.targets()
for _,degrees in ipairs({0,30,-30,60,-60,90,-90,120,-120,150,-150,180}) do
local a=math.rad(degrees)
local d=Vector3.new(base.X*math.cos(a)-base.Z*math.sin(a),0,
base.X*math.sin(a)+base.Z*math.cos(a))
local border=nil
for n=1,34 do
local range=n*.3
local q=state.pos+d*range
if not extra.Physics.webAt(q+Vector3.new(0,.35,0)) and
not extra.Physics.webAt(q+Vector3.new(0,1.1,0)) then
border=range
break
end
end
if border then
for _,extraBlocks in ipairs({1.2,1.8,2.6}) do
local radius=border+extraBlocks
if radius<12 then
local q=state.pos+d*radius
local floor=World.blockRay(q+Vector3.new(0,4,0),Vector3.new(0,-1,0),10,{'Solid'})
if floor and floor.normal.Y>.65 then
local landing=floor.pos+Vector3.new(0,1.02,0)
local level=math.abs(landing.Y-state.pos.Y)
local webFree=not extra.Physics.webAt(landing+Vector3.new(0,.3,0)) and
not extra.Physics.webAt(landing+Vector3.new(0,1.0,0)) and
not extra.Physics.webAt(landing+Vector3.new(0,1.5,0))
if level<2.3 and webFree and
not World.blockRay(landing+Vector3.new(0,.2,0),Vector3.new(0,1,0),1.8,{'Solid'}) then
local dir,n=pearlTrajectory(eye,landing,Vector3.zero)
if dir and n and n<24 then
local clear=true
local prev=eye
for k=1,math.max(6,math.ceil(n*2)) do
local tm=n*k/math.max(6,math.ceil(n*2))
local f,drop=pearlFlight(tm)
local pos=eye+dir*(PEARL_SPEED*f)-Vector3.new(0,drop,0)
local dx=pos-prev
if dx.Magnitude>.05 then
local hit=World.blockRay(prev,dx.Unit,dx.Magnitude,{'Solid'})
if hit and hit.dist<dx.Magnitude-.08 then clear=false;break end
end
prev=pos
end
if clear then
local nearest=math.huge
for _,e in ipairs(enemies) do nearest=math.min(nearest,(e.feet-landing).Magnitude) end
local score=radius+level*2+math.max(0,4-nearest)*5-extraBlocks*.12
if score<bestScore then
best,bestScore=dir,score
extra.webLand=landing
end
end
end
end
end
end
end
end
end
extra.webPearlDirection=best
return best
end
local function webEscape(tick)
local state=Controller.state
if not options.webs or not state or not state.inWeb then
webSince=-1000
if extra.webMining then
pcall(function()Input.setVirtual('attack',false)end)
extra.webMining=false
end
return false
end
if webSince<0 then
webSince=tick
extra.webEntryPos=state.pos
extra.markWebHazard(state.pos,32,1.25)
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
local threat,closestDist=nil,math.huge
for _,person in ipairs(people) do
local d=(person.feet-s.pos).Magnitude
if d<14 and d<closestDist then
local held=person.model:GetAttribute('Held')
local weapon=''
if type(held)=='string' and #held<650 then
local good,data=pcall(Http.JSONDecode,Http,held)
if good and type(data)=='table' then weapon=tostring(data.id or '') end
end
local ranged=weapon=='bow' or weapon=='crossbow' or weapon=='trident' or weapon:find('throwing_disc')
local limit=ranged and 13 or 5
if d<limit and los(person,person.feet+Vector3.new(0,1,0),Controller.eye(),true) then
local aggressive=(recentAttackerId==person.id and now-lastHurtAt<2.5)
local facing=true
local head=person.model.PrimaryPart
if head then
local look=horizontal(head.CFrame.LookVector)
local toward=horizontal(s.pos-person.feet)
if look.Magnitude>.1 and toward.Magnitude>.1 then facing=look:Dot(toward)>-.15 end
end
if aggressive or facing or d<2.8 then
threat,closestDist=person,d
end
end
end
end
return threat~=nil,threat and threat.feet or nil,threat
end

local function enemyHeldId(enemy)
if not enemy or not enemy.model then return nil end
local raw=enemy.model:GetAttribute('Held')
if type(raw)~='string' or #raw>1000 then return nil end
local ok,obj=pcall(Http.JSONDecode,Http,raw)
return ok and type(obj)=='table' and obj.id or nil
end
extra.exposure=function(t,now)
if not t or not t.model or not Controller.state then return false,'no target' end
if t.model:GetAttribute('Using')=='shield' then return false,'blocking' end
local item=enemyHeldId(t) or ''
local meleeWeapon=(item:find('sword')~=nil or item:find('axe')~=nil or
item:find('spear')~=nil or item=='mace' or item:find('trident')~=nil)
local near=horizontal(Controller.state.pos-t.feet)
local looking=false
local root=t.model.PrimaryPart
if root and near.Magnitude>.1 then
looking=horizontal(root.CFrame.LookVector):Dot(near)>0.26
end
local vel=motion[t.id] and motion[t.id].vel or Vector3.zero
local retreating=near.Magnitude>.1 and vel:Dot(-near)>1.7
local freshDamage=(recentAttackerId==t.id and now-lastHurtAt<3.2)
local unarmed=not meleeWeapon
local idle=(not freshDamage and now-lastHurtAt>3.4)
local vulnerable=unarmed or (retreating and not freshDamage) or
(not looking and idle) or (idle and not meleeWeapon)
local why=unarmed and ('no melee weapon: '..item) or
(retreating and 'retreating') or (not looking and 'looking away') or
(idle and 'not dealing damage') or 'actively fighting'
return vulnerable,why
end

extra.predictMaceDrop=function(enemy,velocity,me)
if not enemy or not enemy.feet or not me then return nil end
local elevation=enemy.feet.Y-me.Y
if elevation<1.15 or elevation>52 then return nil end
local x,z=enemy.feet.X,enemy.feet.Z
local y=enemy.feet.Y
local vy=math.clamp(velocity.Y/20,-3.8,2.2)
local vx=math.clamp(velocity.X/20,-3.0,3.0)
local vz=math.clamp(velocity.Z/20,-3.0,3.0)
local contact=nil
local landing=nil
for tick=1,54 do
x+=vx;z+=vz
vy=(vy-Config.GRAVITY)*(Config.DRAG_Y or .98)
y+=vy
vx*=.997;vz*=.997
if not contact and y<=me.Y+2.15 then
contact={point=Vector3.new(x,me.Y,z),tt=tick*.05,vertical=velocity.Y}
end
if y<=me.Y+.15 then
landing=Vector3.new(x,me.Y,z)
break
end
end
if not contact then return nil end
return {point=contact.point,tt=contact.tt,
landing=landing or Vector3.new(x,me.Y,z),
separation=Vector3.new(x-me.X,0,z-me.Z).Magnitude}
end

local function smashDanger(now)
if not options.smashguard or not Controller.state then return nil end
if now-extra.lastSmashScan<.05 then return extra.smashCached end
extra.lastSmashScan=now
local s=Controller.state
local ok,ts=pcall(World.targets)
if not ok then extra.smashCached=nil;return nil end
local best,bestScore=nil,-math.huge
for _,e in ipairs(ts) do
local held=enemyHeldId(e)
if held=='mace' then extra.maceLastSeen[e.id]=now end
if held and held:find('spear',1,true) then extra.glideSpearCache[e.id]=now end
local gliding=options.elytra and e.model:GetAttribute('HasElytra')==true and e.model:GetAttribute('Gliding')==true
local elevation=e.feet.Y-s.pos.Y
local v=sampleVelocity(e,now)
local hasMace=held=='mace' or (now-(extra.maceLastSeen[e.id] or -1000)<2.6)
local potentiallyMace=hasMace or (held=='wind_charge' and elevation>3.1)
local spear=(held and held:find('spear',1,true)) or
(now-(extra.glideSpearCache[e.id] or -1000)<1.8)
if gliding and (e.feet-s.pos).Magnitude<51 then
local root=e.model.PrimaryPart
local rootV=root and root.AssemblyLinearVelocity/Config.BLOCK or Vector3.zero
if rootV.Magnitude<1 or rootV.Magnitude>82 then rootV=v end
local motionV=rootV.Magnitude>v.Magnitude and rootV or v
local rel=s.pos-e.feet
local relativeV=motionV-s.vel*20
local closing=rel:Dot(relativeV)>1
local approach=math.clamp(rel:Dot(relativeV)/math.max(relativeV:Dot(relativeV),1),0,1.65)
local closest=(rel-relativeV*approach).Magnitude
local error=rel-relativeV*approach
local sep=Vector3.new(error.X,0,error.Z).Magnitude
local lossPenalty=options.learn and math.min(3,Brain.styleEntry(spear and 'elytra_spear' or 'elytra_mace').deaths or 0) or 0
if closing and approach<1.55+lossPenalty*.12 and
closest<6.2+lossPenalty*.5 and motionV.Magnitude>5 then
local spearAttack=spear and not hasMace
local score=26-closest*2.0-approach*3+(spearAttack and 10 or 0)+(hasMace and 5 or 0)
if score>bestScore then
bestScore=score
best={enemy=e,velocity=motionV,point=e.feet+motionV*approach,
tt=math.max(.05,approach),elevation=elevation,separation=sep,
closest=closest,gliding=true,spear=spearAttack,
kind=spearAttack and 'spear' or 'glider',possibleMace=hasMace}
end
end
end
if potentiallyMace then
local flat=Vector3.new(e.feet.X-s.pos.X,0,e.feet.Z-s.pos.Z).Magnitude
local airborne=World.airborne(e.model)
local falling=airborne and (v.Y<-1.15 or (elevation>6 and v.Y<.45))
if falling and elevation>1.35 and elevation<52 and flat<22 then
local approach=extra.predictMaceDrop(e,v,s.pos)
if approach then
local sep=Vector3.new(approach.point.X-s.pos.X,0,approach.point.Z-s.pos.Z).Magnitude
if sep<11 and approach.tt<1.8 then
local loss=options.learn and math.min(3,Brain.styleEntry(gliding and 'elytra_mace' or 'mace').deaths or 0) or 0
local score=22-sep*1.45-approach.tt*3+(held=='mace' and 5 or 0)+loss*.7
if score>bestScore then
bestScore=score
best={enemy=e,velocity=v,point=approach.point,landing=approach.landing,
tt=approach.tt,elevation=elevation,separation=sep,
closest=sep,gliding=gliding,possibleMace=true,kind='mace'}
end
end
end
end
end
end
if options.rage then
for _,e in ipairs(ts) do
local held=enemyHeldId(e)
local level=e.feet.Y-s.pos.Y
local flat=horizontal(e.feet-s.pos).Magnitude
if flat<17 and level>2.0 and level<40 and
(held=='mace' or (now-(extra.maceLastSeen[e.id] or -1000))<1.7) and
World.airborne(e.model) then
local v=sampleVelocity(e,now)
local g=32
local eta=(v.Y+math.sqrt(math.max(0,v.Y*v.Y+2*g*(level-1.05))))/g
eta=math.clamp(eta,.05,1.45)
local point=e.feet+horizontal(v)*eta
local drift=s.pos+horizontal(s.vel)*math.clamp(eta*20,0,10)
local miss=horizontal(point-drift).Magnitude
if eta<1.42 and miss<7.5 and
(v.Y<-.5 or (v.Y>0.4 and level>3.5)) then
local score=21+math.max(0,1.1-eta)*4+(7.5-miss)*1.8
if score>bestScore then
bestScore=score
best={enemy=e,velocity=v,point=point,landing=point,
tt=eta,elevation=level,separation=miss,closest=miss,
gliding=e.model:GetAttribute('Gliding')==true,
possibleMace=true,kind='mace_apex',rageEarly=true}
extra.rage.defenseReads+=1
end
end
end
end
end
if best then
extra.maceState.detections+=1
extra.maceState.lastSeparation=best.separation
extra.maceState.lastEta=best.tt
end
extra.smashCached=best
return best
end
extra.smashEvade=function(smash,dryRun)
local s=Controller.state
if not s or not smash then return false end
local impact=Vector3.new(smash.point.X,s.pos.Y,smash.point.Z)
local away=horizontal(s.pos-impact)
if away.Magnitude<.01 then away=horizontal(s.pos-smash.enemy.feet) end
if away.Magnitude<.01 then away=Vector3.new(0,0,1) end
local best,bestScore=nil,-math.huge
local origin=s.pos+Vector3.new(0,.75,0)
local horizon=math.clamp((smash.tt or .6)*4.5+.65,1.15,5.2)
for i=0,15 do
local phi=math.pi*2*i/16
local direction=Vector3.new(math.cos(phi),0,math.sin(phi))
local free=clearDistance(origin,direction,math.max(4,horizon))
local reach=math.min(horizon,free-.22)
if reach>.80 then
local valid=true
for _,d in ipairs({math.min(1.4,reach),math.min(2.6,reach),reach}) do
local point=s.pos+direction*d
local floor=World.blockRay(point+Vector3.new(0,2.3,0),Vector3.new(0,-1,0),5.5,{'Solid'})
if not floor or floor.normal.Y<.65 or
math.abs(floor.pos.Y-s.pos.Y)>2 or
extra.webAvoidPoint(point) then
valid=false
break
end
end
if valid then
local landing=s.pos+direction*reach
local separation=Vector3.new(landing.X-impact.X,0,landing.Z-impact.Z).Magnitude
local momentum=Vector3.new(s.vel.X,0,s.vel.Z)*math.min(6,math.max(0,(smash.tt or .5)*9))
local future=landing+momentum
local futureSep=Vector3.new(future.X-impact.X,0,future.Z-impact.Z).Magnitude
local score=separation*2.15+futureSep*1.7+reach*.35+direction:Dot(away)*1.15
if extra.dodgeLock and os.clock()<extra.dodgeLockUntil then
score+=math.max(0,direction:Dot(extra.dodgeLock))*3.5
end
if options.learn and smash.enemy and not dryRun then
local line=horizontal(smash.enemy.feet-s.pos)
local side=(line.X*direction.Z-line.Z*direction.X)>=0 and 'right' or 'left'
score+=Brain.dodgeScore(smash.enemy,side)
end
if score>bestScore then bestScore,best=score,direction end
end
end
end
if dryRun then return {safe=best~=nil,dir=best,score=bestScore} end
if not best then
extra.maceState.blockedRetreats+=1
navMode='MACE: NO SAFE LATERAL FLOOR / TOTEM'
return false
end
extra.dodgeLock=best
extra.dodgeLockUntil=os.clock()+.28
steer(best)
wants.sprint=true
wants.jump=false -- never jump into the descending mace hitbox
wants.sneak=false
if os.clock()-(extra.maceState.lastDodgeAt or -1000)>.45 then
extra.maceState.urgentDodges+=1
extra.maceState.lastDodgeAt=os.clock()
end
if options.learn and smash.enemy and (not Brain.dodge or os.clock()-Brain.dodge.t>1) then
local toward=horizontal(smash.enemy.feet-s.pos)
local side=(toward.X*best.Z-toward.Z*best.X)>=0 and 'right' or 'left'
Brain.dodgeAttempt(smash.enemy,side,Brain.style(smash.enemy))
end
desiredLook=aimTo(at(smash.enemy)) or desiredLook
navMode=smash.spear and 'ELYTRA SPEAR: SAFE SIDE DODGE' or 'MACE: SAFE SIDE DODGE'
return true
end

local function trySmashTrap(threat,tick)
if not options.smashguard or not Controller.state then return false end
local s=Controller.state
if s.inWeb then extra.trapBatch=nil;return false end
local batch=extra.trapBatch
if batch and (tick-batch.start>42 or not alive() or
(threat and (threat.enemy.id~=batch.victim or threat.tt<.95 or
Vector3.new((threat.landing or threat.point).X-batch.ref.X,0,
(threat.landing or threat.point).Z-batch.ref.Z).Magnitude>2.0))) then
diag('trapBatchCancel','Trap expired or new urgent attacker',2)
extra.trapBatch=nil
batch=nil
end
if not batch then
if not threat or tick-extra.lastTrapAt<18 or threat.spear then return false end
if threat.tt<1.10 or threat.tt>2.15 or threat.separation>8 then return false end
local landing=threat.landing or threat.point
local bx=math.floor(landing.X-.5)
local bz=math.floor(landing.Z-.5)
local aimCells={}
local eye=Controller.eye()
if not eye then return false end
for dx=0,1 do for dz=0,1 do
local landingRay=World.blockRay(Vector3.new(bx+dx+.5,threat.point.Y+5,bz+dz+.5),
Vector3.new(0,-1,0),11,{'Solid'})
if landingRay and landingRay.normal.Y>.65 then
local cell=landingRay.cell+Vector3.new(0,1,0)
local loc=cell+Vector3.new(.5,.1,.5)
local selfFuture=s.pos+Vector3.new(s.vel.X,0,s.vel.Z)*math.min(12,threat.tt*20)
if not extra.Physics.webAt(loc) and (loc-s.pos).Magnitude>2.05 and
Vector3.new(loc.X-selfFuture.X,0,loc.Z-selfFuture.Z).Magnitude>1.8 and (loc-s.pos).Magnitude<4.55 then
aimCells[#aimCells+1]={cell=cell,pos=loc,floor=landingRay.cell,
aim=landingRay.pos,score=Vector3.new(loc.X-landing.X,0,loc.Z-landing.Z).Magnitude*2+(loc-s.pos).Magnitude*.25}
end
end
end end
if #aimCells==0 then return false end
table.sort(aimCells,function(a,b)return a.score<b.score end)
batch={cells=aimCells,index=1,sent=0,start=tick,victim=threat.enemy.id,
ref=landing,lastAction=-1000}
extra.trapBatch=batch
extra.diagStats.trapAttempt+=1
diag('trapPlan',string.format('2x2 cobweb field %d/4 cells, ETA %.2fs',#aimCells,threat.tt),1)
end
local id,stack=slotFor(function(it)return it.id=='cobweb' end)
if not id or (stack.count or 1)<=0 then extra.trapBatch=nil;return false end
if mode then return true end
if not equip(id) then
navMode='WEB x4: EQUIP'
return true
end
local eye=Controller.eye()
if not eye then extra.trapBatch=nil;return false end
while batch.index<=#batch.cells do
local c=batch.cells[batch.index]
local dir=aimTo(c.aim)
local blocked=not dir or (c.pos-s.pos).Magnitude>4.65 or extra.Physics.webAt(c.pos)
if not blocked then
local hit=World.blockRay(eye,dir,4.5,{'Solid','Rails','Webs'})
blocked=not hit or hit.normal.Y<.6 or (hit.cell-c.floor).Magnitude>.1
end
if not blocked then
desiredLook=dir
preciseAim=true
navMode=string.format('WEB FIELD: %d/%d',batch.index,#batch.cells)
if angle(realLook(),dir)<math.rad(11) then
if useInstant(stack,dir) then
extra.lastTrapAt=tick
batch.lastAction=tick
extra.recentTrapPos=c.pos
extra.trapVictimId=batch.victim
extra.trapVictimSince=os.clock()
extra.lastTrapLife=os.clock()
extra.ownWebs[#extra.ownWebs+1]={pos=c.pos,at=os.clock()}
extra.diagStats.traps+=1
batch.sent+=1
diag('maceTrap',string.format('2x2 web %d/%d at %s',batch.index,#batch.cells,tostring(c.pos)),.02)
batch.index+=1
end
end
return true
end
batch.index+=1
end
local confirmed=0
for _,c in ipairs(batch.cells) do
if extra.Physics.webAt(c.pos) then confirmed+=1 end
end
extra.trapBatch=nil
navMode='WEB FIELD: COMPLETE'
if batch.sent>0 then extra.diagStats.webFields+=1 end
diag('webField',string.format('2x2: sent %d/%d, replicated webs %d/%d',
batch.sent,#batch.cells,confirmed,#batch.cells),.2)
return true
end
local function snapshot(look)
local s=Controller.state
return {fall=s.fallDistance,ground=s.onGround,sprint=s.sprinting,
water=s.inWater,gliding=s.gliding,vel=s.vel,pos=s.pos,look=look,
swap=false,predicted=true}
end
local function melee(t,dist,aim,tick)
if mode or dist>4 then return false end
local s=Controller.state
if not s or math.abs(t.feet.Y-s.pos.Y)>2.5 then return false end
local now=os.clock()
local blocking=options.axebreak and t.model:GetAttribute('Using')=='shield'
local weapon=slotFor(function(it,def) return def.kind==(blocking and 'axe' or 'sword') end)
if not weapon and blocking then blocking=false;weapon=slotFor(function(it,def)return def.kind=='sword' end) end
if not weapon or not equip(weapon) then return true end
local speed=Hands.heldDef().speed or 4
local delay=math.max(5,math.ceil(20/speed))
local charge=Hands.strength(Controller.alpha()) -- EXACT input of center-screen HUD
local vulnerable,why=extra.exposure(t,now)
local hp=tonumber(player:GetAttribute('Health')) or 20
local critical=not s.onGround and s.fallDistance>.024 and s.vel.Y<-.003 and
not s.inWater and not s.inWeb and not s.sprinting
local webVictim=(extra.trapVictimId==t.id and now-extra.trapVictimSince<6) or
extra.Physics.webAt(t.feet+Vector3.new(0,.45,0)) or
extra.Physics.webAt(t.feet+Vector3.new(0,1.0,0))
local proactiveCrit=hp>=15.5 and dist<3.12 and
not (extra.maceAI and extra.maceAI.phase) and not s.gliding
local canCrit=options.crit and (vulnerable or proactiveCrit) and not blocking and not webVictim and hp>13.2 and
not s.inWater and not s.inWeb and not
(extra.smashCached and extra.smashCached.separation<9 and extra.smashCached.tt<2.1)
if canCrit and dist<3.18 and dist>.6 and not s.gliding then
local roof=World.blockRay(s.pos+Vector3.new(0,1.65,0),Vector3.yAxis,1.05,{'Solid'})
if not roof then wants.jump=true;wants.sprint=false end
end
if not canCrit and tick-lastAttack<delay then return true end
local cycle=extra.critCycle
if cycle and (cycle.id~=t.id or tick-cycle.start>18 or not canCrit or dist>3.55) then
extra.critCycle=nil
cycle=nil
end
if canCrit and not cycle and s.onGround and dist<3.18 and dist>.68 and
tick-lastCritJump>=7 then
local ceiling=World.blockRay(s.pos+Vector3.new(0,1.65,0),Vector3.new(0,1,0),1.05,{'Solid'})
if not ceiling then
extra.critCycle={id=t.id,start=tick,seenAir=false,reason=why}
extra.critStats.started+=1
wants.jump=true
wants.sprint=false
wants.forward=dist>2.25
lastCritJump=tick
navMode='CRIT: JUMP WINDUP'
diag('critStart','Jump for vulnerability: '..why,1.4)
return true
end
end
cycle=extra.critCycle
if cycle and cycle.id==t.id then
wants.sprint=false
wants.back=false
if not s.onGround and not cycle.seenAir then
cycle.seenAir=true
extra.critStats.actualJumps+=1
end
if cycle.seenAir and s.onGround then
extra.critCycle=nil
extra.critStats.landMiss+=1
if charge>=.94 then extra.critStats.groundFallback+=1 end
cycle=nil
navMode='CRIT: LANDING / INSTANT RE-ENGAGE'
elseif not critical then
wants.jump=true -- never release the held jump during an active crit hop
if dist>2.45 then wants.forward=true end
navMode='CRIT: WAIT FOR DESCENT'
return true
else
navMode='CRIT: DESCENDING HIT'
end
elseif canCrit and not critical and not s.onGround then
wants.sprint=false
return true
end
local trainedCharge=(options.learn and Brain.planStyle and Brain.styleEntry(Brain.planStyle).charge) or .955
if canCrit and charge<trainedCharge then
navMode='CRIT: CHARGE '..string.format('%.0f%%',charge*100)
return true
end
if blocking and Hands.strength(Controller.alpha())<.96 then
navMode='AXE: WAIT FULL CHARGE'
return true
end
local eye=Controller.eye()
local dir=realLook()
local tr=extra.practice
local reach=(options.practice and player:GetAttribute('Mode')=='practice') and tr.reach or 3.16
local hit,hitDist=World.pick(eye,dir,reach+.02)
if not hit or hit.id~=t.id or (hitDist and hitDist>reach) then return true end
if not los(t,eye,at(t),true) then return true end
if angle(dir,aim)>math.rad(blocking and 8 or 10) then return true end
if cycle and cycle.id==t.id and not critical then return true end
local pressed=pcall(function() Input.setVirtual('attack',true) end)
if pressed then
extra.diagStats.swings+=1
if options.learn then Brain.recordAttack(t,charge,critical) end
lastAttack=tick
lastMeleePulse=tick
if cycle and cycle.id==t.id then
extra.diagStats.crits=(extra.diagStats.crits or 0)+1
extra.critStats.confirmedCrits+=1 -- legacy metric: critical swings, NOT server-confirmed critical hits
diag('critStrike',string.format('Critical swing: fall %.2f, HUD charge %.0f%%',s.fallDistance,charge*100),.35)
extra.critCycle=nil
end
if blocking then
extra.diagStats.axeSwings+=1
extra.recentShieldAttempt={id=t.id,time=os.clock(),using=t.model:GetAttribute('Using')}
diag('axeBreak','Fully charged axe strike at blocking '..t.model.Name,1.2)
end
if options.practice and player:GetAttribute('Mode')=='practice' and t.id<0 then
tr.attempts+=1
tr.pending[#tr.pending+1]={id=t.id,model=t.model,health=tonumber(t.model:GetAttribute('Health')) or 20,t=os.clock(),strength=Hands.strength(0),crit=critical}
if #tr.pending>10 then table.remove(tr.pending,1) end
end
task.delay(.085,function() pcall(function() Input.setVirtual('attack',false) end) end)
end
return true
end


do
local MaceAI=extra.maceAI
local function maceSave(force)
if not options.learn or type(writefile)~='function' then return false end
if not force and (not MaceAI.dirty or os.clock()-MaceAI.savedAt<14) then return false end
MaceAI.savedAt=os.clock()
local payload={version=4,arms=MaceAI.arms,smashes=MaceAI.smashes,
confirmedSmashes=MaceAI.confirmedSmashes,misses=MaceAI.misses,damage=MaceAI.damage,
windLaunches=MaceAI.windLaunches,rocketLaunches=MaceAI.rocketLaunches,
variants=MaceAI.variants,pearlTests=MaceAI.pearlTests or 0,
pearlSuccess=MaceAI.pearlSuccess or 0,pearlFailures=MaceAI.pearlFailures or 0}
local ok=pcall(function()writefile(MaceAI.file,Http:JSONEncode(payload))end)
if ok then MaceAI.dirty=false end
return ok
end
if type(readfile)=='function' then
local ok,raw=pcall(readfile,MaceAI.file)
if ok and type(raw)=='string' and #raw<70000 then
local parsed,data=pcall(Http.JSONDecode,Http,raw)
if parsed and type(data)=='table' and (data.version==4 or data.version==3) then
if type(data.arms)=='table' then
for key in pairs(MaceAI.arms) do
local old=data.arms[key]
if type(old)=='table' then
for _,field in ipairs({'n','reward','damage','success'}) do
if type(old[field])=='number' then
MaceAI.arms[key][field]=math.clamp(old[field],-100000,100000)
end
end
end
end
end
if type(data.variants)=='table' then
for key,arm in pairs(MaceAI.variants) do
local old=data.variants[key]
if type(old)=='table' then
for _,field in ipairs({'n','reward','success'}) do
if type(old[field])=='number' then arm[field]=math.clamp(old[field],-10000,10000)end
end
end
end
end
for _,field in ipairs({'smashes','confirmedSmashes','misses','damage','windLaunches','rocketLaunches','pearlTests','pearlSuccess','pearlFailures'}) do
if type(data[field])=='number' then MaceAI[field]=math.clamp(data[field],0,10000000) end
end
end
end
end
local function maceReward(key,amount,damage)
local arm=MaceAI.arms[key]
if not arm then return end
arm.n=math.min(100000,arm.n+1)
arm.reward=math.clamp(arm.reward+amount,-20000,20000)
if damage and damage>0 then arm.damage+=damage;arm.success+=1 end
MaceAI.dirty=true
end
local function maceFinish(outcome)
local method=MaceAI.method
if method and outcome=='miss' then
maceReward(method,-.95,0)
MaceAI.misses+=1
if MaceAI.windVariant and not MaceAI.variantHit then
local var=MaceAI.variants[MaceAI.windVariant]
if var then var.reward=math.clamp(var.reward-.85,-5000,5000)end
end
end
MaceAI.windVariant=nil
MaceAI.variantHit=false
MaceAI.pearlOrigin=nil
MaceAI.pearlLastObserved=nil
MaceAI.pearlDirection=nil
MaceAI.pearlStartedTick=nil
MaceAI.chainGlideStart=nil
MaceAI.chainGlideRocketUsed=nil
MaceAI.chainGlidePulse=nil
MaceAI.glideStartedTick=nil
MaceAI.glideExitReadyTick=nil
MaceAI.rocketFlightStart=nil
MaceAI.flightTargetId=nil
MaceAI.flightLook=nil
MaceAI.flightFirstGlide=nil
MaceAI.flightLastScan=nil
MaceAI.flightSafetyCache=nil
MaceAI.method=nil
MaceAI.phase=nil
MaceAI.target=nil
MaceAI.startTick=-1000
MaceAI.stageTick=-1000
end
local function maceSelectVariant()
local total=1
for _,v in pairs(MaceAI.variants) do total+=v.n end
local best,val=nil,-math.huge
for _,kind in ipairs({'vertical','forward','lateral'}) do
local arm=MaceAI.variants[kind]
local score=arm.reward/math.max(1,arm.n)+
math.sqrt(math.log(total+2)/(arm.n+1))*.74+
(kind=='vertical' and .16 or 0)
if score>val then best,val=kind,score end
end
return best or 'vertical'
end
local function macePick(allowWind,allowRocket)
local best,score=nil,-math.huge
local total=1+(MaceAI.arms.wind.n or 0)+(MaceAI.arms.rocket.n or 0)
for _,method in ipairs({'wind','rocket'}) do
if (method=='wind' and allowWind) or (method=='rocket' and allowRocket) then
local arm=MaceAI.arms[method]
local mean=arm.reward/math.max(2,arm.n)
local explore=math.sqrt(math.log(total+3)/(arm.n+1))*.6
local preference=method=='wind' and .38 or .15
local val=math.clamp(mean,-2,2)+explore+preference
if val>score then score,best=val,method end
end
end
return best
end
local function maceBestSlot()
return slotFor(function(it,def)
return def.kind=='mace' and it.ench and (it.ench.wind_burst or 0)>0
end) or slotFor(function(it,def)return def.kind=='mace' end)
end
local function maceAim(target,dt)
local v=(motion[target.id] and motion[target.id].vel) or Vector3.zero
local horizontalMotion=Vector3.new(v.X,0,v.Z)
return target.feet+horizontalMotion*math.clamp(dt or .20,0,.75)
end
local function maceNearest(current,range)
local s=Controller.state
if not s then return current end
local incumbent,incScore,best,bestScore=nil,math.huge,nil,math.huge
local phase=MaceAI.phase
local descending=not s.onGround and (s.vel.Y<-.015 or
phase=='wind_drop' or phase=='chain_dive' or phase=='rocket_dive')
for _,candidate in ipairs(World.targets()) do
if refreshTargetInfo(candidate) then
sampleVelocity(candidate,os.clock())
local vel=motion[candidate.id] and motion[candidate.id].vel or Vector3.zero
local flight=math.clamp((s.pos.Y-candidate.feet.Y)/12,.10,.70)
local p=maceAim(candidate,flight)
local horiz=Vector3.new(p.X-s.pos.X,0,p.Z-s.pos.Z).Magnitude
local vertical=p.Y-s.pos.Y
local enemyGliding=candidate.model:GetAttribute('Gliding')==true
local reachableY=not descending or vertical<.55
if reachableY and horiz<(range or 18) and math.abs(vertical)<27 and
not (descending and enemyGliding and vertical>-.4) then
local selfLead=math.clamp(flight*20,2,11)
local predictedMe=s.pos+Vector3.new(s.vel.X,0,s.vel.Z)*selfLead
local travel=Vector3.new(p.X-predictedMe.X,0,p.Z-predictedMe.Z).Magnitude
local verticalCost=descending and math.max(0,-vertical)*.15 or math.abs(vertical)*.48
local score=travel+verticalCost
if not los(candidate,Controller.eye(),at(candidate),true) then score+=7 end
if descending and vel.Y>2 and vertical>-1.5 then score+=4 end
if candidate.id==MaceAI.target or (not MaceAI.target and current and candidate.id==current.id) then
incumbent,incScore=candidate,score
end
if score<bestScore then best,bestScore=candidate,score end
end
end
end
local gliding=(phase=='chain_glide' or phase=='rocket_fly' or s.gliding)
local nearImpact=descending and current and (s.pos.Y-current.feet.Y)<4.1
local margin=gliding and 5.2 or (nearImpact and .42 or 2.3)
if incumbent and incScore<=bestScore+margin then return incumbent end
local chosen=best or incumbent
if not chosen and current and refreshTargetInfo(current) then
local dy=current.feet.Y-s.pos.Y
if not descending or dy<.55 then chosen=current end
end
if chosen and MaceAI.target~=chosen.id then extra.maceChain.retargets+=1 end
return chosen
end

local function maceFlightTarget(fallback,tick)
local saved=MaceAI.flightTargetId
if saved then
for _,enemy in ipairs(World.targets()) do
if enemy.id==saved and refreshTargetInfo(enemy) then
local d=(enemy.feet-Controller.state.pos).Magnitude
if d<72 then return enemy end
end
end
end
if tick-(MaceAI.flightLastSwitch or -1000)<15 then return fallback end
local chosen=maceNearest(fallback,48)
if chosen and chosen.id~=saved then
extra.mobility.flightSwitches+=1
MaceAI.flightTargetId=chosen.id
MaceAI.flightLastSwitch=tick
diag('flightLock','Flight target locked '..tostring(chosen.id),1.5)
end
return chosen or fallback
end
local function maceFloorAt(point)
local ray=World.blockRay(point+Vector3.new(0,3.5,0),Vector3.new(0,-1,0),160,{'Solid'})
return ray and ray.normal.Y>.50 and ray.pos.Y> -90, ray and ray.pos.Y or -1000
end
local function maceSafeFlightLook(raw,tick)
local old=MaceAI.flightSafetyCache
if old and tick-old.tick<=2 and angle(raw,old.raw)<math.rad(18) then
return old.look,old.avoid
end
local state=Controller.state
if not state then return raw,false end
local vel=state.vel
local velocityH=Vector3.new(vel.X,0,vel.Z)
local heading=Vector3.new(raw.X,0,raw.Z)
if heading.Magnitude<.03 then heading=velocityH end
if heading.Magnitude<.03 then heading=horizontal(realLook()) end
if heading.Magnitude<.03 then heading=Vector3.new(0,0,-1) end
heading=heading.Unit
local speed=velocityH.Magnitude
local lookahead=math.clamp(10+speed*17,12,38)
local roof=World.blockRay(state.pos+Vector3.new(0,1.45,0),Vector3.yAxis,9.5,{'Solid'})
local head=state.pos+Vector3.new(0,1.15,0)
local wall=World.blockRay(head,heading,lookahead,{'Solid'})
local inertia=velocityH.Magnitude>.05 and World.blockRay(head,velocityH.Unit,lookahead,{'Solid'}) or nil
local ahead=state.pos+heading*(math.clamp(5+speed*10,7,17))+
Vector3.new(vel.X,0,vel.Z)*math.min(7,lookahead/3)
local floorOK,floorY=maceFloorAt(ahead)
local roofThreat=roof and roof.dist<math.clamp(3.2+math.max(0,vel.Y)*12,3.2,8.0)
local wallThreat=(wall and wall.dist<math.clamp(3.7+speed*15,4.5,lookahead)) or
(inertia and inertia.dist<math.clamp(3.7+speed*13,4.5,lookahead))
local emptyFloor=not floorOK
local floorNear=floorOK and state.pos.Y-floorY<math.clamp(2.7-math.min(0,vel.Y)*3,2.7,5.5)
local risk=roofThreat or wallThreat or emptyFloor or (floorNear and vel.Y<-.10)
if not risk then
local result=Vector3.new(heading.X,math.clamp(raw.Y,-.15,.48),heading.Z).Unit
MaceAI.flightSafetyCache={tick=tick,raw=raw,look=result,avoid=false}
return result,false
end
local chosen,score=nil,-math.huge
for _,angleDeg in ipairs({0,35,-35,65,-65,95,-95,145,-145}) do
local a=math.rad(angleDeg)
local d=Vector3.new(heading.X*math.cos(a)-heading.Z*math.sin(a),0,
heading.X*math.sin(a)+heading.Z*math.cos(a))
local obstacle=World.blockRay(head,d,lookahead,{'Solid'})
local free=obstacle and obstacle.dist or lookahead
local probe=state.pos+d*math.clamp(6+speed*10,8,16)
local hasFloor,landingY=maceFloorAt(probe)
local scoreNow=free*2.5+(hasFloor and 26 or -45)-math.abs(angleDeg)*.10
if hasFloor and state.pos.Y-landingY<2.5 and vel.Y<-.08 then scoreNow-=7 end
if free<3.5 then scoreNow-=35 end
if scoreNow>score then chosen,score=d,scoreNow end
end
if roofThreat then extra.mobility.flightRoof+=1 end
if wallThreat then extra.mobility.flightWalls+=1 end
if emptyFloor then extra.mobility.flightVoids+=1 end
extra.mobility.flightAvoids+=1
local pitch=roofThreat and -.30 or (floorNear and .65 or (emptyFloor and .38 or .19))
local safer=chosen or -heading
local result=(safer+Vector3.new(0,pitch,0)).Unit
MaceAI.flightSafetyCache={tick=tick,raw=raw,look=result,avoid=true}
return result,true
end
local function maceStableFlightLook(raw,tick)
local safe,avoiding=maceSafeFlightLook(raw,tick)
local prior=MaceAI.flightLook
if prior and prior.Magnitude>.5 then
local dot=math.clamp(prior:Dot(safe),-1,1)
local turn=math.acos(dot)
local alpha=turn>.0001 and math.min(.19,math.rad(11)/turn) or 1
safe=(prior:Lerp(safe,alpha)).Unit
end
MaceAI.flightLook=safe
MaceAI.flightAvoiding=avoiding
return safe,avoiding
end
local function maceSteer(target,eta)
local s=Controller.state
local predicted=maceAim(target,eta)
local extrapolate=math.clamp(eta*20,1,8)*.65
local ahead=s.pos+Vector3.new(s.vel.X,0,s.vel.Z)*extrapolate
local error=Vector3.new(predicted.X-ahead.X,0,predicted.Z-ahead.Z)
if error.Magnitude>.25 and
clearDistance(s.pos+Vector3.new(0,.85,0),error.Unit,2)>1.2 then
steer(error.Unit)
end
desiredLook=aimTo(predicted+Vector3.new(0,1.05,0)) or desiredLook
preciseAim=true
end
local function maceStrike(target,dist,tick)
local s=Controller.state
if not s or s.gliding or s.inWater or s.inWeb or s.onGround or s.vel.Y>=-.018 then return false end
local canSmash=s.fallDistance>Combat.SMASH_MIN_FALL+.015
MaceAI.fallWindows+=1
local aboveEnemy=s.pos.Y-target.feet.Y
if aboveEnemy>2.35 or aboveEnemy<-.55 or dist>3.4 then return false end
if not canSmash then
MaceAI.prematureStrikesPrevented=(MaceAI.prematureStrikesPrevented or 0)+1
return true
end
MaceAI.reachWindows+=1
local slot=maceBestSlot()
if not slot or not equip(slot) then return true end
local aim=aimTo(at(target,1.02))
if not aim then return true end
desiredLook=aim;preciseAim=true
if angle(realLook(),aim)>math.rad(12) or not los(target,Controller.eye(),at(target),true) then return true end
local hit,hd=World.pick(Controller.eye(),realLook(),3.27)
if not hit or hit.id~=target.id or (hd and hd>3.21) then return true end
local charge=Hands.strength(Controller.alpha())
if charge<.25 then MaceAI.lowChargeWindows+=1;return true end
if tick-lastAttack<3 then return true end
if pcall(function()Input.setVirtual('attack',true)end) then
lastAttack=tick
if canSmash then MaceAI.smashes+=1 else extra.maceChain.normalSwings+=1 end
MaceAI.lastDamageTick=tick
MaceAI.lastHitTarget=target.id
MaceAI.lastHitMethod=MaceAI.method or 'chain'
MaceAI.lastHitSmash=canSmash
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
if not s.onGround and not s.gliding and s.vel.Y<-.06 and s.fallDistance>.48 and dist<8.5 then
MaceAI.phase='wind_drop'
MaceAI.method='chain'
MaceAI.target=t.id
MaceAI.startTick=tick
MaceAI.stageTick=tick
state='wind_drop'
else
if hp<12 or blast or (smash and smash.tt<.6) or s.inWeb or mode or tick-MaceAI.lastMethod<20 then return false end
local tVelocity=motion[t.id] and motion[t.id].vel or Vector3.zero
local toward=horizontal(t.feet-s.pos)
local awaySpeed=Vector3.new(tVelocity.X,0,tVelocity.Z):Dot(toward)
local hGap=Vector3.new(t.feet.X-s.pos.X,0,t.feet.Z-s.pos.Z).Magnitude
local enemyAbove=t.feet.Y-s.pos.Y>1.6 or
(t.model:GetAttribute('Gliding')==true and t.feet.Y>=s.pos.Y) or
(tVelocity.Y>2.5 and t.feet.Y>s.pos.Y+.5)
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
if useInstant(pearlStack,dir) then
MaceAI.pearlOrigin=s.pos
MaceAI.pearlLastObserved=s.pos
MaceAI.pearlStartedTick=tick
MaceAI.pearlTests=(MaceAI.pearlTests or 0)+1
extra.mobility.pearlCasts+=1
extra.mobility.farPearls+=1
lastPearl=tick
MaceAI.phase='pearl_wind';MaceAI.stageTick=tick;MaceAI.dirty=true
diag('pearlWindCast','Pearl thrown into open sky; switching to wind charge',1)
end
end
if tick-MaceAI.stageTick>28 then maceFinish('miss') end
navMode='MACE: PEARL UP';return true
elseif state=='pearl_wind' then
local dir=MaceAI.pearlDirection
if not dir or not windSlot or tick-(MaceAI.pearlStartedTick or tick)>23 then
maceFinish('miss');return false
end
desiredLook=dir;preciseAim=true
if tick-MaceAI.pearlStartedTick>=2 and not mode and
equip(windSlot) and angle(realLook(),dir)<math.rad(7) then
if useInstant(windStack,dir) then
extra.mobility.pearlCharges+=1
MaceAI.phase='pearl_wait';MaceAI.stageTick=tick
diag('pearlWindFollow','Wind charge fired along original pearl trajectory',.5)
end
end
navMode='MACE: WIND TOWARD PEARL';return true
elseif state=='pearl_wait' then
local origin=MaceAI.pearlOrigin
local elapsed=tick-(MaceAI.pearlStartedTick or tick)
local altitude=origin and s.pos.Y-origin.Y or 0
local previous=MaceAI.pearlLastObserved or s.pos
local teleportStep=(s.pos-previous).Magnitude
MaceAI.pearlLastObserved=s.pos
if altitude>6 and teleportStep>5.2 and elapsed>2 and elapsed<=64 then
MaceAI.pearlSuccess=(MaceAI.pearlSuccess or 0)+1
extra.mobility.pearlCatch+=1
MaceAI.dirty=true
MaceAI.pearlOrigin=nil
MaceAI.pearlDirection=nil
local gap=t and horizontal(t.feet-s.pos).Magnitude or 999
local altitude=t and s.pos.Y-t.feet.Y or 0
if gap<6.5 and altitude>4.1 then
MaceAI.phase='wind_drop'
else
MaceAI.phase='rocket_equip'
end
MaceAI.stageTick=tick
MaceAI.method='pearlcatch'
diag('pearlWindSuccess','Confirmed upward displacement after pearl+wind',1)
elseif elapsed>64 then
MaceAI.pearlFailures=(MaceAI.pearlFailures or 0)+1
extra.mobility.pearlFailed+=1
MaceAI.dirty=true
maceFinish('miss')
end
if t and not s.onGround then maceSteer(t,.3) end
navMode='MACE: VERIFY PEARL TELEPORT';return true
end
if state=='wind_charge' then
if not s.onGround or not windSlot or not windStack then
MaceAI.phase='wind_drop';MaceAI.stageTick=tick
return true
end
local toward=horizontal(t.feet-s.pos)
local side=Vector3.new(-toward.Z,0,toward.X)
if not MaceAI.windVariant then MaceAI.windVariant=maceSelectVariant()end
local kind=MaceAI.windVariant
local direction=(kind=='forward' and Vector3.new(-toward.X*.22,-.975,-toward.Z*.22)
or kind=='lateral' and Vector3.new(-toward.X*.07+side.X*.20,-.972,-toward.Z*.07+side.Z*.20)
or Vector3.new(0,-1,0)).Unit
desiredLook=direction;preciseAim=true
if not mode and equip(windSlot) and angle(realLook(),direction)<math.rad(9) then
if useInstant(windStack,direction) then
MaceAI.windLaunches+=1
local variant=MaceAI.variants[MaceAI.windVariant]
if variant then variant.n+=1;MaceAI.dirty=true end
MaceAI.variantHit=false
MaceAI.phase='wind_rise';MaceAI.stageTick=tick
MaceAI.wantedWindAt=tick
diag('windLaunch','Wind charge initiated mace ascent',.4)
end
end
navMode='MACE: WIND LAUNCH';return true
elseif state=='wind_rise' or state=='rebound' then
if state=='rebound' and options.elytra and wingSlot and chestSlot==nil and
not hasWings and not s.onGround and s.vel.Y>.17 and not mode and
Vector3.new(t.feet.X-s.pos.X,0,t.feet.Z-s.pos.Z).Magnitude>8.3 and
(t.feet-s.pos).Magnitude<42 and
s.pos.Y>t.feet.Y+4.5 then
MaceAI.phase='chain_elytra_equip';MaceAI.stageTick=tick
MaceAI.chainGlideStart=tick
MaceAI.flightTargetId=t.id
MaceAI.flightLastSwitch=tick
MaceAI.flightLook=nil
MaceAI.glideStartedTick=nil
MaceAI.chainGlideRocketUsed=false
extra.mobility.glideChases+=1
navMode='MACE: WIND BURST -> ELYTRA CHASE'
return true
end
if not mode then local ms=maceBestSlot();if ms then equip(ms)end end
t=maceNearest(t,20)
if t then maceSteer(t,.28) end
if not s.onGround and s.vel.Y<-.018 and s.fallDistance>.02 then
MaceAI.phase='wind_drop';MaceAI.stageTick=tick
elseif s.onGround and tick-MaceAI.stageTick>18 then
maceFinish('miss')
elseif tick-MaceAI.stageTick>55 then
maceFinish('miss')
end
navMode=state=='rebound' and 'MACE: WIND BURST CHAIN / AIRBORNE' or 'MACE: WIND ASCENT'
return true
elseif state=='chain_elytra_equip' then
if s.onGround then extra.mobility.glideFailures+=1;maceFinish('miss');return false end
if not hasWings then
if not wingSlot or tick-MaceAI.stageTick>20 then
extra.mobility.glideFailures+=1
MaceAI.phase='wind_drop';MaceAI.stageTick=tick
return true
end
if not mode and equip(wingSlot) then
if useInstant(Hands.inv.hotbar[wingSlot],realLook()) then
MaceAI.stageTick=tick
end
end
navMode='MACE: SWAP CHEST -> ELYTRA';return true
end
MaceAI.phase='chain_glide';MaceAI.stageTick=tick
MaceAI.chainGlideStart=tick
MaceAI.glideStartedTick=nil
state='chain_glide'
end
if state=='chain_glide' then
if s.onGround then
extra.mobility.glideFailures+=1;maceFinish('miss');return false
end
local p=maceFlightTarget(t,tick)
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
MaceAI.phase='rocket_dive';MaceAI.stageTick=tick;return true
end
if not MaceAI.rocketFlightStart then MaceAI.rocketFlightStart=tick end
local elapsed=tick-MaceAI.rocketFlightStart
local hGap=Vector3.new(t.feet.X-s.pos.X,0,t.feet.Z-s.pos.Z).Magnitude
local hSpeed=Vector3.new(s.vel.X,0,s.vel.Z).Magnitude
local lead=math.clamp(hGap/math.max(.1,hSpeed*20),.15,.72)
local future=maceAim(t,lead)
local v=Vector3.new(future.X-s.pos.X,0,future.Z-s.pos.Z)
local gap=v.Magnitude
local alt=s.pos.Y-t.feet.Y
local tilt=alt<5 and .52 or (alt>13 and -.08 or .15)
if gap<9 and alt>7 then tilt=-.12 end
local raw=gap>.2 and (v.Unit+Vector3.new(0,tilt,0)).Unit or realLook()
local look=maceStableFlightLook(raw,tick)
desiredLook=look;preciseAim=true
if MaceAI.rocketsThisAttempt<1 and s.rocketTicks<2 and
rocketSlot and rocketStack and rocketStack.count>0 and elapsed<32 and not mode then
if equip(rocketSlot) and angle(realLook(),look)<math.rad(14) then
if useInstant(rocketStack,look) then
MaceAI.rocketLaunches+=1;MaceAI.rocketsThisAttempt+=1
MaceAI.glideRocketAt=tick
end
end
navMode='MACE: ROCKET ACCELERATION TOWARD TARGET';return true
end
if not mode and tick-(MaceAI.glideRocketAt or -1000)>=4 then
local ms=maceBestSlot()
if ms then equip(ms) end
end
local exitLead=math.clamp(hSpeed*15+3,6.2,19)
local intercept=elapsed>=12 and gap<exitLead and alt>4.2
local landingOK=maceFloorAt(s.pos+Vector3.new(s.vel.X,0,s.vel.Z)*8)
local emergency=alt<1.8 and s.vel.Y<-.16 and landingOK
if intercept or emergency or elapsed>(options.rage and 118 or 93) then
MaceAI.phase='rocket_dive';MaceAI.stageTick=tick
navMode='MACE: ROCKET INTERCEPT / PREPARE DIVE';return true
end
navMode='MACE: FLY TOWARD ENEMY / PRESERVE ALTITUDE';return true
elseif state=='rocket_dive' then
if not hasWings and s.gliding then
navMode='MACE: WAIT FOR NATIVE GLIDE EXIT'
return true
end
if hasWings then
if not chestSlot then maceFinish('miss');return false end
if not mode and equip(chestSlot) then
if useInstant(Hands.inv.hotbar[chestSlot],realLook()) then
navMode='MACE: ROCKET GLIDE EXIT / RESTORE ARMOR';return true
end
end
navMode='MACE: ROCKET WAIT ARMOR SWAP';return true
end
local ms=maceBestSlot()
if ms and not mode and not equip(ms) then
navMode='MACE: ROCKET DIVE / TAKE MACE';return true
end
MaceAI.phase='wind_drop';MaceAI.stageTick=tick;state='wind_drop'
end
if state=='afterstrike' then
local confirmed=Controller.tickCount-(extra.maceChain.lastConfirmedTick or -1000)<12
if not s.onGround and s.vel.Y>.045 and confirmed then
MaceAI.phase='rebound';MaceAI.stageTick=tick
extra.maceChain.launches+=1
MaceAI.method='chain'
navMode='MACE: WIND BURST / NEXT VICTIM'
return true
end
if tick-MaceAI.stageTick>7 or s.onGround then
MaceAI.phase='wind_drop';state='wind_drop'
else
navMode='MACE: WAIT SERVER HIT';return true
end
end
if state=='wind_drop' then
t=maceNearest(t,21)
if not t then
if s.onGround then maceFinish('miss') end
return true
end
if t.feet.Y>s.pos.Y+.5 then
if s.onGround then maceFinish('miss') end
navMode='MACE: HIGH ENEMY / SKIP OVERHEAD TARGET'
return true
end
local delta=s.pos.Y-t.feet.Y
local vy=math.max(.11,-s.vel.Y)
local eta=math.clamp((delta-1.10)/vy/20,.10,.70)
maceSteer(t,eta)
local distance=(maceAim(t,.07)-s.pos).Magnitude
if not mode then
local ms=maceBestSlot()
if ms then equip(ms) end
end
if not s.onGround and s.vel.Y<-.018 then
local old=MaceAI.phase
maceStrike(t,distance,tick)
if MaceAI.phase=='afterstrike' and old~='afterstrike' then
navMode='MACE: FALLING SMASH / WIND BURST';return true
end
end
if s.onGround and tick-MaceAI.stageTick>3 then
maceFinish('miss');return false
end
if tick-MaceAI.startTick>148 then maceFinish('miss');return false end
navMode='MACE: PREDICTED FALL / NEAREST TARGET';return true
end
return false
end


MaceAI.save=maceSave
MaceAI.reward=maceReward
MaceAI.combat=maceCombat
MaceAI.bestSlot=maceBestSlot
end

local function tryBuffs(tick)
if not options.buffs or not alive() then return false end
local plan=extra.buffPlan
if plan and plan.phase=='consuming' then
local since=tick-(plan.usedTick or tick)
local effect=activeEffects()[plan.effect]
local applied=effect and (tonumber(effect.ticks) or 0)>0
if since>=6 and (applied or since>32 or not (Hands.inv.hotbar[9] and
Hands.inv.hotbar[9].id=='splash_potion' and Hands.inv.hotbar[9].potion==plan.potion)) then
if applied then
diag('buffConfirmed',plan.potion..' applied, ticks '..tostring(effect.ticks),0)
extra.buffConfirm[plan.effect]=effect.ticks
end
plan.phase='restore'
end
return false
end
if not clearToBuff() then return false end
if os.clock()-extra.lastBuffAt<3.5 then return false end
local potion,effect,slot=missingBuff()
if not potion then return false end
if plan and plan.phase=='ready' then
if plan.potion~=potion then
plan.phase='restore'
return false
end
slot=9
end
if not slot then return false end
local stack=Hands.inv.hotbar[slot]
if not stack or stack.id~='splash_potion' or stack.potion~=potion then return false end
desiredLook=Vector3.new(0,-1,0)
preciseAim=true
navMode='BUFF: '..potion..' (safe area)'
if equip(slot) and angle(realLook(),desiredLook)<math.rad(14) then
if useInstant(stack,desiredLook) then
extra.lastBuffAt=os.clock()
extra.potionStats.used+=1
diag('buffUse','Using '..potion..' only after effect expired, no enemies nearby',0)
if plan and plan.phase=='ready' then
plan.phase='consuming'
plan.usedTick=tick
end
end
end
return true
end
local function tryFood(t,tick,food,hp)
if not options.food or mode or food>16 or tick-extra.lastFoodAt<18 then return false end
local idx,stack=slotFor(function(it) return it.id=='cooked_beef' end)
if not idx and food<=11 then
idx,stack=slotFor(function(it) return it.id=='golden_apple' end)
end
if not idx then
if food<=16 then diag('foodNeeded','Low hunger '..tostring(food)..': steak must be restocked',8) end
return false
end
if t then
fleeFrom(t,true)
navMode='HUNGER: EAT / RETREAT'
else
navMode='HUNGER: EAT'
end
if equip(idx) then
local dir=realLook()
if beginUse('food','main',stack.id,dir) then
extra.lastFoodAt=tick
diag('eat','Start eating '..stack.id..' at food '..food,1)
end
end
return true
end
local function stepFoodMode(t,tick)
if mode~='food' then return false end
if t then fleeFrom(t,true) end
local food=tonumber(player:GetAttribute('Food')) or 20
if tick-modeStart>=37 or food>=19 or (Hands.using==nil and tick-modeStart>8) then
stopUse()
diag('foodDone','Food now '..food,2)
end
return true
end

local function trapFinisher(t,dist,tick,now)
if extra.trapMining and tick-extra.trapMineStart>18 then
pcall(function()Input.setVirtual('attack',false)end)
extra.trapMining=false
end
if not t or dist>6.5 or Controller.state.inWeb then return false end
local ownTrap=options.smashguard and extra.recentTrapPos and now-extra.lastTrapLife<=7 and
(t.feet-extra.recentTrapPos).Magnitude<=3.5 and
(not extra.trapVictimId or t.id==extra.trapVictimId)
local inWeb=extra.Physics.webAt(t.feet+Vector3.new(0,.45,0)) or
extra.Physics.webAt(t.feet+Vector3.new(0,1.0,0)) or
extra.Physics.webAt(t.feet+Vector3.new(0,1.55,0))
if not inWeb or (not ownTrap and dist>5) then return false end
local eye=Controller.eye()
if not eye then return false end
local head=at(t,math.min(1.95,t.height*.97))
local headDir=aimTo(head)
if headDir and los(t,eye,head,true) then
if extra.trapMining then
pcall(function()Input.setVirtual('attack',false)end)
extra.trapMining=false
end
desiredLook=headDir
preciseAim=true
if dist>2.65 then
local approach=horizontal(t.feet-Controller.state.pos)
if approach.Magnitude>.01 then
steer(approach)
wants.sprint=dist>4
end
else
for k in pairs(wants) do wants[k]=false end
end
navMode='WEB FINISHER: SWORD TO HEAD'
if dist<3.7 and angle(realLook(),headDir)<math.rad(11) then
local beforeSwings=extra.diagStats.swings
melee(t,dist,headDir,tick)
if extra.diagStats.swings>beforeSwings then
extra.diagStats.trapFinish+=1
diag('trapHit','Sword click sent toward exposed web victim',2)
end
end
return true
end
local delta=horizontal(t.feet-Controller.state.pos)
local cross=delta.Magnitude>.05 and Vector3.new(-delta.Z,0,delta.X) or Vector3.new(1,0,0)
if (ownTrap and now-extra.lastTrapLife<1.0) or dist>3.1 then
local sidestep=horizontal(cross*sideSign*(dist>3.3 and .25 or 1)+
delta*(dist>3.3 and 1.4 or -.1))
if sidestep.Magnitude>.05 then steer(sidestep) end
wants.sprint=dist>4
desiredLook=headDir or aimTo(t.feet+Vector3.new(0,1.3,0))
navMode='WEB FINISHER: CIRCLING / OPEN ANGLE'
diag('trapFlank','Circling trapped target instead of retreating',2)
return true
end
local dir=headDir or aimTo(t.feet+Vector3.new(0,1.15,0))
if not dir then return true end
local web=World.blockRay(eye,dir,4.5,{'Webs'})
if not web or (web.pos-t.feet).Magnitude>2.1 then
local sidestep=horizontal(cross*sideSign+delta*.22)
if sidestep.Magnitude>.05 then steer(sidestep) end
navMode='WEB FINISHER: SEEK BLOCKING WEB'
return true
end
if extra.trapMining then
desiredLook=dir
navMode='WEB FINISHER: BREAK ENCLOSING WEB'
return true
end
if now-extra.lastTrapBreak<.55 then return true end
local sword=slotFor(function(it,def)return def.kind=='sword' end)
if not sword then return true end
desiredLook=dir
preciseAim=true
navMode='WEB FINISHER: OPEN WEB HITBOX'
if equip(sword) and angle(realLook(),dir)<math.rad(9) then
pcall(function() Input.setVirtual('attack',true) end)
extra.trapMining=true
extra.trapMineStart=tick
extra.lastTrapBreak=now
diag('trapOpen','Breaking only web covering trapped target',2)
end
return true
end


extra.rageMelee=function(t,dist,tick,hp,smash)
local r=extra.rage
local s=Controller.state
if not s or not options.rage or mode or s.gliding or s.inWeb or s.inWater or
extra.maceAI.phase or hp<7.6 or (smash and smash.tt<1.6) then
if not options.rage or s.gliding or s.inWeb or s.inWater or hp<7.6 then
r.lockId=nil;r.pressureSince=-1000;r.meleeUntil=-1000
end
return false
end
local gap=horizontal(t.feet-s.pos).Magnitude
if r.lockId~=t.id then
r.lockId=t.id;r.pressureSince=tick;r.meleeUntil=-1000
end
if gap>3.45 or math.abs(t.feet.Y-s.pos.Y)>2.5 then
r.pressureSince=tick;r.meleeUntil=-1000
return false
end
local slow=t.model:GetAttribute('Sneaking')==true
local moving=motion[t.id] and horizontal(motion[t.id].vel).Magnitude or 0
local stalled=tick-r.pressureSince>30
if slow or (moving<2.5 and stalled) or (tick<r.meleeUntil) then
r.meleeUntil=math.max(r.meleeUntil,tick+5)
if not s.onGround and s.fallDistance>Combat.SMASH_MIN_FALL then return false end
local blade=slotFor(function(it,def)return def.kind=='sword' and it.id=='netherite_sword' end) or
slotFor(function(it,def)return def.kind=='sword' end)
if not blade then return false end
local future=t.feet+(motion[t.id] and horizontal(motion[t.id].vel)*.075 or Vector3.zero)
local aim=aimTo(future+Vector3.new(0,1.05,0))
if aim then desiredLook=aim;preciseAim=true end
if not equip(blade) then
navMode='RAGE: READY GROUND FINISHER';return true
end
local charge=Hands.strength(Controller.alpha())
if gap<3.02 and charge>.88 and tick-lastAttack>=10 and aim and
angle(realLook(),aim)<math.rad(5.3) then
local hit=World.pick(Controller.eye(),realLook(),3.25)
if (hit and hit.id==t.id) or
(gap<2.65 and los(t,Controller.eye(),at(t),true)) then
local ok=pcall(function()Input.setVirtual('attack',true)end)
if ok then
lastAttack=tick;r.closePunches+=1;r.lastHit=tick
r.meleeUntil=tick+18
if options.learn then Brain.recordAttack(t,charge,false) end
diag('rageGroundHit','Fallback sword against unreachable/stalled target',.30)
task.delay(.07,function()pcall(function()Input.setVirtual('attack',false)end)end)
end
else
if tick%6==0 then r.blockedMelee+=1 end
local toward=horizontal(t.feet-s.pos)
if toward.Magnitude>.01 then
local side=Vector3.new(-toward.Z,0,toward.X)
if (tick//18)%2==0 then side=-side end
if clearDistance(s.pos+Vector3.new(0,.9,0),side,2.1)>1.75 then
local floor=World.blockRay(s.pos+side*1.6+Vector3.new(0,1.2,0),-Vector3.yAxis,5.5,{'Solid'})
if floor and floor.normal.Y>.65 and math.abs(floor.pos.Y-s.pos.Y)<2 then
steer(side);wants.sprint=true
end
end
end
end
end
local d=horizontal(t.feet-s.pos)
if gap>2.0 and d.Magnitude>.01 and
clearDistance(s.pos+Vector3.new(0,.8,0),d,2.2)>1.35 then
steer(d);wants.sprint=true
end
navMode='RAGE: CLOSE-RANGE PRESSURE / PUNISH'
if tick-r.pressureSince>120 and r.closePunches>0 then
r.pressureSince=tick;r.meleeUntil=-1000
end
return true
end
if gap>2.5 and gap<3.45 and moving<2.7 then
local ahead=t.feet+(motion[t.id] and horizontal(motion[t.id].vel)*.17 or Vector3.zero)
local direction=horizontal(ahead-s.pos)
if direction.Magnitude>.01 then steer(direction);wants.sprint=true end
navMode='RAGE: CLOSE DISTANCE / NO PASSIVE FOLLOW'
end
return false
end

local function combatTick()
if not running then return end
local tick=Controller.tickCount
for k in pairs(wants) do wants[k]=false end
desiredLook=nil
if extra.restockBusy then
navMode='RESTOCKING INVENTORY'
return
end
if not options.hunt or not alive() then
if extra.trapMining then pcall(function()Input.setVirtual('attack',false)end);extra.trapMining=false end
target=nil
if mode then stopUse() end
if webAttack then Input.setVirtual('attack',false);webAttack=false end
return
end
local now=os.clock()
if tick-lastScan>=3 or not refreshTargetInfo(target) or now-lastHurtAt<.3 then
target=chooseTarget(now)
lastScan=tick
end
if not target or not refreshTargetInfo(target) then
if extra.trapMining then pcall(function()Input.setVirtual('attack',false)end);extra.trapMining=false end
local food=tonumber(player:GetAttribute('Food')) or 20
if stepFoodMode(nil,tick) then return end
if mode then stopUse() end
if food<=16 and tryFood(nil,tick,food,tonumber(player:GetAttribute('Health')) or 20) then return end
if tryBuffs(tick) then return end
navMode='NO TARGET / RESUPPLY'
return
end
local s=Controller.state
local dist=(target.feet-s.pos).Magnitude
local aim=aimTo(at(target))
if not aim then return end
if tryBuffs(tick) then return end
sampleVelocity(target,now)
desiredLook=aim
preciseAim=false
local hp=tonumber(player:GetAttribute('Health')) or 20
local hunger=tonumber(player:GetAttribute('Food')) or 20
local smash=smashDanger(now)
local seenMace=false
for _,enemy in ipairs(World.targets()) do
local d=(enemy.feet-s.pos).Magnitude
if d<50 then
local held=enemyHeldId(enemy)
if held=='mace' or (options.elytra and enemy.model:GetAttribute('HasElytra')==true and enemy.model:GetAttribute('Gliding')==true and (held=='mace' or held=='wind_charge')) or (held=='wind_charge' and enemy.feet.Y-s.pos.Y>2.2) or
(now-(extra.maceLastSeen[enemy.id] or -1000)<3 and enemy.feet.Y-s.pos.Y>1.2) then
seenMace=true
break
end
end
end
if seenMace then extra.lastMaceSeenAt=now end
local macePrecaution=now-extra.lastMaceSeenAt<7
local threat,threatOrigin,threatActor=dangerNear(target,dist,now)
local exposed,exposureWhy=extra.exposure(target,now)
local blast,blastPos,blastDist=explosionThreat(now)
local learnedPlan=Brain.policy(target,dist,hp)
if options.learn then
local observed=Brain.entry(target)
local remembered=observed and (observed.hits or 0)+(observed.misses or 0) or 0
if learnedPlan=='pressure' and hp>14 and (not smash or smash.tt>1.2) and
not blast and not s.inWeb and (exposed or remembered>3) then
shieldRestUntil=math.max(shieldRestUntil,tick+8)
end
end
local currentThreat=threatActor or target
if blast and blastDist<7 and blastPos then currentThreat={feet=blastPos} end
local nearestEnemyDist=math.huge
local multiThreats=0
for _,person in ipairs(World.targets()) do
local d=(person.feet-s.pos).Magnitude
if d<nearestEnemyDist then nearestEnemyDist=d end
if d<5.5 then multiThreats=multiThreats+1 end
end
local emergency=(options.panicpearl and options.pearl and
((hp<8.2 and nearestEnemyDist<13) or (hp<12 and multiThreats>=2) or
(blast and blastDist<6.2 and hp<12.5) or
(s.inWeb and hp<11 and nearestEnemyDist<6)))

if emergency and (mode=='heal' or mode=='bow' or mode=='shield' or mode=='food') then stopUse(mode=='bow') end
local smashUrgent=smash and smash.separation<(options.rage and 9.0 or 8.0) and smash.tt<(options.rage and 1.38 or 1.10)
if smashUrgent then
diag('maceIncoming',string.format('Predicted mace/spear ETA %.2fs, miss distance %.1f, altitude %.1f',
smash.tt,smash.separation,smash.elevation),.8)
if mode and mode~='instant' then stopUse(mode=='bow') end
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
if options.rage and not extra.maceAI.phase and
extra.rageMelee(target,dist,tick,hp,smash) then return end
if extra.maceAI.combat(target,dist,tick,hp,now,smash,blast) then return end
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
if not mode and not s.inWeb and not emergency and not (smash and smash.tt<.52) then
if manageOffhand(hp,threat,blast,false) then
navMode=hp<14.7 and 'EQUIP TOTEM FOR HEAL' or 'RESTORE DEFAULT SHIELD'
return
end
end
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
if hp<11.5 or (threatActor and (threatActor.feet-s.pos).Magnitude<6.1) or
(smash and smash.tt<1.45 and smash.separation<9) then
stopUse(true)
if smash then extra.smashEvade(smash) end
retreatUntil=tick+13
navMode='BOW: CANCEL / SURVIVE'
return
end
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
extra.smashEvade(smash)
desiredLook=aimTo(at(smash.enemy)) or desiredLook
preciseAim=true
navMode='ELYTRA SPEAR: SIDE DODGE / SHIELD'
diag('glideSpear',string.format('Spear glide %.1f blocks, hit ETA %.2fs',smash.closest or smash.separation,smash.tt),1.2)
if options.shield and hp>10.5 and Hands.inv.offhand and Hands.inv.offhand.id=='shield' then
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
if smash.tt>1.10 and smash.separation<8 and not smash.spear and
Vector3.new(s.pos.X-smash.point.X,0,s.pos.Z-smash.point.Z).Magnitude>4.8 then
local tried=trySmashTrap(smash,tick)
if tried then return end
end
if smash.separation<3.7 or smash.tt<.4 then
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
if hunger<=16 and hp>10 and not s.inWeb and (not threat or hunger<=8) then
if tryFood(currentThreat,tick,hunger,hp) then return end
end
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
if imminentMace then
extra.offhandTotemUntil=math.max(extra.offhandTotemUntil,tick+200)
end
if manageOffhand(hp,threat or blast,blast,imminentMace) then
navMode='equipping offhand'
return
end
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
local e=Brain.entry(target)
local sign=e and e.strafeR>e.strafeL and -1 or 1
local preferred=horizontal(to*(dist>2.5 and .65 or 0)+right*sign)
if preferred.Magnitude>.1 and not extra.webLineBlocked(s.pos,s.pos+preferred*2.1,2.1) then
steer(preferred);navMode='LEARNED: FLANK '..tostring(Brain.planStyle)
end
elseif learnedPlan=='space' and dist<2.6 then
local away=horizontal(s.pos-target.feet)
if away.Magnitude>.1 and not extra.webLineBlocked(s.pos,s.pos+away*1.8,1.8) then
steer(away);navMode='LEARNED: SPACE '..tostring(Brain.planStyle)
end
end
end
if dist<3.6 then
if melee(target,dist,aim,tick) then return end
end
local clear=los(target,Controller.eye(),at(target),true)
local teleported=options.intercept and now-lastTeleportChase<3.6 and lockedTargetId==target.id
if options.pearl and dist>12 and dist<56 and tick-lastPearl>=46 and not s.inWeb
and (teleported or dist>32 or target.feet.Y-s.pos.Y>4) then
local slot,stack=slotFor(function(it) return it.id=='ender_pearl' end)
local dir,n=chasePearl(target,now)
if slot and dir then
desiredLook=dir
preciseAim=true
if equip(slot) and angle(realLook(),dir)<math.rad(5.5) then
if useInstant(stack,dir) then
extra.diagStats.pearls+=1
diag('chasePearl','Chasing teleported/remote target',1)
lastPearl=tick
navMode=teleported and 'PEARL INTERCEPT' or 'SAFE PEARL CHASE'
end
end
return
end
navMode='BLOCKED PEARL: PATHFINDING'
end
local canLungePath=true
if options.lunge and dist>7 and dist<45 and clear and not s.inWeb then
local proposed=horizontal(target.feet-s.pos)
if proposed.Magnitude>.1 then
local travel=math.min(17,dist+1.7)
local origin=s.pos
for q=0,math.ceil(travel/.65) do
local pnt=origin+proposed*(q*.65)
if extra.Physics.webAt(pnt+Vector3.new(0,.35,0)) or
extra.Physics.webAt(pnt+Vector3.new(0,1.03,0)) then
canLungePath=false
break
end
end
local current=os.clock()
for k=#extra.ownWebs,1,-1 do
local item=extra.ownWebs[k]
if current-item.at>8 then table.remove(extra.ownWebs,k)
else
local offset=horizontal(item.pos-origin)
local projection=math.clamp(offset:Dot(proposed),0,travel)
if (Vector3.new(item.pos.X-(origin.X+proposed.X*projection),0,item.pos.Z-(origin.Z+proposed.Z*projection))).Magnitude<1.8 then
canLungePath=false
end
end
end
if canLungePath and extra.Physics.webBetween(origin+Vector3.new(0,.65,0),
origin+proposed*travel+Vector3.new(0,.65,0)) then canLungePath=false end
end
if not canLungePath then
extra.noLungeIntoWeb+=1
diag('lungeAvoidWeb','Spear dash blocked: web intersects future landing path',2)
end
end
if options.lunge and canLungePath and dist>7 and dist<45 and tick-lastLunge>=32 and clear and not s.inWeb then
local slot,stack=slotFor(function(it,def) return def.kind=='spear' and it.ench and (it.ench.lunge or 0)>0 end)
if slot then
if equip(slot) then
local dash=horizontal(target.feet-s.pos)
if dash.Magnitude>.01 then
if s.onGround then
wants.jump=true
wants.forward=true
wants.sprint=true
extra.lungePrepAt=tick
extra.lungePrepId=target.id
navMode='LUNGE III: JUMP WINDUP'
diag('lungeWindup','Jumping before spear dash',4)
return
end
local ascending=s.vel.Y>.07
if ascending and angle(horizontal(realLook()),dash)<math.rad(26) then
if send({a='jab',st=snapshot(realLook())}) then
Controller.applyLocalPush(dash*Combat.lungeImpulse(stack.ench.lunge))
Controller.lungedAt=tick
lastLunge=tick
extra.lungePrepId=nil
navMode='LUNGE III: AIR DASH'
diag('lunge','Jab during upward motion '..string.format('vy %.2f',s.vel.Y),2)
end
elseif tick-extra.lungePrepAt>12 and s.vel.Y<-.05 then
extra.lungePrepId=nil
end
end
end
return
end
end
if options.disc and clear and dist>=4 and dist<25 and tick-lastDisc>=14 then
local slot,stack=slotFor(function(it,def) return def.kind=='disc' end)
if slot then
local d=discAim(target)
if d then desiredLook=d;preciseAim=true end
if equip(slot) and d and angle(realLook(),d)<math.rad(5) then
if useInstant(stack,d) then lastDisc=tick end
end
return
end
end
if options.bow and clear and dist>13 and dist<82 and not s.inWeb and
(not threatActor or (threatActor.feet-s.pos).Magnitude>10) and not smash then
local slot=slotFor(function(it) return it.id=='bow' end)
if slot then
local d,n,arcClear=bowAim(target)
if d and arcClear then
desiredLook=d
preciseAim=true
if equip(slot) and angle(realLook(),d)<math.rad(5) and not Hands.using then
if beginUse('bow','main','bow',d) then
extra.bowState.draws+=1
diag('bowDraw','Bow draw requested; verifying native draw state',1.5)
end
end
navMode='BOW: ALIGN / START'
return
end
end
end
if s.onGround and target.feet.Y-s.pos.Y>2.5 and dist<8 then wants.jump=true end
end

Input.isDown = function(key)
if running and extra.freecam.active then
if key=='use' and mode then return originalIsDown(key) end
if wants[key]~=nil then return wants[key] end
return false
end
if running and options.hunt and key=='use' and mode then return originalIsDown(key) end
if running and options.hunt and wants[key]~=nil then return wants[key] end
return originalIsDown(key)
end

connect(MC.Remotes.Event.OnClientEvent,function(kind,data)
if not running or type(data)~='table' then return end
if (kind=='fuse' or kind=='orbital') and typeof(data.pos)=='Vector3' then
lastExplosivePos=data.pos
lastExplosiveAt=os.clock()
return
end
if kind~='hurt' then return end
if options.learn and extra.telemetryEvent then
extra.telemetryEvent('hurt_packet',{victim=tostring(data.id or ''),
attacker=tostring(data.attacker or ''),damage=tonumber(data.damage or data.dmg or data.amount) or 0})
end
local id=player:GetAttribute('EntityId')
if options.learn and data.attacker==id and data.id~=id then
if extra.maceAI.lastHitTarget==data.id and Controller.tickCount-extra.maceAI.lastDamageTick<40 then
local amount=tonumber(data.damage or data.dmg or data.amount) or 0
if amount>0 then
if extra.maceAI.lastHitSmash then
extra.maceAI.confirmedSmashes+=1
extra.maceChain.hits+=1
end
extra.maceAI.damage+=amount
extra.maceAI.reward(extra.maceAI.lastHitMethod or extra.maceAI.method or 'chain',math.min(10,amount)*.65+1,amount)
local variant=extra.maceAI.windVariant and extra.maceAI.variants[extra.maceAI.windVariant]
if variant and not extra.maceAI.variantHit then
variant.reward+=math.min(12,amount)*.6+1
variant.success+=1
extra.maceAI.variantHit=true
extra.maceAI.dirty=true
end
extra.maceChain.lastConfirmedTick=Controller.tickCount
extra.maceAI.lastHitTarget=nil
if extra.maceAI.phase=='afterstrike' and Controller.state and Controller.state.vel.Y>.05 and extra.maceAI.lastHitSmash then
extra.maceAI.phase='rebound';extra.maceAI.stageTick=Controller.tickCount
extra.maceAI.method='chain'
extra.maceChain.launches+=1
end
end
end
local ok,err=pcall(Brain.confirmServerHit,data.id,data.damage or data.dmg or data.amount)
if not ok then diag('brainHitError','Server hit accounting: '..tostring(err),3) end
end
if data.id==id and data.attacker and data.attacker~=id then
recentAttackerId=data.attacker
lastHurtAt=os.clock()
extra.diagStats.injuries+=1
diag('hurt','Hit by entity '..tostring(data.attacker)..'; HP='..tostring(player:GetAttribute('Health')),1)
retreatUntil=Controller.tickCount+math.floor((tonumber(player:GetAttribute('Health')) or 20)<16 and 30 or 10)
end
end)

local function protectedCombatTick(...)
if not running then return end
local ok,err=pcall(combatTick,...)
if not ok then
for k in pairs(wants) do wants[k]=false end
pcall(function() Input.setVirtual('attack',false) end)
if mode then pcall(stopUse,true) end
diag('combatRecover','Combat tick recovered: '..tostring(err),3)
end
end
table.insert(Controller.beforeTick, protectedCombatTick)
local previousHp=tonumber(player:GetAttribute('Health')) or 20
local function observeLife(source)
if not running then return end
local aliveAttr=player:GetAttribute('Alive')
local currentHp=tonumber(player:GetAttribute('Health'))
local isAlive=aliveAttr==true and currentHp and currentHp>.05
local isDead=aliveAttr==false or (currentHp and currentHp<=.01)
local life=Brain.life
if isAlive then
if not life.armed then
life.armed=true
life.recorded=false
life.spawnCount+=1
life.lastSource='respawn:'..tostring(source)
recentAttackerId=nil
lastHurtAt=-1000
Brain.frames={}
Brain.pending={}
previousHp=currentHp
diag('brainRespawn','Rearmed death detector for life #'..tostring(life.spawnCount),0)
end
Brain.lastAlive=true
return
end
if not isDead or not life.armed or life.recorded then return end
life.armed=false
life.recorded=true
life.detected+=1
life.lastSource=tostring(source)
life.lastDeathAt=os.clock()
Brain.lastAlive=false
if options.learn then
local finalHp=currentHp or 0
local lost=math.max(0,previousHp-finalHp)
if lost>.025 then
local attacker=os.clock()-lastHurtAt<4 and recentAttackerId or nil
Brain.hurt(attacker,lost)
end
previousHp=finalHp
local ok,err=pcall(function()
Brain.death('confirmed death: '..tostring(source)..' / Alive='..tostring(aliveAttr)..
' / Health='..tostring(finalHp))
end)
if not ok then
life.saveError='death handler failed: '..tostring(err)
diag('brainDeathError',life.saveError,0)
end
end
end
connect(player:GetAttributeChangedSignal('Alive'),function()observeLife('AliveChanged')end)
connect(player:GetAttributeChangedSignal('Health'),function()observeLife('HealthChanged')end)
connect(player.CharacterRemoving,function()observeLife('CharacterRemoving')end)
connect(player.CharacterAdded,function()observeLife('CharacterAdded')end)
local function autoRespawnTick()
if not running then return end
local r=extra.autoRespawn
local living=player:GetAttribute('Alive')==true and
(tonumber(player:GetAttribute('Health')) or 0)>.05 and Controller.state~=nil
if living then
if r.wasDead then
r.successes+=1
diag('autoRespawnOk','Respawn acknowledged by game, life # '..tostring(r.successes),0)
end
r.startedDead=nil
r.wasDead=false
return
end
if not options.respawn or player:GetAttribute('Alive')~=false then
r.startedDead=nil
return
end
local gameMode=player:GetAttribute('Mode')
if Config.JUG or (gameMode~='arena' and gameMode~='practice') then return end
r.wasDead=true
local now=os.clock()
if not r.startedDead then r.startedDead=now end
if now-r.startedDead<1.3 or now-r.lastRequest<2.8 then return end
local menus=extra.Menus
if not menus then
local ok,v=pcall(require,mcScripts.Menus)
if ok then extra.Menus=v;menus=v end
end
r.lastRequest=now
if menus and type(menus.onRespawn)=='function' then
r.attempts+=1
local ok,err=pcall(menus.onRespawn)
r.lastError=ok and nil or tostring(err)
diag(ok and 'autoRespawn' or 'autoRespawnError',
ok and 'Requested normal game respawn via Menus.onRespawn' or tostring(err),1)
else
r.lastError='Menus.onRespawn unavailable; wait for game UI to initialize'
diag('autoRespawnWait',r.lastError,5)
end
end
local function afterTick(state)
if not running then return end
local hp=tonumber(player:GetAttribute('Health')) or 20
if options.hunt and options.antikb and state and state.vel and hp<previousHp and state.vel.Magnitude>.55 then
state.vel=Vector3.new(state.vel.X*.16,math.min(state.vel.Y,.18),state.vel.Z*.16)
end
if hp<previousHp-.03 and not recentAttackerId then
lastHurtAt=os.clock()
retreatUntil=Controller.tickCount+16
end
observeLife('Controller.onTick')
local isAlive=player:GetAttribute('Alive')==true and hp>.01
if options.learn and hp<previousHp-.025 then
if extra.maceAI.phase then
local lost=previousHp-hp
extra.maceAI.damageTaken+=lost
extra.maceAI.reward(extra.maceAI.method or 'chain',-math.min(4,lost)*.28,nil)
end
local attacker=recentAttackerId
if os.clock()-lastHurtAt>2.5 then attacker=nil end
Brain.hurt(attacker,previousHp-hp)
end
local liveKills=tonumber(player:GetAttribute('TotalKills')) or 0
if options.learn and liveKills>Brain.lastKills then Brain.kill(liveKills-Brain.lastKills) end
Brain.lastKills=liveKills
if options.learn and isAlive and state then Brain.tick(state,hp<previousHp and previousHp-hp or 0) end
if options.learn and isAlive and state then Telemetry.sample(state) end
previousHp=hp
extra.maceAI.save(false)
if options.practice and player:GetAttribute('Mode')=='practice' then
local tr=extra.practice
local current=os.clock()
for i=#tr.pending,1,-1 do
local attempt=tr.pending[i]
local model=attempt.model
local observed=model and model.Parent and tonumber(model:GetAttribute('Health'))
if observed and observed<attempt.health-.07 then
tr.hits+=1
tr.damage+=math.max(0,attempt.health-observed)
extra.diagStats.practiceHits=(extra.diagStats.practiceHits or 0)+1
table.remove(tr.pending,i)
elseif current-attempt.t>1.0 then
tr.misses+=1
table.remove(tr.pending,i)
end
end
if tr.attempts-tr.lastTune>=18 then
tr.lastTune=tr.attempts
local ratio=tr.hits/math.max(1,tr.hits+tr.misses)
if ratio<.55 then tr.reach=math.max(2.77,tr.reach-.07)
elseif ratio>.85 then tr.reach=math.min(3.16,tr.reach+.035) end
diag('practiceTune',string.format('Server-confirmed dummy hits %d/%d, reach %.2f, damage %.1f',tr.hits,tr.attempts,tr.reach,tr.damage),0)
if type(writefile)=='function' then
pcall(writefile,'UnstableSMPFFA_training.json',Http:JSONEncode({reach=tr.reach,threshold=tr.threshold,tests=tr.attempts,hits=tr.hits}))
end
end
end
if extra.recentShieldAttempt and os.clock()-extra.recentShieldAttempt.time<.9 then
local entry=extra.recentShieldAttempt
if target and target.id==entry.id and target.model:GetAttribute('Using')~='shield' then
extra.diagStats.shieldOpened+=1
diag('shieldOpened','Shield no longer raised after axe strike',1)
extra.recentShieldAttempt=nil
end
elseif extra.recentShieldAttempt then
extra.recentShieldAttempt=nil
end
if extra.pitPending and state then
local pending=extra.pitPending
if state.pos.Y>pending.y+1.65 then
extra.diagStats.pitEscapes+=1
diag('pitSuccess','Reached higher ground: +'..string.format('%.1f',state.pos.Y-pending.y),0)
extra.pitPending=nil
elseif Controller.tickCount-pending.tick>70 then
diag('pitFailed','Pearl did not reach elevated ledge; retry other route',0)
extra.pitPending=nil
end
end
if state and state.inWeb and extra.lastLogTimes.webEnter==nil then
extra.diagStats.webEscapes+=1
diag('webEnter','Entered cobweb at '..tostring(state.pos),0)
extra.lastLogTimes.webEnter=os.clock()
elseif state and not state.inWeb then
extra.lastLogTimes.webEnter=nil
end
end
local function protectedAfterTick(...)
if not running then return end
local ok,err=pcall(afterTick,...)
if not ok then diag('learnRecover','Learning tick recovered: '..tostring(err),3) end
end
table.insert(Controller.onTick,protectedAfterTick)
connect(Run.Heartbeat,function(dt)
if not running then return end
observeLife('Heartbeat')
autoRespawnTick()
tokens=math.min(1,tokens+math.min(dt,.15)*400)
turnCamera(dt)
if options.hunt then inventoryWork() end
if options.learn and os.clock()-Brain.lastSave>8 then Brain.save(false) end
if options.learn and #Telemetry.buffer>=200 and os.clock()-Telemetry.lastFlush>15 then Telemetry.flush(false) end
end)
connect(player.Idled,function()
pcall(function() VirtualUser:CaptureController();VirtualUser:ClickButton2(Vector2.zero) end)
end)

extra.originalTakeLook=Input.takeLook
Input.takeLook=function(...)
if running and extra.freecam.active then
pcall(extra.originalTakeLook,...)
return Vector2.zero
end
return extra.originalTakeLook(...)
end
extra.refreshObserverGlow=function()
local f=extra.freecam
local char=player.Character
if not f.active or not char then return end
if f.glow and f.glow.Adornee==char and f.glow.Parent then return end
if f.glow then pcall(function()f.glow:Destroy()end) end
local gl=Instance.new('Highlight')
gl.Name='HunterSpectatorYellow'
gl.Adornee=char
gl.FillColor=Color3.fromRGB(255,221,0)
gl.OutlineColor=Color3.fromRGB(255,231,45)
gl.FillTransparency=.55
gl.OutlineTransparency=0
gl.DepthMode=Enum.HighlightDepthMode.AlwaysOnTop
gl.Parent=char
f.glow=gl
end
extra.toggleFreecam=function()
local f=extra.freecam
f.active=not f.active
f.dragging=f.active -- capture mouse on entry; movement rotates without RMB
f.held={}
if f.active then
f.oldMouseFree=Input.mouseFree
f.oldMouseBehavior=UIS.MouseBehavior
f.oldMouseIconEnabled=UIS.MouseIconEnabled
local cam=workspace.CurrentCamera
f.position=cam.CFrame.Position -- independent absolute world position (studs)
local dir=cam.CFrame.LookVector
f.yaw=math.atan2(dir.X,dir.Z)
f.pitch=math.asin(math.clamp(dir.Y,-1,1))
f.targetYaw,f.targetPitch=f.yaw,f.pitch
f.velocity=Vector3.zero
f.oldPerspective=Controller.perspective
repairObserverBinds()
if mode then stopUse() end
Input.releaseAll() -- clears any physical attack/use keys held before K
extra.observerBlocked=true
local CAS=game:GetService('ContextActionService')
local keys={}
for _,code in ipairs(Enum.KeyCode:GetEnumItems()) do
if code~=Enum.KeyCode.Unknown and code~=Enum.KeyCode.K then
keys[#keys+1]=code
end
end
keys[#keys+1]=Enum.UserInputType.MouseButton1
keys[#keys+1]=Enum.UserInputType.MouseButton2
keys[#keys+1]=Enum.UserInputType.MouseButton3
local ok=pcall(function()
CAS:BindActionAtPriority('HunterFreeCamInputSink',function()
return Enum.ContextActionResult.Sink
end,false,30000,table.unpack(keys))
end)
f.contextSink=ok
if f.blockGui then pcall(function() f.blockGui:Destroy() end) end
f.blockGui=Instance.new('ScreenGui')
f.blockGui.Name='HunterObserverInputShield'
f.blockGui.IgnoreGuiInset=true
f.blockGui.ResetOnSpawn=false
f.blockGui.DisplayOrder=100000
f.blockGui.Parent=(gui and gui.Parent) or game:GetService('CoreGui')
local curtain=Instance.new('TextButton')
curtain.Name='ObserverInputBlocker'
curtain.Size=UDim2.fromScale(1,1)
curtain.BackgroundTransparency=1
curtain.BorderSizePixel=0
curtain.Text=''
curtain.AutoButtonColor=false
curtain.Active=true
curtain.Modal=false
curtain.Parent=f.blockGui
extra.refreshObserverGlow()
Controller.perspective=1
Input.mouseFree=true
UIS.MouseBehavior=Enum.MouseBehavior.LockCenter
UIS.MouseIconEnabled=false
diag('freecam','K FreeCam: move mouse to look, no RMB required',0)
else
Controller.perspective=f.oldPerspective or 0
pcall(function() game:GetService('ContextActionService'):UnbindAction('HunterFreeCamInputSink') end)
f.contextSink=nil
extra.observerBlocked=false
if f.blockGui then pcall(function()f.blockGui:Destroy()end);f.blockGui=nil end
if f.glow then pcall(function()f.glow:Destroy()end);f.glow=nil end
f.velocity=Vector3.zero
Input.mouseFree=f.oldMouseFree
UIS.MouseBehavior=f.oldMouseBehavior or Enum.MouseBehavior.Default
UIS.MouseIconEnabled=f.oldMouseIconEnabled~=false
diag('freecam','K FreeCam disabled, native camera restored',0)
end
return f.active
end
connect(UIS.InputBegan,function(k,processed)
if not running then return end
if k.KeyCode==Enum.KeyCode.K and not UIS:GetFocusedTextBox() then
extra.toggleFreecam()
return
end
local f=extra.freecam
if not f.active or UIS:GetFocusedTextBox() then return end
f.held[k.KeyCode]=true
end)
connect(UIS.InputEnded,function(k)
if not running then return end
local f=extra.freecam
f.held[k.KeyCode]=nil
end)
connect(UIS.InputChanged,function(k)
if not running or not extra.freecam.active then return end
local f=extra.freecam
if k.UserInputType==Enum.UserInputType.MouseMovement then
f.targetYaw=f.targetYaw-k.Delta.X*f.lookSensitivity
f.targetPitch=math.clamp(f.targetPitch-k.Delta.Y*f.lookSensitivity,-1.52,1.52)
elseif k.UserInputType==Enum.UserInputType.MouseWheel then
f.speed=math.clamp(f.speed*math.exp(k.Position.Z*.21),5,350)
end
end)
Run:BindToRenderStep('UnstableHunterSpectator',Enum.RenderPriority.Camera.Value+40,function(dt)
if not running or not extra.freecam.active then return end
local f=extra.freecam
local cam=workspace.CurrentCamera
if not cam or not f.position then return end
Input.mouseFree=true
UIS.MouseBehavior=Enum.MouseBehavior.LockCenter
UIS.MouseIconEnabled=false
Controller.perspective=1
extra.refreshObserverGlow()
local dtSafe=math.min(.07,math.max(0,dt))
local blend=1-math.exp(-dtSafe*18)
f.yaw+=deltaYaw(f.yaw,f.targetYaw)*blend
f.pitch+=(f.targetPitch-f.pitch)*blend
local cp,sp=math.cos(f.pitch),math.sin(f.pitch)
local direction=Vector3.new(math.sin(f.yaw)*cp,sp,math.cos(f.yaw)*cp)
local right=Vector3.new(-math.cos(f.yaw),0,math.sin(f.yaw))
local keys=f.held
local move=Vector3.zero
if keys[Enum.KeyCode.W] then move+=direction end
if keys[Enum.KeyCode.S] then move-=direction end
if keys[Enum.KeyCode.A] then move-=right end
if keys[Enum.KeyCode.D] then move+=right end
if keys[Enum.KeyCode.E] or keys[Enum.KeyCode.Space] then move+=Vector3.yAxis end
if keys[Enum.KeyCode.Q] then move-=Vector3.yAxis end
local requested=Vector3.zero
if move.Magnitude>.1 then
local speed=f.speed*(keys[Enum.KeyCode.LeftShift] and 3 or (keys[Enum.KeyCode.LeftControl] and .25 or 1))
requested=move.Unit*speed
end
f.velocity=f.velocity:Lerp(requested,1-math.exp(-dtSafe*9))
f.position+=f.velocity*dtSafe
cam.CameraType=Enum.CameraType.Scriptable
cam.CFrame=CFrame.lookAt(f.position,f.position+direction)
end)
local parent=game:GetService('CoreGui')
if type(gethui)=='function' then
local ok,p=pcall(gethui)
if ok and p then parent=p end
end
gui=Instance.new('ScreenGui')
gui.Name='UnstableSMPHunterGUI'
gui.ResetOnSpawn=false
gui.IgnoreGuiInset=true
gui.DisplayOrder=990
gui.Parent=parent
main=Instance.new('Frame')
main.Size=UDim2.fromOffset(264,493)
main.Position=UDim2.new(0,18,0,100)
main.BackgroundColor3=Color3.fromRGB(21,23,29)
main.BorderSizePixel=0
main.Active=true
main.Parent=gui
Instance.new('UICorner',main).CornerRadius=UDim.new(0,9)
local outline=Instance.new('UIStroke',main)
outline.Color=Color3.fromRGB(69,75,85)
outline.Thickness=1
local function label(parentObj,text,size,color)
local live=(text:find('Цель:') or text:find('Статус:') or text:find('Игроки:'))~=nil
local l=Instance.new(live and 'TextButton' or 'TextLabel')
if live then l.AutoButtonColor=false;l.Active=false;l.Selectable=false end
l.BackgroundTransparency=1
l.Text=text
l.TextSize=size
l.Font=Enum.Font.GothamMedium
l.TextColor3=color or Color3.fromRGB(225,231,238)
l.TextXAlignment=Enum.TextXAlignment.Left
l.Parent=parentObj
return l
end
local title=Instance.new('Frame',main)
title.Size=UDim2.new(1,0,0,37)
title.BackgroundColor3=Color3.fromRGB(34,38,46)
title.BorderSizePixel=0
Instance.new('UICorner',title).CornerRadius=UDim.new(0,9)
local headline=label(title,'  ADAPTIVE PVP HUNTER',12,Color3.new(1,1,1))
headline.Size=UDim2.new(1,-36,1,0)
local close=Instance.new('TextButton',title)
close.Size=UDim2.fromOffset(33,34)
close.Position=UDim2.new(1,-35,0,1)
close.Text='×'
close.TextSize=22
close.Font=Enum.Font.GothamBold
close.TextColor3=Color3.fromRGB(255,112,112)
close.BackgroundTransparency=1
statusBar=Instance.new('Frame',main)
statusBar.Size=UDim2.new(1,-16,0,4)
statusBar.Position=UDim2.fromOffset(8,40)
statusBar.BorderSizePixel=0
statusBar.BackgroundColor3=Color3.fromRGB(55,204,114)
Instance.new('UICorner',statusBar).CornerRadius=UDim.new(1,0)
summary=label(main,'Цель: поиск...',11)
summary.Position=UDim2.fromOffset(10,49)
summary.Size=UDim2.new(1,-20,0,19)
detail=label(main,'Статус: инициализация',10,Color3.fromRGB(162,180,200))
detail.Position=UDim2.fromOffset(10,68)
detail.Size=UDim2.new(1,-20,0,19)
local enemiesHP=label(main,'Игроки: загрузка HP...',10,Color3.fromRGB(217,232,244))
enemiesHP.Position=UDim2.fromOffset(10,87)
enemiesHP.Size=UDim2.new(1,-18,0,35)
enemiesHP.TextYAlignment=Enum.TextYAlignment.Top
enemiesHP.TextWrapped=false
local scroll=Instance.new('ScrollingFrame',main)
scroll.Size=UDim2.new(1,-16,0,251)
scroll.Position=UDim2.fromOffset(8,126)
scroll.BackgroundTransparency=1
scroll.BorderSizePixel=0
scroll.ScrollBarThickness=3
scroll.ScrollBarImageColor3=Color3.fromRGB(112,134,149)
scroll.AutomaticCanvasSize=Enum.AutomaticSize.Y
scroll.CanvasSize=UDim2.new()
local layout=Instance.new('UIListLayout',scroll)
layout.Padding=UDim.new(0,4)
layout.SortOrder=Enum.SortOrder.LayoutOrder
local entries={
{'hunt','Full Auto PvP'},
{'respawn','Auto Respawn | снова в бой'},
{'smooth','Fast Smooth Cam'},
{'hpview','Player HP | над головами'},
{'shield','Smart Shield | защита'},
{'totem','Totem Saver | вторая жизнь'},
{'predict','Bow Prediction | упреждение'},
{'path','Pathfinder | обход стен'},
{'crit','Fast Continuous Crits | быстрые криты'},
{'maceai','MACE AI | ветер + элитры + молот'},
{'macefocus','MACE ONLY | основной молот'},
{'rage','RAGE | давление + анти-молот'},
{'webs','Web Pearl | выход из паутины'},
{'pit','Pit Rescue | выход из ям'},
{'food','Auto Food | голод'},
{'restock','Auto Restock | пополнение'},
{'buffs','Auto Buffs | зелья без врагов'},
{'smashguard','Mace Counter | предикт молота'},
{'axebreak','Axe Shield Break | сбивает щит'},
{'elytra','Elytra Intercept | уклонение'},
{'practice','Practice Calibration | учится на манекене'},
{'learn','BATTLE BRAIN | учится на PvP-смертях'},
{'tntguard','TNT Defense | щит и отход'},
{'intercept','Pearl Intercept | за целью'},
{'panicpearl','Panic Pearl | экстренный отход'},
{'bow','Bow Sniper'},
{'disc','Disc Aimbot'},
{'pearl','Pearl Rush'},
{'lunge','Lunge III Rush'},
{'gapple','Auto Gapples'},
{'antikb','Anti Knockback'}
}
for i,entry in ipairs(entries) do
local key,desc=entry[1],entry[2]
local button=Instance.new('TextButton',scroll)
button.Name=key
button.LayoutOrder=i
button.Size=UDim2.new(1,-5,0,29)
button.BackgroundColor3=Color3.fromRGB(41,45,54)
button.BorderSizePixel=0
button.Font=Enum.Font.GothamMedium
button.TextSize=11
button.TextXAlignment=Enum.TextXAlignment.Left
button.TextTransparency=0
button.ZIndex=3
button.Text='  '..desc..(options[key] and '   [ON]' or '   [OFF]')
button.TextColor3=options[key] and Color3.fromRGB(169,255,186) or Color3.fromRGB(207,212,217)
Instance.new('UICorner',button).CornerRadius=UDim.new(0,5)
uiRows[key]={button=button,desc=desc}
connect(button.MouseButton1Click,function()
options[key]=not options[key]
button.Text='  '..desc..(options[key] and '   [ON]' or '   [OFF]')
button.TextColor3=options[key] and Color3.fromRGB(169,255,186) or Color3.fromRGB(207,212,217)
if key=='hunt' and not options.hunt then
target=nil
for k in pairs(wants) do wants[k]=false end
desiredLook=nil
if mode then stopUse() end
end
save()
end)
end
local footer=label(main,'Log →',10,Color3.fromRGB(125,137,148))
footer.Position=UDim2.fromOffset(10,380)
footer.Size=UDim2.new(1,-20,0,17)
local copyReport=Instance.new('TextButton',main)
copyReport.Name='CopyCombatReport'
copyReport.Position=UDim2.fromOffset(142,381)
copyReport.Size=UDim2.fromOffset(107,22)
copyReport.Text='Copy battle log'
copyReport.TextColor3=Color3.fromRGB(213,234,249)
copyReport.BackgroundColor3=Color3.fromRGB(49,66,80)
copyReport.Font=Enum.Font.GothamMedium
copyReport.TextSize=10
copyReport.ZIndex=3
Instance.new('UICorner',copyReport).CornerRadius=UDim.new(0,4)

local camInstructions=label(main,'K: FreeCam | mouse look (no RMB) | WASD QE | wheel speed',9,Color3.fromRGB(136,173,198))
camInstructions.Position=UDim2.fromOffset(10,407)
camInstructions.Size=UDim2.new(1,-18,0,15)
local brainStatus=label(main,'BRAIN: loading...',10,Color3.fromRGB(255,221,94))
brainStatus.Position=UDim2.fromOffset(10,432)
brainStatus.Size=UDim2.new(1,-20,0,19)
local copyBrain=Instance.new('TextButton',main)
copyBrain.Name='ExportCombatBrain'
copyBrain.Position=UDim2.fromOffset(10,456)
copyBrain.Size=UDim2.fromOffset(239,24)
copyBrain.Text='Export brain memory JSON'
copyBrain.TextSize=11
copyBrain.Font=Enum.Font.GothamMedium
copyBrain.TextColor3=Color3.fromRGB(255,230,153)
copyBrain.BackgroundColor3=Color3.fromRGB(64,58,41)
Instance.new('UICorner',copyBrain).CornerRadius=UDim.new(0,5)

local healthTags={}
local healthPool={}
local function createHealthTag()
local tag=Instance.new('BillboardGui')
tag.Name='HunterHealth'
tag.ResetOnSpawn=false -- otherwise Roblox deletes all health bars on death
tag.Size=UDim2.fromOffset(126,29)
tag.StudsOffsetWorldSpace=Vector3.new(0,3.7,0)
tag.AlwaysOnTop=true
tag.MaxDistance=420
tag.Enabled=false
tag.Parent=player:WaitForChild('PlayerGui')
local panel=Instance.new('Frame',tag)
panel.Size=UDim2.fromScale(1,1)
panel.BorderSizePixel=0
panel.BackgroundColor3=Color3.fromRGB(14,16,21)
panel.BackgroundTransparency=.15
Instance.new('UICorner',panel).CornerRadius=UDim.new(0,5)
local name=label(panel,'',10,Color3.new(1,1,1))
name.TextXAlignment=Enum.TextXAlignment.Center
name.Size=UDim2.new(1,-3,0,17)
local track=Instance.new('Frame',panel)
track.Position=UDim2.fromOffset(5,20)
track.Size=UDim2.new(1,-10,0,5)
track.BackgroundColor3=Color3.fromRGB(67,39,42)
track.BorderSizePixel=0
local fill=Instance.new('Frame',track)
fill.Size=UDim2.fromScale(1,1)
fill.BackgroundColor3=Color3.fromRGB(72,219,119)
fill.BorderSizePixel=0
return {gui=tag,name=name,fill=fill,owner=nil}
end
for i=1,24 do healthPool[i]=createHealthTag() end
local function refreshHealthTags()
if not running or not gui then return end
local seen={}
if options.hpview then
local ok,people=pcall(World.targets)
if ok and type(people)=='table' then
for _,t in ipairs(people) do
if t.model and t.model.Parent and Controller.state and (t.feet-Controller.state.pos).Magnitude<140 then
local m=t.model
local part=m.PrimaryPart or m:FindFirstChild('HumanoidRootPart') or m:FindFirstChild('Head')
if part then
seen[m]=true
local item=healthTags[m]
if not item then
for _,candidate in ipairs(healthPool) do
if not candidate.owner then
item=candidate
candidate.owner=m
healthTags[m]=item
break
end
end
end
if item then
local hp=tonumber(m:GetAttribute('Health')) or 0
local max=math.max(1,tonumber(m:GetAttribute('MaxHealth')) or 20)
local name=tostring(m:GetAttribute('DisplayName') or m.Name)
if #name>14 then name=name:sub(1,14) end
item.gui.Adornee=part
item.gui.Enabled=true
item.name.Text=string.format('%s  %.1f/%.0f',name,hp,max)
item.fill.Size=UDim2.fromScale(math.clamp(hp/max,0,1),1)
item.fill.BackgroundColor3=hp/max>.55 and Color3.fromRGB(70,217,114) or (hp/max>.28 and Color3.fromRGB(247,192,63) or Color3.fromRGB(241,91,84))
end
end
end
end
end
end
for m,entry in pairs(healthTags) do
if not seen[m] or not options.hpview or not m.Parent then
entry.gui.Enabled=false
entry.gui.Adornee=nil
entry.owner=nil
healthTags[m]=nil
end
end
end
local dragging,startPos,windowPos=false,nil,nil
connect(title.InputBegan,function(input)
if input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch then
dragging=true
startPos=input.Position
windowPos=main.Position
end
end)
connect(UIS.InputEnded,function(input)
if input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch then dragging=false end
end)
connect(UIS.InputChanged,function(input)
if dragging and (input.UserInputType==Enum.UserInputType.MouseMovement or input.UserInputType==Enum.UserInputType.Touch) then
local d=input.Position-startPos
main.Position=UDim2.new(windowPos.X.Scale,windowPos.X.Offset+d.X,windowPos.Y.Scale,windowPos.Y.Offset+d.Y)
end
end)
local api={}
function api.freecam() return extra.toggleFreecam() end
function api.cameraPosition() return extra.freecam.position end
function api.unload()
if not running then return end
Telemetry.finishPlan(false)
Telemetry.flush(true) -- persist all detailed frames on Unload
Brain.save(true) -- persist the latest enemy models even on manual Unload
extra.maceAI.save(true) -- persist adaptive mace route scores
if mode then stopUse() end
if extra.freecam.active then pcall(extra.toggleFreecam) end
pcall(repairObserverBinds)
if extra.freecam.blockGui then pcall(function()extra.freecam.blockGui:Destroy()end)end
if extra.freecam.glow then pcall(function()extra.freecam.glow:Destroy()end)end
pcall(function()Run:UnbindFromRenderStep('UnstableHunterSpectator')end)
Input.takeLook=extra.originalTakeLook
pcall(function() Input.setVirtual('attack',false) end)
extra.trapMining=false
extra.webMining=false
pcall(function() Input.setVirtual('use',false) end)
for _,entry in ipairs(healthPool) do pcall(function() entry.gui:Destroy() end) end
table.clear(healthTags)
running=false
target=nil
desiredLook=nil
for k in pairs(wants) do wants[k]=false end
Input.isDown=originalIsDown
for i=#Controller.beforeTick,1,-1 do
if Controller.beforeTick[i]==protectedCombatTick then table.remove(Controller.beforeTick,i) end
end
for i=#Controller.onTick,1,-1 do
if Controller.onTick[i]==protectedAfterTick then table.remove(Controller.onTick,i) end
end
for _,con in ipairs(links) do pcall(function() con:Disconnect() end) end
table.clear(links)
if gui then pcall(function() gui:Destroy() end) end
if env[KEY]==api then env[KEY]=nil end
end
function api.status()
local state=Controller.state
local now=os.clock()
local bomb,pos,dist=explosionThreat(now)
local pearlDir,n=target and chasePearl(target,now)
return {active=running,hunt=options.hunt,nav=navMode,mode=mode,
autoRespawn={enabled=options.respawn,attempts=extra.autoRespawn.attempts,
successes=extra.autoRespawn.successes,waiting=extra.autoRespawn.wasDead,
error=extra.autoRespawn.lastError},
critSpeed=extra.critStats,
rage={enabled=options.rage,closeHits=extra.rage.closePunches,blocked=extra.rage.blockedMelee,
earlyDodges=extra.rage.earlyDodge,threatReads=extra.rage.defenseReads,flightLockFrames=extra.rage.flightLockFrames},
maceAI={enabled=options.maceai,phase=extra.maceAI.phase,method=extra.maceAI.method,
launches=extra.maceAI.launches,windLaunches=extra.maceAI.windLaunches,
rocketLaunches=extra.maceAI.rocketLaunches,smashes=extra.maceAI.smashes,
confirmed=extra.maceAI.confirmedSmashes,damage=extra.maceAI.damage,
misses=extra.maceAI.misses,fallWindows=extra.maceAI.fallWindows,
reachWindows=extra.maceAI.reachWindows,lowChargeWindows=extra.maceAI.lowChargeWindows,
arms=extra.maceAI.arms,chain=extra.maceChain,
variants=extra.maceAI.variants,currentVariant=extra.maceAI.windVariant,
mobility=extra.mobility,prematureStrikesPrevented=extra.maceAI.prematureStrikesPrevented or 0,
glideStartedTick=extra.maceAI.glideStartedTick,
pearlTests=extra.maceAI.pearlTests,
pearlSuccess=extra.maceAI.pearlSuccess,pearlFailures=extra.maceAI.pearlFailures},
freecam=extra.freecam.active,freecamPos=extra.freecam.position and tostring(extra.freecam.position),training={attempts=extra.practice.attempts,hits=extra.practice.hits,misses=extra.practice.misses,reach=extra.practice.reach},elytraThreat=extra.smashCached and extra.smashCached.gliding or false,path=extra.route and {done=extra.route.done,waypoints=extra.route.route and #extra.route.route or 0,index=extra.route.index,expanded=extra.route.visited} or nil,
target=target and target.model and target.model.Name,
targetDist=target and state and (target.feet-state.pos).Magnitude,
inWeb=state and state.inWeb, bomb=bomb, bombDist=dist,
offhand=Hands.inv.offhand and Hands.inv.offhand.id,
holding=Hands.held() and Hands.held().id,
validChasePearl=pearlDir~=nil,
validEscapePearl=state and escapePearl(target,now)~=nil,
lastTeleportSeconds=now-lastTeleportChase,
hp=tonumber(player:GetAttribute('Health')) or 0,food=player:GetAttribute('Food'),restocking=extra.restockBusy,
smash=extra.smashCached and extra.smashCached.enemy and extra.smashCached.enemy.model.Name or nil,
smashDistance=extra.smashCached and extra.smashCached.separation,pit=extra.pitCached and extra.pitCached.height,
lastMaceTrap=extra.lastTrapAt,lastFoodAt=extra.lastFoodAt,historyCount=#extra.diagnosticEvents,
maceTotemPriority=os.clock()-extra.lastMaceSeenAt<7,pitPending=extra.pitPending~=nil,
exposed=target and extra.exposure(target,now) or false,
critStage=extra.critCycle and (Controller.state.onGround and 'ground' or 'air') or nil,
hpGui=options.hpview,webPearl=extra.lastWebPearl,webLanding=extra.webLand and tostring(extra.webLand),
spectatorInputBlocked=extra.observerBlocked,observerYellow=extra.freecam.glow~=nil,
buff=extra.buffPlan and {phase=extra.buffPlan.phase,potion=extra.buffPlan.potion} or nil,
buffEffects=activeEffects(),buffStats=extra.potionStats,webRestocks=extra.webRestocks,
hudCharge=Hands.strength(Controller.alpha()),
bow={draws=extra.bowState.draws,shots=extra.bowState.shots,
failedStarts=extra.bowState.failedStarts,cancelled=extra.bowState.cancelled,
native=Hands.using and Hands.using.kind or nil,charge=extra.bowState.lastCharge,
ticks=extra.bowState.lastTicks},
maceDefense=extra.maceState,
brain=Brain.snapshot(),telemetry=Telemetry.snapshot(),
trapBatch=extra.trapBatch and {sent=extra.trapBatch.sent,total=#extra.trapBatch.cells},
glideSpear=extra.smashCached and extra.smashCached.spear or false,avoidedWebLunges=extra.noLungeIntoWeb,
lastUI=extra.lastUiUpdate,uiError=extra.guiLastError,uiStage=extra.uiStage,uiThread=extra.uiThread,uiPlayersID=extra.uiIdentityPlayers}
end
function api.report()
local state=Controller.state
local inv={}
for i=1,9 do
local stack=Hands.inv.hotbar[i]
inv[i]=stack and {id=stack.id,count=stack.count or 1} or false
end
local others={}
local ok,all=pcall(World.targets)
if ok then
for _,person in ipairs(all) do
if state and (person.feet-state.pos).Magnitude<25 then
others[#others+1]={name=person.model.Name,dist=math.floor((person.feet-state.pos).Magnitude*10)/10,
hp=person.model:GetAttribute('Health'),item=enemyHeldId(person)}
end
end
end
return {game=game.Name,placeId=game.PlaceId,clock=os.clock(),
nav=navMode,mode=mode,target=target and target.model and target.model.Name,
food=player:GetAttribute('Food'),hp=player:GetAttribute('Health'),pos=state and tostring(state.pos),
onGround=state and state.onGround,inWeb=state and state.inWeb,hCollide=state and state.hCollide,
freecam=extra.freecam.active,training={attempts=extra.practice.attempts,hits=extra.practice.hits,misses=extra.practice.misses,damage=extra.practice.damage,reach=extra.practice.reach},elytraThreat=extra.smashCached and extra.smashCached.gliding or false,route=extra.route and {active=true,steps=extra.route.route and #extra.route.route or 0,index=extra.route.index,expanded=extra.route.visited,done=extra.route.done} or nil,
trapVictim=extra.trapVictimId,trapAge=os.clock()-extra.trapVictimSince,
velocity=state and tostring(state.vel),offhand=Hands.inv.offhand and Hands.inv.offhand.id,
hotbar=inv,nearbyEnemies=others,statistics=extra.diagStats,history=extra.diagnosticEvents,
respawn=extra.autoRespawn,critSpeed=extra.critStats,
options=options,brain=Brain.snapshot(),telemetry=Telemetry.snapshot()}
end
function api.testMaceEvade()
local s=Controller.state
if not s then return {ready=false} end
local dry=extra.smashEvade({enemy={feet=s.pos+Vector3.new(0,13,0)},
point=s.pos,tt=.85,elevation=13,separation=0},true)
return {ready=true,safe=dry and dry.safe or false,
direction=dry and dry.dir and tostring(dry.dir) or nil,
score=dry and dry.score or nil}
end
function api.testMacePrediction()
local s=Controller.state
local base=s and s.pos or Vector3.zero
local results={}
for _,test in ipairs({
{label='straight fall',height=12,v=Vector3.new(0,-8,0)},
{label='sideways fall',height=12,v=Vector3.new(8,-8,2)},
{label='long fall',height=36,v=Vector3.new(0,-2,0)}
}) do
local prediction=extra.predictMaceDrop({feet=base+Vector3.new(0,test.height,0)},test.v,base)
results[#results+1]={name=test.label,predicted=prediction~=nil,
eta=prediction and prediction.tt or nil,
offset=prediction and Vector3.new(prediction.point.X-base.X,0,prediction.point.Z-base.Z).Magnitude or nil}
end
return results
end
function api.brain() return Brain.snapshot() end
function api.telemetry() return Telemetry.snapshot() end
function api.flushTelemetry() return Telemetry.flush(true) end
function api.learnedSituations()
local out={}
for key,bag in pairs(Telemetry.patterns) do
local arms={}
for name,a in pairs(bag.arms or {})do arms[#arms+1]={name=name,episodes=a.n,score=Telemetry.q(a.ema),dealt=Telemetry.q(a.deal),taken=Telemetry.q(a.take),deaths=a.deaths} end
table.sort(arms,function(a,b)return a.score>b.score end)
out[#out+1]={context=key,episodes=bag.n,arms=arms}
end
table.sort(out,function(a,b)return a.episodes>b.episodes end)
while #out>35 do table.remove(out) end
return out
end
function api.testDeathDetector()
local a,r,n=false,false,0
local sequence={{true,20},{true,12},{false,0},{false,0},{false,0},
{true,20},{true,4},{true,0},{false,0},{true,20}}
for _,v in ipairs(sequence) do
local healthy=v[1] and v[2]>.05
local dead=not v[1] or v[2]<=.01
if healthy and not a then a=true;r=false end
if dead and a and not r then n+=1;a=false;r=true end
end
return {pass=n==2,expected=2,actual=n,liveArmed=Brain.life.armed,
realRecorded=Brain.data.global.deaths}
end
function api.opponentMemory(id)
if id then
return Brain.data.opponents[tostring(id)]
end
return target and Brain.data.opponents[tostring(target.id)] or nil
end
function api.deathReplays()
local out={}
for _,d in ipairs(Brain.data.deaths) do
out[#out+1]={at=d.at,by=d.by,style=d.style,plan=d.plan,lesson=d.lesson,frames=#d.frames}
end
return out
end
function api.saveBrain() return Brain.save(true) end
function api.exportBrain()
Brain.save(true)
local ok,data=pcall(Http.JSONEncode,Http,Brain.data)
if not ok then return false,tostring(data) end
local cb=type(setclipboard)=='function' and setclipboard or type(toclipboard)=='function' and toclipboard
local copied=cb and pcall(cb,data) or false
local stored=type(writefile)=='function' and pcall(writefile,Brain.file,data) or false
return copied or stored,Brain.file
end
connect(copyBrain.MouseButton1Click,function()
local ok=api.exportBrain()
copyBrain.Text=ok and 'BRAIN EXPORTED ✓' or 'Cannot export brain'
end)
function api.exportReport()
local ok,str=pcall(function()return Http:JSONEncode(api.report()) end)
if not ok then return false,tostring(str) end
local written=false
if type(writefile)=='function' then written=pcall(writefile,'UnstableSMPFFA_report.json',str) end
local cb=type(setclipboard)=='function' and setclipboard or type(toclipboard)=='function' and toclipboard
local copied=cb and pcall(cb,str) or false
return copied or written,(copied and 'Copied to clipboard' or (written and 'Saved UnstableSMPFFA_report.json' or 'Clipboard/file unavailable'))
end
connect(copyReport.MouseButton1Click,function()
local ok,message=api.exportReport()
copyReport.Text=ok and 'Report ready ✓' or 'No export API'
diag('report',message,0)
end)
env[KEY]=api
connect(close.MouseButton1Click,api.unload)
extra.refresh=0
extra.healthErrorShown=false
connect(Run.Heartbeat,function(dt)
if not running then return end
extra.refresh=extra.refresh+dt
if extra.refresh<.13 then return end
extra.refresh=0
if type(writefile)=='function' and os.clock()-extra.lastReportSaved>14 then
extra.lastReportSaved=os.clock()
pcall(function() writefile('UnstableSMPFFA_report.json',Http:JSONEncode(api.report())) end)
end
if type(setthreadidentity)=='function' then pcall(setthreadidentity,8) end
local ok,err=pcall(refreshHealthTags)
if not ok and not extra.healthErrorShown then
extra.healthErrorShown=true
warn('[Hunter HP] ',tostring(err))
end
local uiOk,uiErr=pcall(function()
statusBar.BackgroundColor3=options.hunt and Color3.fromRGB(55,204,114) or Color3.fromRGB(115,119,129)
for key,r in pairs(uiRows) do
r.button.Text='  '..r.desc..(options[key] and '   [ON]' or '   [OFF]')
r.button.TextColor3=options[key] and Color3.fromRGB(169,255,186) or Color3.fromRGB(207,212,217)
end
if options.hunt then
local allHp={}
local okList,nearby=pcall(World.targets)
if okList and Controller.state then
table.sort(nearby,function(a,b)
return (a.feet-Controller.state.pos).Magnitude<(b.feet-Controller.state.pos).Magnitude
end)
for i=1,math.min(3,#nearby) do
local m=nearby[i].model
local health=tonumber(m:GetAttribute('Health')) or 0
local name=tostring(m:GetAttribute('DisplayName') or m.Name)
allHp[#allHp+1]=string.format('%s %.1f HP',name:sub(1,15),health)
end
end
enemiesHP.Text=#allHp>0 and table.concat(allHp,'   •   ') or 'Игроки: никого рядом'
if target and target.model and target.model.Parent and Controller.state then
local dist=(target.feet-Controller.state.pos).Magnitude
local health=tonumber(target.model:GetAttribute('Health')) or 0
local maximum=tonumber(target.model:GetAttribute('MaxHealth')) or 20
summary.Text=string.format('%s  |  HP %.1f/%.0f  |  %.0fм',target.model.Name,health,maximum,dist)
else
summary.Text='Цель: поиск игроков...'
end
detail.Text='Тактика: '..(mode or navMode)..'  |  HP '..tostring(math.floor((player:GetAttribute('Health') or 0)*10)/10)
else
enemiesHP.Text='HP игроков: пауза'
summary.Text='Пауза  |  настройки сохранены'
detail.Text='Нажми Full Auto PvP для старта'
end
end)
if not uiOk and not extra.healthErrorShown then
extra.healthErrorShown=true
warn('[Hunter GUI] ',tostring(uiErr))
end
end)
extra.hudClock=0
connect(Run.RenderStepped,function(dt)
if not running or not gui then return end
extra.hudClock+=dt
if extra.hudClock<.24 then return end
extra.hudClock=0
local ok,err=pcall(function()
extra.uiThread=type(getthreadidentity)=='function' and getthreadidentity() or -1
extra.uiStage='buttons'
local brain=Brain.snapshot()
brainStatus.Text=string.format('BRAIN  %d ENEMIES  |  %d DEATHS  |  %s',
brain.opponents,brain.deaths,string.upper(brain.plan or 'OBSERVE'))
for key,row in pairs(uiRows) do
row.button.Text='  '..row.desc..(options[key] and '   [ON]' or '   [OFF]')
row.button.TextColor3=options[key] and Color3.fromRGB(169,255,186) or Color3.fromRGB(207,212,217)
end
extra.uiStage='bar'
statusBar.BackgroundColor3=options.hunt and Color3.fromRGB(55,204,114) or Color3.fromRGB(115,119,129)
extra.uiStage='targets'
if options.hunt and Controller.state then
local all={}
local people=World.targets()
table.sort(people,function(a,b)
return (a.feet-Controller.state.pos).Magnitude<(b.feet-Controller.state.pos).Magnitude
end)
for i=1,math.min(3,#people) do
local m=people[i].model
local h=tonumber(m:GetAttribute('Health')) or 0
local name=tostring(m:GetAttribute('DisplayName') or m.Name)
all[#all+1]=string.format('%s %.1fHP',name:sub(1,13),h)
end
extra.uiStage='playersCompose'
local display=#all>0 and table.concat(all,'  |  ') or 'Игроков рядом нет'
extra.uiStage='playersSet'
extra.uiIdentityPlayers=type(getthreadidentity)=='function' and getthreadidentity() or -1
if type(setthreadidentity)=='function' then pcall(setthreadidentity,8) end
enemiesHP.Text=display
extra.uiStage='targetText'
if target and target.model and target.model.Parent then
local h=tonumber(target.model:GetAttribute('Health')) or 0
local max=tonumber(target.model:GetAttribute('MaxHealth')) or 20
local d=(target.feet-Controller.state.pos).Magnitude
summary.Text=string.format('%s  HP %.1f/%.0f  |  %.0fм',target.model.Name,h,max,d)
else
summary.Text='Цель: поиск...'
end
extra.uiStage='detailText'
detail.Text='Тактика: '..(mode or navMode)..'   |   HP '..string.format('%.1f',tonumber(player:GetAttribute('Health')) or 0)
else
enemiesHP.Text=options.hunt and 'Ожидаю персонажа...' or 'HP: пауза'
summary.Text=options.hunt and 'Цель: поиск...' or 'Бот на паузе'
detail.Text=options.hunt and navMode or 'Нажми Full Auto PvP'
end
extra.lastUiUpdate=os.clock()
extra.uiStage='ok'
end)
if not ok then extra.guiLastError=tostring(err) end
end)
save()
diag('brainLoad',Brain.restored and 'Combat brain memory restored from PC' or 'Combat brain started fresh; it will persist locally',0)
warn('[Unstable SMP FFA] Adaptive PvP Hunter + Battle Brain loaded. Unload = X.')
