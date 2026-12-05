if power(mid)>PEARL_SPEED then lo=mid else hi=mid end
end
flightTicks=hi
local f,drop=pearlFlight(flightTicks)
local aim=Vector3.new(d.X/f,(d.Y+drop)/f,d.Z/f)
if aim.Magnitude<.01 then return nil end
dir=aim.Unit
end
return dir,flightTicks
end
local function pearlHighArc(start,finish)
local d=finish-start
local candidate=nil
local previous=nil
for ticks=2,85 do
local f,drop=pearlFlight(ticks)
local speed=(Vector3.new(d.X,d.Y+drop,d.Z)).Magnitude/math.max(.01,f)
if previous and previous.speed<=PEARL_SPEED and speed>PEARL_SPEED then
local lo,hi=ticks-1,ticks
for _=1,12 do
local mid=(hi+lo)/2
local a,b=pearlFlight(mid)
local required=Vector3.new(d.X,d.Y+b,d.Z).Magnitude/math.max(.01,a)
if required<=PEARL_SPEED then lo=mid else hi=mid end
end
local ff,gg=pearlFlight(lo)
local aim=Vector3.new(d.X/ff,(d.Y+gg)/ff,d.Z/ff)
if aim.Magnitude>.01 then candidate={dir=aim.Unit,ticks=lo} end
break
end
previous={speed=speed}
end
return candidate and candidate.dir or nil,candidate and candidate.ticks or nil
end
local function pearlPathClear(start,dir,n)
if not dir or not n or n>70 then return false end
local prev=start
local segments=math.max(8,math.ceil(n/2.5))
for i=1,segments do
local ticks=n*i/segments
local f,drop=pearlFlight(ticks)
local point=start+dir*(PEARL_SPEED*f)-Vector3.new(0,drop,0)
if not los(nil,prev,point,true) then return false end
prev=point
end
return true
end
local function pearlLandingSafe(dest)
if not dest then return false end
local recent=extra.pearlSafetyCache
if recent and os.clock()-recent.t<.28 and (recent.pos-dest).Magnitude<1.1 then
return recent.ok
end
local safe=0
for _,off in ipairs({Vector3.zero,Vector3.new(.75,0,0),Vector3.new(-.75,0,0),
Vector3.new(0,0,.75),Vector3.new(0,0,-.75)})do
local probe=dest+off
local floor=World.blockRay(probe+Vector3.new(0,.2,0),Vector3.new(0,-1,0),3.7,{'Solid'})
if floor and floor.normal.Y>.65 and floor.pos.Y>dest.Y-3.7 and
not extra.Physics.webAt(probe) and not extra.Physics.webAt(probe+Vector3.new(0,1,0)) then
safe+=1
end
end
local learnedRisk=Brain.data.pearlMemory
local required=learnedRisk and (learnedRisk.bad or 0)>=2 and 5 or 4
local valid=safe>=required and
not World.blockRay(dest+Vector3.new(0,.4,0),Vector3.new(0,1,0),1.45,{'Solid'})
extra.pearlSafetyCache={t=os.clock(),pos=dest,ok=valid}
if not valid and extra.telemetryEvent then
extra.telemetryEvent('unsafe_pearl_blocked',{landing=Telemetry.vec(dest,10),safeCorners=safe})
end
return valid
end
local function chasePearl(t,now)
local eye=Controller.eye()
if not eye or not refreshTargetInfo(t) then return nil end
local dest=at(t,math.min(t.height*.58,1.3))
if not pearlLandingSafe(dest) then return nil end
local vel=options.intercept and sampleVelocity(t,now) or Vector3.zero
if vel.Magnitude>11 then vel=vel.Unit*11 end
if not los(nil,eye,dest,true) then return nil end
local dir,n=pearlTrajectory(eye,dest,vel)
if not dir or not pearlPathClear(eye,dir,n) then return nil end
return dir,n
end
local lastEscapeScan,cachedEscapeDir=-1000,nil
local function escapePearl(t,now)
if now-lastEscapeScan<.24 then return cachedEscapeDir end
lastEscapeScan=now
cachedEscapeDir=nil
local state=Controller.state
if not state then return nil end
local eye=Controller.eye()
if not eye then return nil end
local away=t and horizontal(state.pos-t.feet) or -horizontal(realLook())
if away.Magnitude<.1 then away=Vector3.new(0,0,-1) end
local people=World.targets()
local bestDir,bestScore=nil,-math.huge
for _,deg in ipairs({0,22,-22,45,-45,70,-70,95,-95}) do
local a=math.rad(deg)
local d=Vector3.new(away.X*math.cos(a)-away.Z*math.sin(a),0,
away.X*math.sin(a)+away.Z*math.cos(a))
local point=state.pos+d*math.clamp(19+math.abs(deg)*.025,19,23)
local floorHit=World.blockRay(point+Vector3.new(0,10,0),Vector3.new(0,-1,0),24,{'Solid'})
if floorHit then
local dest=floorHit.pos+Vector3.new(0,1.7,0)
local clearHead=not World.blockRay(dest,Vector3.new(0,1,0),1.3,{'Solid'})
if clearHead and pearlLandingSafe(dest) and math.abs(dest.Y-state.pos.Y)<7 and los(nil,eye,dest,true) then
local dir,n=pearlTrajectory(eye,dest,Vector3.zero)
if dir and pearlPathClear(eye,dir,n) then
local enemyMin=math.huge
for _,other in ipairs(people) do
enemyMin=math.min(enemyMin,(other.feet-dest).Magnitude)
end
local free=clearDistance(dest,d,3.6)
local score=math.min(enemyMin,25)*3+free+away:Dot(d)*3-math.abs(dest.Y-state.pos.Y)*2
if enemyMin>7 and score>bestScore then bestDir,bestScore=dir,score end
end
end
end
end
cachedEscapeDir=bestDir
return bestDir
end

local function discAim(t)
local aim=at(t)
if options.predict then
local v=sampleVelocity(t,os.clock())
local flightT=math.clamp((aim-Controller.eye()).Magnitude/(1.6*20),0,.95)
aim=aim+v*flightT
end
return aimTo(aim)
end

local function turnCamera(dt)
if not running or not options.hunt or not desiredLook or not alive() then return end
local aim=desiredLook
local gliding=Controller.state and Controller.state.gliding and options.maceai
if gliding then
local pilot=extra.maceAI.flightLook
if pilot and pilot.Magnitude>.1 then
aim=pilot
else
local ahead=horizontal(realLook())
if ahead.Magnitude<.01 then ahead=Vector3.new(0,0,-1) end
aim=(ahead+Vector3.new(0,.17,0)).Unit
end
extra.rage.flightLockFrames+=1
end
if target and target.model and target.model.Parent and Controller.state and not preciseAim and
(target.feet-Controller.state.pos).Magnitude<6.5 and
