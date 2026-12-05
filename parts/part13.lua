local path={}
while finish and finish.parent and #path<75 do
table.insert(path,1,Vector3.new(finish.x,finish.y,finish.z))
finish=finish.parent
end
data.route=path
data.index=1
extra.diagStats.pathPlans+=1
if #path>0 then
diag('routeReady',string.format('A* waypoints %d, expanded %d, reached=%s',#path,data.visited,tostring(data.reached)),1)
else
diag('routeFail',string.format('No viable detour (%d nodes)',data.visited),4)
end
end
if data.route and #data.route>0 then
while data.index<=#data.route and (s.pos-data.route[data.index]).Magnitude<1.35 do
data.index+=1
end
local point=data.route[data.index]
if point then
local direction=horizontal(point-s.pos)
if direction.Magnitude>.01 then
local blocked=clearDistance(s.pos+Vector3.new(0,.9,0),direction,1.8)
if blocked<.9 and data.done then
extra.route=nil
extra.lastRouteStart=now-1
diag('routeStale','Path blocked by newly placed block; recalculating',4)
return nil
end
return point
end
else
extra.route=nil
end
end
return nil
end

local function chooseTarget(now)
local s=Controller.state
if not s then return nil end
local ok,ts=pcall(World.targets)
if not ok or type(ts)~='table' then return nil end
local best,bestScore
local locked=nil
if options.intercept and lockedTargetId and now-lastTeleportChase<3.6 then
for _,q in ipairs(ts) do
if q.id==lockedTargetId and (q.feet-s.pos).Magnitude<120 then locked=q;break end
end
end
for _,v in ipairs(ts) do sampleVelocity(v,now) end
if options.rage and Controller.state and Controller.state.gliding and extra.maceAI.flightTargetId then
for _,foe in ipairs(ts) do
if foe.id==extra.maceAI.flightTargetId and refreshTargetInfo(foe) and
(foe.feet-s.pos).Magnitude<70 then return foe end
end
end
for _,v in ipairs(ts) do
if v.id~=player:GetAttribute('EntityId') and (skippedTargets[v.id] or 0)<now then
local d=(v.feet-s.pos).Magnitude
if d>.1 and d<200 then
local eye=Controller.eye()
local visible=eye and los(v,eye,at(v),true)
local elevated=math.max(0,math.abs(v.feet.Y-s.pos.Y)-2)
local score=d+(visible and 0 or 12)+elevated*5
local hp=tonumber(v.model:GetAttribute('Health')) or 20
score=score-math.clamp(20-hp,0,15)*.15
if target and target.id==v.id then score=score-5 end
if extra.route and extra.route.targetId==v.id and now-extra.route.started<7 then
score=score-16 -- complete a planned detour instead of re-targeting every 150ms
end
if extra.trapVictimId==v.id and now-extra.trapVictimSince<5.5 and
(v.feet-s.pos).Magnitude<10 and extra.Physics.webAt(v.feet+Vector3.new(0,.45,0)) then
score=score-160
end
if locked and locked.id==v.id then score=score-95 end
if locked and locked.id~=v.id and d<4.8 then score=score-35 end
if d<5 then score=score-32 end
if d<2.5 then score=score-20 end
if recentAttackerId==v.id and now-lastHurtAt<4 and d<19 then
score=score-48
end
if not bestScore or score<bestScore then best,bestScore=v,score end
end
end
end
return best
end

local ARROW_V,ARROW_DRAG,ARROW_G = 3, .99, .05
local function flight(n)
local f=(1-ARROW_DRAG^n)/(1-ARROW_DRAG)
local drop=ARROW_G*ARROW_DRAG/(1-ARROW_DRAG)*(n-f)
return f,drop
end
local function arrowArc(eye,point,velocity)
local n=math.clamp((point-eye).Magnitude/ARROW_V,1,90)
local launch, future
for _=1,4 do
future = point+velocity*(n*.05)
local d = future-eye
local function requiredPower(ticks)
local f,drop=flight(ticks)
return math.sqrt(d.X*d.X+d.Z*d.Z+(d.Y+drop)^2)/math.max(.01,f)
end
local lo,hi=1,95
if requiredPower(hi)>ARROW_V then
local found=false
for tt=2,95,2 do
if requiredPower(tt)<=ARROW_V then hi=tt;lo=math.max(1,tt-2);found=true;break end
end
if not found then return nil end
else
hi=95
end
if requiredPower(lo)<ARROW_V then lo=1 end
for _=1,18 do
local mid=(lo+hi)*.5
if requiredPower(mid)>ARROW_V then lo=mid else hi=mid end
end
n=hi
local f,drop=flight(n)
local vec=Vector3.new(d.X/f,(d.Y+drop)/f,d.Z/f)
if vec.Magnitude<1e-4 then return nil end
launch=vec.Unit
end
return launch,n,future
end
local function arcUnblocked(eye,dir,n)
if not dir or not n then return false end
local prev=eye
local step=math.max(2,math.floor(n/12))
for k=step,math.ceil(n),step do
local f,drop=flight(math.min(n,k))
local pos=eye+dir*(ARROW_V*f)-Vector3.new(0,drop,0)
if not los(nil,prev,pos,true) then return false end
prev=pos
end
local f,drop=flight(n)
local dest=eye+dir*(ARROW_V*f)-Vector3.new(0,drop,0)
return los(nil,prev,dest,true)
end
local function bowAim(t)
local eye=Controller.eye()
if not eye then return nil end
local velocity=options.predict and sampleVelocity(t,os.clock()) or Vector3.zero
local dir,ticks=arrowArc(eye,at(t,math.min(t.height*.74,1.4)),velocity)
if not dir then return nil end
return dir,ticks,arcUnblocked(eye,dir,ticks)
end
local PEARL_SPEED,PEARL_G,PEARL_DRAG=1.5,.03,.99
local function pearlFlight(ticks)
local mult=(1-PEARL_DRAG^ticks)/(1-PEARL_DRAG)
return mult, PEARL_G*PEARL_DRAG/(1-PEARL_DRAG)*(ticks-mult)
end
local function pearlTrajectory(start,finish,velocity)
local flightTicks=math.clamp((finish-start).Magnitude/PEARL_SPEED,2,65)
local dir
for _=1,4 do
local predicted=finish+velocity*(flightTicks*.05)
local d=predicted-start
local function power(n)
local f,drop=pearlFlight(n)
return math.sqrt(d.X*d.X+d.Z*d.Z+(d.Y+drop)^2)/math.max(f,.01)
end
local lo,hi=1,80
local found=false
for i=2,80 do
if power(i)<=PEARL_SPEED then hi=i;lo=i-1;found=true;break end
end
if not found then return nil end
for _=1,12 do
local mid=(lo+hi)*.5
