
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
