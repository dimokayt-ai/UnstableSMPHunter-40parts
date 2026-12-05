if state and not Telemetry.pearl then
Telemetry.pearl={t=os.clock(),kind=kind,from=state.pos,
health=tonumber(player:GetAttribute('Health')) or 20,
expected=extra.webLand or (extra.pitPending and extra.pitPending.pos),
moved=false,landing=nil}
end
end
if #Telemetry.buffer>=1700 then Telemetry.flush(false) end
local data={t=Telemetry.q(os.clock(),1000),e=kind}
if type(attrs)=='table' then for k,v in pairs(attrs) do data[k]=v end end
Telemetry.buffer[#Telemetry.buffer+1]=data
Telemetry.events+=1
if #Telemetry.buffer>=340 then Telemetry.flush(false) end
end
extra.telemetryEvent=Telemetry.event
function Telemetry.flush(force)
if type(writefile)~='function' then return false end
if #Telemetry.buffer==0 then return true end
local now=os.clock()
if not force and #Telemetry.buffer<310 and now-Telemetry.lastFlush<18 then return false end
local batch=Telemetry.buffer
local fn=Telemetry.prefix..string.format('%06d',Telemetry.seq+1)..'.json'
local payload={v=1,session=Telemetry.session,seq=Telemetry.seq+1,
created=os.time(),duration=Telemetry.q(now-Telemetry.lastFlush),records=batch}
local ok,raw=pcall(Http.JSONEncode,Http,payload)
if not ok then Telemetry.failed+=1;return false end
local saved=pcall(writefile,fn,raw)
if not saved then Telemetry.failed+=1;return false end
Telemetry.seq+=1
Telemetry.buffer={}
Telemetry.flushed+=#batch
Telemetry.lastFlush=now
local index={v=1,seq=Telemetry.seq,flushed=Telemetry.flushed,session=Telemetry.session,
lastFile=fn,bytes=#raw,lastSaved=os.time()}
pcall(writefile,Telemetry.indexFile,Http:JSONEncode(index))
return true
end
function Telemetry.context(style,dist,hp)
local d=dist<3.2 and 'touch' or dist<7 and 'close' or dist<18 and 'mid' or 'far'
local h=hp<10 and 'low' or hp<16 and 'wounded' or 'healthy'
local crowd=Telemetry.nearby5>=2 and 'crowd' or 'solo'
local web=Controller.state and Controller.state.inWeb and 'web' or 'free'
local risk=Telemetry.terrainRisk>=2 and 'edge' or 'floor'
return table.concat({style or 'unknown',d,h,crowd,web,risk},'|')
end
function Telemetry.contextArm(key,plan)
local bag=Telemetry.patterns[key]
if not bag then
bag={n=0,arms={},updated=os.time(),style=string.match(key,'^[^|]+')}
Telemetry.patterns[key]=bag
end
local arm=bag.arms[plan]
if not arm then arm={n=0,ema=0,deal=0,take=0,deaths=0};bag.arms[plan]=arm end
return bag,arm
end
function Telemetry.finishPlan(isDeath)
local p=Telemetry.planned
if not p then return end
local elapsed=math.max(.1,os.clock()-p.t)
local reward=math.clamp((p.deal*1.6-p.take*1.85)/math.max(.8,elapsed),-5,5)
if p.webFail then reward-=1.0 end
if p.badPearl then reward-=1.7 end
if isDeath then reward-=5 end
local bag,arm=Telemetry.contextArm(p.key,p.plan)
arm.n=math.min(30000,(arm.n or 0)+1)
arm.ema=(arm.ema or 0)*.82+reward*.18
arm.deal=(arm.deal or 0)+p.deal
arm.take=(arm.take or 0)+p.take
if isDeath then arm.deaths=(arm.deaths or 0)+1 end
bag.n=(bag.n or 0)+1
bag.updated=os.time()
Brain.dirty=true
Telemetry.event('learn',{key=p.key,plan=p.plan,score=Telemetry.q(reward),dmg=Telemetry.q(p.deal),hurt=Telemetry.q(p.take),death=isDeath and 1 or 0})
Telemetry.planned=nil
end
function Telemetry.planScores(style,dist,hp)
local key=Telemetry.context(style,dist,hp)
if Telemetry.planned and (Telemetry.planned.key~=key or os.clock()-Telemetry.planned.t>1.3) then
Telemetry.finishPlan(false)
end
local bag=Telemetry.patterns[key]
local out={pressure=0,guard=0,flank=0,space=0}
if bag and bag.arms then
for plan,arm in pairs(bag.arms) do
if out[plan]~=nil then
local n=arm.n or 0
out[plan]=math.clamp((arm.ema or 0)*math.min(1,n/3)*.5,-1.7,1.7)
end
end
end
return out,key
end
function Telemetry.openPlan(style,plan,key)
if not options.learn then return end
if Telemetry.planned and Telemetry.planned.key==key and Telemetry.planned.plan==plan then return end
Telemetry.finishPlan(false)
Telemetry.planned={t=os.clock(),style=style,key=key,plan=plan,deal=0,take=0,webFail=false,badPearl=false}
Telemetry.event('decision',{key=key,plan=plan,style=style,nav=string.sub(navMode,1,44)})
end
function Telemetry.onHit(victim,damage)
local p=Telemetry.planned
if p then p.deal+=math.max(0,tonumber(damage) or 0) end
Telemetry.event('server_hit',{victim=tostring(victim),dmg=Telemetry.q(tonumber(damage) or 0),plan=Brain.plan})
end
function Telemetry.onHurt(attacker,damage)
local p=Telemetry.planned
if p then p.take+=math.max(0,tonumber(damage) or 0) end
Telemetry.event('damage_taken',{attacker=tostring(attacker or ''),dmg=Telemetry.q(damage),plan=Brain.plan})
end
function Telemetry.resolvePearl(died,state)
local p=Telemetry.pearl
if not p then return end
local now=os.clock()
local here=state and state.pos or (Controller.state and Controller.state.pos)
if here and not p.moved and (here-p.from).Magnitude>6.1 then
p.moved=true
p.landing=here
p.landedAt=now
Telemetry.event('pearl_displacement',{kind=p.kind,from=Telemetry.vec(p.from,10),actual=Telemetry.vec(here,10),
error=p.expected and Telemetry.q((p.expected-here).Magnitude) or nil})
end
local elapsed=now-p.t
if not died and (not p.moved and elapsed<3.8 or p.moved and now-p.landedAt<.75) then return end
local risky=false
if p.moved and here then
local floor=World.blockRay(here+Vector3.new(0,.3,0),Vector3.new(0,-1,0),5.1,{'Solid'})
risky=not floor or floor.normal.Y<.65 or
(state and state.inWeb==true) or (here.Y<-38)
end
local failed=died or (not p.moved) or risky
