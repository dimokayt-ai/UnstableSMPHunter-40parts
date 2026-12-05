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
