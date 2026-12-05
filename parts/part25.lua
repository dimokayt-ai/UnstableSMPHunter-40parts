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
