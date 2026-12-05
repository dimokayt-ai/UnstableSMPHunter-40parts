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
