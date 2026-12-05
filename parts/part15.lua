mode~='heal' and mode~='food' and mode~='bow' and mode~='shield' and mode~='instant' and
not Controller.state.inWeb and not extra.trapMining then
aim=aimTo(at(target)) or aim
end
local yaw=math.atan2(-aim.X,-aim.Z)
local pitch=math.asin(math.clamp(aim.Y,-1,1))
if not options.smooth and not gliding then
Controller.yaw,Controller.pitch=yaw,pitch
return
end
dt=math.clamp(dt,0,.05)
local err=deltaYaw(Controller.yaw,yaw)
local perr=pitch-Controller.pitch
local gain=1-math.exp(-dt*38)
local yawCap=math.rad(gliding and (extra.maceAI.flightAvoiding and 360 or 225) or
(math.abs(err)>math.rad(65) and 1050 or 780))*dt
local pitchCap=math.rad(gliding and (extra.maceAI.flightAvoiding and 300 or 180) or 760)*dt
Controller.yaw=Controller.yaw+math.clamp(err*gain,-yawCap,yawCap)
Controller.pitch=math.clamp(Controller.pitch+math.clamp(perr*gain,-pitchCap,pitchCap),-math.pi/2,math.pi/2)
end

local function steer(moveDir)
local f=horizontal(realLook())
if f.Magnitude<.01 then return end
local r=Vector3.new(-f.Z,0,f.X)
local a=moveDir:Dot(f)
local b=moveDir:Dot(r)
wants.forward=a>.25
wants.back=a<-.45
wants.right=b>.26
wants.left=b<-.26
wants.sprint=wants.forward and not wants.back
end
local function navigate(t,dist,now)
local s=Controller.state
if not s or not options.path then
wants.forward=dist>2.6
wants.sprint=wants.forward
return
end
local to=horizontal(t.feet-s.pos)
if to.Magnitude<.1 then return end
local origin=s.pos+Vector3.new(0,.85,0)
local desired=to
local direct=clearDistance(origin,to,math.min(6,dist))
navMode='direct'
local webField=extra.webLineBlocked(s.pos,t.feet,math.min(5,dist))
local blocked=webField or direct<math.min(4.1,dist-.4)
if blocked or s.hCollide or stuckCount>0 then
navMode='flank'
local tick=Controller.tickCount
if flankHeading and tick<flankUntil then
desired=flankHeading
else
local bestScore=-math.huge
local choice=to
for _,deg in ipairs({0,25,-25,45,-45,70,-70,95,-95,135,-135,175,-175}) do
local theta=math.rad(deg*sideSign)
local d=Vector3.new(to.X*math.cos(theta)-to.Z*math.sin(theta),0,
to.X*math.sin(theta)+to.Z*math.cos(theta))
local free=clearDistance(origin,d,math.min(7,dist))
local head=clearDistance(origin+Vector3.new(0,1.0,0),d,math.min(3.5,dist))
local penalty=extra.webLineBlocked(s.pos,s.pos+d*math.min(dist,4),math.min(dist,4)) and 60 or 0
local score=free*.9+head*.5+d:Dot(to)*1.7-math.abs(deg)*.009-penalty
if deg*sideSign>0 then score=score+.6 end
if score>bestScore then bestScore,choice=score,d end
end
desired=choice
if blocked or s.hCollide then
flankHeading=choice
flankUntil=tick+math.max(10,math.floor(math.min(dist,8)*4))
end
end
else
flankHeading=nil
flankUntil=-1000
end
local pathPoint=extra.routeStep(s.pos,t,now,blocked or s.hCollide or stuckCount>0 or extra.route~=nil)
if pathPoint then
local pathDir=horizontal(pathPoint-s.pos)
if pathDir.Magnitude>.05 then
desired=pathDir
navMode='A* DETOUR / '..tostring(extra.route and extra.route.index or 0)
flankHeading=nil
flankUntil=-1000
end
end
if dist>2.4 then
local vec=horizontal(desired)
if vec.Magnitude>.1 and extra.webLineBlocked(s.pos,s.pos+vec.Unit*1.85,1.85) then
navMode='WEB FIELD: FIND SAFE DETOUR'
wants.forward=false;wants.back=false;wants.left=false;wants.right=false
wants.sprint=false
else
steer(desired)
end
end
if s.inWeb then wants.jump=true;wants.sprint=false;navMode='web escape' end
local low=clearDistance(s.pos+Vector3.new(0,.4,0),desired,1.4)
local high=clearDistance(s.pos+Vector3.new(0,1.6,0),desired,1.4)
if s.onGround and low<1.2 and high>=1.2 then wants.jump=true end
if s.onGround and s.hCollide then wants.jump=true end
local tnow=Controller.tickCount
if not lastMoved then lastMoved={pos=s.pos,tick=tnow} end
if tnow-lastMoved.tick>=22 then
if (s.pos-lastMoved.pos).Magnitude<.65 and dist>4 and (wants.forward or wants.left or wants.right) then
if stuckCount==0 then stuckSince=tnow end
stuckCount=math.min(3,stuckCount+1)
sideSign=-sideSign
flankHeading=nil
flankUntil=-1000
nextUnstick=tnow+25
else
stuckCount=math.max(0,stuckCount-1)
end
lastMoved={pos=s.pos,tick=tnow}
end
if stuckCount>=2 and s.onGround and not s.hCollide then wants.jump=true end
if stuckCount>=3 and tnow-stuckSince>46 then
skippedTargets[t.id]=now+5
target=nil
stuckCount=0
end
end

local function fleeFrom(t,urgent)
local s=Controller.state
if not s then return end
local away=horizontal(s.pos-t.feet)
if away.Magnitude<.01 then away=-horizontal(realLook()) end
local origin=s.pos+Vector3.new(0,.9,0)
local right=Vector3.new(-away.Z,0,away.X)
local optionsDir={away, horizontal(away+right), horizontal(away-right), right, -right}
local best,score=away,-math.huge
for _,v in ipairs(optionsDir) do
local free=clearDistance(origin,v,5)
local value=free*1.5+away:Dot(v)*1.5
if value>score then score,best=value,v end
end
steer(best)
wants.sprint=true
if s.onGround and clearDistance(s.pos+Vector3.new(0,.4,0),best,1.25)<1.1 then wants.jump=true end
if t and t.model and t.model.Parent then
desiredLook=aimTo(at(t)) or desiredLook
elseif not target then
desiredLook=(best+Vector3.new(0,.04,0)).Unit
end
navMode=urgent and 'RETREAT / HEAL' or 'TACTICAL RETREAT'
end

local function pitLanding(now,t)
if now-extra.lastPitScan<.32 then return extra.pitCached end
extra.lastPitScan=now
extra.pitCached=nil
local s=Controller.state
if not s or s.inWeb then return nil end
local eye=Controller.eye()
if not eye then return nil end
