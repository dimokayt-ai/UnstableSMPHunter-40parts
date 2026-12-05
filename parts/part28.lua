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
