local targetDir=t and horizontal(t.feet-s.pos) or horizontal(realLook())
if targetDir.Magnitude<.1 then targetDir=Vector3.new(0,0,-1) end
local bestScore=-math.huge
for _,radius in ipairs({3.5,5.5,8,11,14}) do
for i=0,11 do
local phi=i*math.pi/6
local d=Vector3.new(math.cos(phi),0,math.sin(phi))
local guess=s.pos+d*radius
local ray=World.blockRay(guess+Vector3.new(0,10,0),Vector3.new(0,-1,0),18,{'Solid'})
if ray and ray.normal.Y>.6 then
local elevation=ray.pos.Y-s.pos.Y
if elevation>1.45 and elevation<8.2 then
local dest=ray.pos+Vector3.new(0,1.1,0)
local headFree=not World.blockRay(dest+Vector3.new(0,.15,0),Vector3.new(0,1,0),1.5,{'Solid'})
local nearCliff=clearDistance(dest,d,1.2)>1
if headFree and nearCliff then
local dir,n=pearlTrajectory(eye,dest,Vector3.zero)
if not dir or not pearlPathClear(eye,dir,n) then
dir,n=pearlHighArc(eye,dest)
end
if dir and pearlPathClear(eye,dir,n) then
local score=elevation*2.1-radius*.35+d:Dot(targetDir)*2.5
if score>bestScore then
extra.pitCached={dir=dir,n=n,point=dest,height=elevation,score=score}
bestScore=score
end
end
end
end
end
end
end
return extra.pitCached
end
local function pitRescue(t,dist,tick,now)
local s=Controller.state
if not options.pit or not s or s.inWeb or mode then return false end
local higher=t and t.feet.Y-s.pos.Y>2.5
local trapped=(higher and (s.hCollide or stuckCount>=1)) or (stuckCount>=2 and dist>5)
if not trapped and tick>extra.pitUntil then return false end
local floor=pitLanding(now,t)
if floor and options.pearl and tick-lastPearl>32 and tick-extra.lastPitPearl>64 then
local idx,stack=slotFor(function(it) return it.id=='ender_pearl' end)
if idx then
desiredLook=floor.dir
preciseAim=true
wants.sprint=false
navMode='PIT: AIMING SAFE LEDGE'
if equip(idx) and angle(realLook(),floor.dir)<math.rad(6.2) then
if useInstant(stack,floor.dir) then
extra.lastPitPearl=tick
lastPearl=tick
extra.pitUntil=tick+24
extra.pitPending={y=s.pos.Y,tick=tick,height=floor.height}
diag('pitPearl',string.format('Pearl attempt toward ledge +%.1f at distance %.1f',floor.height,(floor.point-s.pos).Magnitude),0)
navMode='PIT: PEARL ASCENT'
end
end
return true
end
end
if trapped and s.hCollide then
local away=t and horizontal(s.pos-t.feet) or -horizontal(realLook())
if away.Magnitude<.1 then away=Vector3.new(0,0,-1) end
local side=Vector3.new(-away.Z,0,away.X)*(tick%44<22 and 1 or -1)
local preferred=horizontal(away*.7+side*.8)
if clearDistance(s.pos+Vector3.new(0,.7,0),preferred,2.7)>1.8 then
steer(preferred)
wants.jump=false
wants.sprint=true
navMode='PIT: BACKTRACK / FIND RAMP'
diag('pitNoPearl','No safe elevated pearl trajectory, moving away from wall',5)
return true
end
end
return false
end

extra.webEscapeDir=function(now,t)
if now-extra.webPearlScan<.22 then return extra.webPearlDirection end
extra.webPearlScan=now
extra.webPearlDirection=nil
extra.webLand=nil
local state=Controller.state
local eye=Controller.eye()
if not state or not eye then return nil end
local base=t and horizontal(state.pos-t.feet) or -horizontal(realLook())
if base.Magnitude<.01 then base=Vector3.new(0,0,-1) end
local best,bestScore=nil,math.huge
local enemies=World.targets()
for _,degrees in ipairs({0,30,-30,60,-60,90,-90,120,-120,150,-150,180}) do
local a=math.rad(degrees)
local d=Vector3.new(base.X*math.cos(a)-base.Z*math.sin(a),0,
base.X*math.sin(a)+base.Z*math.cos(a))
local border=nil
for n=1,34 do
local range=n*.3
local q=state.pos+d*range
if not extra.Physics.webAt(q+Vector3.new(0,.35,0)) and
not extra.Physics.webAt(q+Vector3.new(0,1.1,0)) then
border=range
break
end
end
if border then
for _,extraBlocks in ipairs({1.2,1.8,2.6}) do
local radius=border+extraBlocks
if radius<12 then
local q=state.pos+d*radius
local floor=World.blockRay(q+Vector3.new(0,4,0),Vector3.new(0,-1,0),10,{'Solid'})
if floor and floor.normal.Y>.65 then
local landing=floor.pos+Vector3.new(0,1.02,0)
local level=math.abs(landing.Y-state.pos.Y)
local webFree=not extra.Physics.webAt(landing+Vector3.new(0,.3,0)) and
not extra.Physics.webAt(landing+Vector3.new(0,1.0,0)) and
not extra.Physics.webAt(landing+Vector3.new(0,1.5,0))
if level<2.3 and webFree and
not World.blockRay(landing+Vector3.new(0,.2,0),Vector3.new(0,1,0),1.8,{'Solid'}) then
local dir,n=pearlTrajectory(eye,landing,Vector3.zero)
if dir and n and n<24 then
local clear=true
local prev=eye
for k=1,math.max(6,math.ceil(n*2)) do
local tm=n*k/math.max(6,math.ceil(n*2))
local f,drop=pearlFlight(tm)
local pos=eye+dir*(PEARL_SPEED*f)-Vector3.new(0,drop,0)
local dx=pos-prev
if dx.Magnitude>.05 then
local hit=World.blockRay(prev,dx.Unit,dx.Magnitude,{'Solid'})
if hit and hit.dist<dx.Magnitude-.08 then clear=false;break end
end
prev=pos
end
if clear then
local nearest=math.huge
for _,e in ipairs(enemies) do nearest=math.min(nearest,(e.feet-landing).Magnitude) end
local score=radius+level*2+math.max(0,4-nearest)*5-extraBlocks*.12
if score<bestScore then
best,bestScore=dir,score
extra.webLand=landing
end
end
end
end
end
end
end
end
end
extra.webPearlDirection=best
return best
end
local function webEscape(tick)
local state=Controller.state
if not options.webs or not state or not state.inWeb then
webSince=-1000
if extra.webMining then
pcall(function()Input.setVirtual('attack',false)end)
extra.webMining=false
end
return false
end
if webSince<0 then
webSince=tick
extra.webEntryPos=state.pos
extra.markWebHazard(state.pos,32,1.25)
