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
