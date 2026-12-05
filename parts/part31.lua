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
