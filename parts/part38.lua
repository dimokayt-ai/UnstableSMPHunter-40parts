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
