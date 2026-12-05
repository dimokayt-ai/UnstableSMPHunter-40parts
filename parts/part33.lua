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
