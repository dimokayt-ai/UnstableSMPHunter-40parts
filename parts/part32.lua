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
