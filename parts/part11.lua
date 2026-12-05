local memory=Brain.data.pearlMemory or {good=0,bad=0,byKind={}}
Brain.data.pearlMemory=memory
local by=memory.byKind[p.kind]
if not by then by={good=0,bad=0};memory.byKind[p.kind]=by end
if failed then
memory.bad=(memory.bad or 0)+1;by.bad=(by.bad or 0)+1
if Telemetry.planned then Telemetry.planned.badPearl=true end
else
memory.good=(memory.good or 0)+1;by.good=(by.good or 0)+1
end
Brain.dirty=true
Telemetry.event('pearl_result',{kind=p.kind,from=Telemetry.vec(p.from,10),
actual=Telemetry.vec(here,10),expected=Telemetry.vec(p.expected,10),
moved=p.moved and 1 or 0,unsafe=risky and 1 or 0,died=died and 1 or 0,
success=not failed and 1 or 0,elapsed=Telemetry.q(elapsed)})
Telemetry.pearl=nil
end
function Telemetry.mistakes()
local mistakes={}
local now=os.clock()
for i=#Telemetry.recentErrors,1,-1 do
local x=Telemetry.recentErrors[i]
if now-x.at<=12 and #mistakes<13 then mistakes[#mistakes+1]=x end
end
if Telemetry.terrainRisk>=2 then mistakes[#mistakes+1]={kind='edge_danger',risk=Telemetry.terrainRisk}end
if Telemetry.planned then mistakes[#mistakes+1]={kind='last_plan',name=Telemetry.planned.plan,
deal=Telemetry.q(Telemetry.planned.deal),taken=Telemetry.q(Telemetry.planned.take)}end
return mistakes
end
function Telemetry.death(reason)
Telemetry.resolvePearl(true)
Telemetry.event('death',{source=tostring(reason),plan=Brain.plan,
hp=Telemetry.q(player:GetAttribute('Health') or 0),records=Telemetry.frames,events=Telemetry.events})
Telemetry.finishPlan(true)
Telemetry.flush(true)
end
function Telemetry.sample(state)
if not options.learn or not state or player:GetAttribute('Alive')~=true then return end
local now=os.clock()
if now-Telemetry.lastSnapshot<.049 then return end -- nominal 20 Hz, avoid lag catchup
Telemetry.lastSnapshot=now
Telemetry.resolvePearl(false,state)
local hp=tonumber(player:GetAttribute('Health')) or 0
local f={t=Telemetry.q(now,1000),e='frame',tick=Controller.tickCount,
p=Telemetry.vec(state.pos,100),v=Telemetry.vec(state.vel,100),hp=Telemetry.q(hp,100),food=Telemetry.q(player:GetAttribute('Food') or 20,10),
ground=state.onGround and 1 or 0,web=state.inWeb and 1 or 0,
glide=state.gliding and 1 or 0,fall=Telemetry.q(state.fallDistance or 0),collide=state.hCollide and 1 or 0,
yaw=Telemetry.q(Controller.yaw,1000),pitch=Telemetry.q(Controller.pitch,1000),
charge=Telemetry.q(Hands.strength(Controller.alpha()),1000),
nav=string.sub(navMode,1,38),plan=Brain.plan,
mode=mode or '',holding=Hands.held() and Hands.held().id or '',
off=Hands.inv.offhand and Hands.inv.offhand.id or '',
near=Telemetry.nearby,close=Telemetry.nearby5,risk=Telemetry.terrainRisk}
local foe=target
if foe and foe.model and foe.model.Parent then
f.enemy=tostring(foe.id)
f.distance=Telemetry.q((foe.feet-state.pos).Magnitude)
f.enemyPos=Telemetry.vec(foe.feet,10)
f.enemyHp=Telemetry.q(tonumber(foe.model:GetAttribute('Health')) or 0,10)
f.enemyItem=learnWeapon(foe)
f.enemyUse=tostring(foe.model:GetAttribute('Using') or '')
f.enemyGlide=foe.model:GetAttribute('Gliding')==true and 1 or 0
f.enemyVel=Telemetry.vec(motion[foe.id] and motion[foe.id].vel,10)
end
Telemetry.buffer[#Telemetry.buffer+1]=f
Telemetry.frames+=1
if state.inWeb and not Telemetry.wasWeb then
if Telemetry.planned then Telemetry.planned.webFail=true end
Telemetry.event('web_enter',{p=Telemetry.vec(state.pos,10),nav=navMode})
elseif not state.inWeb and Telemetry.wasWeb then
Telemetry.event('web_exit',{p=Telemetry.vec(state.pos,10)})
end
Telemetry.wasWeb=state.inWeb
if Telemetry.lastNav~=navMode then
Telemetry.event('nav_change',{from=Telemetry.lastNav or '',to=navMode})
Telemetry.lastNav=navMode
end
if now-Telemetry.lastRich>.24 then
Telemetry.lastRich=now
local ok,all=pcall(World.targets)
if ok and type(all)=='table' then
local near5,near24=0,0
local details={}
for _,e in ipairs(all)do
local dist=(e.feet-state.pos).Magnitude
if dist<24 then near24+=1 end
if dist<5.5 then near5+=1 end
if dist<18 and #details<8 then
details[#details+1]={id=tostring(e.id),d=Telemetry.q(dist),hp=Telemetry.q(e.model:GetAttribute('Health') or 0),
pos=Telemetry.vec(e.feet,10),item=learnWeapon(e),use=e.model:GetAttribute('Using') or '',
glide=e.model:GetAttribute('Gliding')==true and 1 or 0}
end
end
Telemetry.nearby,Telemetry.nearby5=near24,near5
Telemetry.event('scan',{players=details,near=near24,close=near5})
end
end
if now-Telemetry.lastRisk>1.25 then
Telemetry.lastRisk=now
local failed=0
for _,delta in ipairs({Vector3.new(.8,0,0),Vector3.new(-.8,0,0),Vector3.new(0,0,.8),Vector3.new(0,0,-.8)})do
local loc=state.pos+delta
local hit=World.blockRay(loc+Vector3.new(0,1,0),Vector3.new(0,-1,0),5,{'Solid'})
if not hit or hit.normal.Y<.62 then failed+=1 end
end
Telemetry.terrainRisk=failed
Telemetry.event('terrain',{risk=failed,loc=Telemetry.vec(state.pos,10)})
end
if #Telemetry.buffer>=340 then Telemetry.flush(false) end
end
function Telemetry.snapshot()
local n=0;for _ in pairs(Telemetry.patterns)do n+=1 end
return {hz=20,richHz=4,frames=Telemetry.frames,events=Telemetry.events,
pending=#Telemetry.buffer,files=Telemetry.seq,flushed=Telemetry.flushed,failures=Telemetry.failed,
contexts=n,plan=Telemetry.planned and Telemetry.planned.plan,
pearls=Brain.data.pearlMemory and {good=Brain.data.pearlMemory.good,bad=Brain.data.pearlMemory.bad} or nil,
risk=Telemetry.terrainRisk,near=Telemetry.nearby,close=Telemetry.nearby5,
