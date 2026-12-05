lastFile=Telemetry.prefix..string.format('%06d',Telemetry.seq)..'.json',
index=Telemetry.indexFile,session=Telemetry.session}
end
extra.telemetryFlush=Telemetry.flush
extra.telemetryScores=Telemetry.planScores
extra.telemetryOpenPlan=Telemetry.openPlan
extra.telemetryOnHit=Telemetry.onHit
extra.telemetryOnHurt=Telemetry.onHurt
extra.telemetryDeath=Telemetry.death
extra.telemetryMistakes=Telemetry.mistakes

local function los(t,origin,dest,web)
local vec = dest-origin
if vec.Magnitude < .1 then return true end
local hit = World.blockRay(origin,vec.Unit,vec.Magnitude,web and {'Solid','Webs'} or {'Solid'})
return not hit or hit.dist >= vec.Magnitude-.3
end
local function clearDistance(origin,dir,range)
local hit=World.blockRay(origin,dir,range,{'Solid','Webs'})
return hit and math.max(0,hit.dist) or range
end
extra.webAvoidPoint=function(pos,includeMemory)
if not pos then return false end
for _,height in ipairs({.24,.65,1.08,1.48}) do
if extra.Physics.webAt(pos+Vector3.new(0,height,0)) then return true end
end
if includeMemory~=false then
local now=os.clock()
for i=#extra.webHazards,1,-1 do
local area=extra.webHazards[i]
if now>area.expire then
table.remove(extra.webHazards,i)
elseif math.abs(area.pos.Y-pos.Y)<2.1 and
Vector3.new(area.pos.X-pos.X,0,area.pos.Z-pos.Z).Magnitude<area.radius then
return true
end
end
end
return false
end
extra.webLineBlocked=function(from,to,maxRange)
local delta=Vector3.new(to.X-from.X,0,to.Z-from.Z)
if delta.Magnitude<.1 then return false end
local distance=math.min(delta.Magnitude,maxRange or 5)
for r=.55,distance,.5 do
if extra.webAvoidPoint(from+delta.Unit*r) then return true end
end
return false
end
extra.markWebHazard=function(pos,ttl,radius)
if not pos then return end
extra.webHazards[#extra.webHazards+1]={pos=pos,expire=os.clock()+(ttl or 28),radius=radius or 2.5}
if #extra.webHazards>12 then table.remove(extra.webHazards,1) end
end

extra.routeStep=function(from,t,now,force)
local s=Controller.state
if not s or not options.path or not t then return nil end
local data=extra.route
local horizontalDist=Vector3.new(t.feet.X-s.pos.X,0,t.feet.Z-s.pos.Z).Magnitude
if not force and los(t,Controller.eye(),at(t),true) and not extra.webLineBlocked(s.pos,t.feet,5) then
extra.route=nil
return nil
end
if data and (data.targetId~=t.id or (data.goalPos-t.feet).Magnitude>4.8 or
now-data.started>9 or (data.route and data.index>#data.route)) then
extra.route=nil;data=nil
end
if not data then
if now-extra.lastRouteStart<1.3 or (t.feet-s.pos).Magnitude<3.2 then return nil end
extra.lastRouteStart=now
local step=1.6
local cx=math.floor(s.pos.X/step+.5)
local cz=math.floor(s.pos.Z/step+.5)
local start={gx=cx,gz=cz,x=s.pos.X,y=s.pos.Y,z=s.pos.Z,g=0,
f=(t.feet-s.pos).Magnitude*1.25,key=cx..':'..cz}
local walkGoal=t.feet
local flat=horizontal(walkGoal-s.pos)
if flat.Magnitude>26 then walkGoal=s.pos+flat.Unit*25 end
data={targetId=t.id,goalPos=t.feet,goal=walkGoal,step=step,root=s.pos,
open={start},nodes={[start.key]=start},closed={},route=nil,index=1,
started=now,visited=0,best=start,bestH=math.huge,done=false,lastFrame=-1000}
extra.route=data
diag('routeSearch','Planning a path around occlusion ('..math.floor((t.feet-s.pos).Magnitude)..' blocks)',5)
end
if not data.done and Controller.tickCount-data.lastFrame>=2 then
data.lastFrame=Controller.tickCount
for rep=1,8 do
if #data.open==0 or data.visited>430 then data.done=true;break end
local atIndex=1
for i=2,#data.open do
if data.open[i].f<data.open[atIndex].f then atIndex=i end
end
local node=table.remove(data.open,atIndex)
if not data.closed[node.key] then
data.closed[node.key]=true
data.visited+=1
local d=(Vector3.new(node.x,0,node.z)-Vector3.new(data.goal.X,0,data.goal.Z)).Magnitude
local height=math.abs(node.y-data.goal.Y)
local h=d+height*3
if h<data.bestH then data.best=node;data.bestH=h end
local targetReached=d<2.5 and height<2.1
local aimFrom=Vector3.new(node.x,node.y+1.2,node.z)
if targetReached and los(t,aimFrom,at(t),true) then
data.best=node
data.done=true
data.reached=true
break
end
for _,offset in ipairs({{1,0},{-1,0},{0,1},{0,-1},{1,1},{1,-1},{-1,1},{-1,-1}}) do
local ix,iz=node.gx+offset[1],node.gz+offset[2]
local key=ix..':'..iz
if not data.closed[key] and math.abs(ix*data.step-data.root.X)<27 and math.abs(iz*data.step-data.root.Z)<27 then
local x,z=ix*data.step,iz*data.step
local floor=World.blockRay(Vector3.new(x,node.y+2.0,z),Vector3.new(0,-1,0),4.8,{'Solid'})
if floor and floor.normal.Y>.6 then
local yy=floor.pos.Y
if yy-node.y<1.1 and yy-node.y>-1.7 and
not extra.webAvoidPoint(Vector3.new(x,yy,z)) then
local v=Vector3.new(x-node.x,0,z-node.z)
local dstep=v.Magnitude
local blocked=false
if dstep>.05 then
for _,elevation in ipairs({.6,1.42}) do
local start=Vector3.new(node.x,math.max(node.y,yy)+elevation,node.z)
local hit=World.blockRay(start,v.Unit,dstep+.16,{'Solid','Webs'})
if hit and hit.dist<dstep-.2 then blocked=true;break end
end
end
if not blocked then
local g=node.g+dstep+(yy>node.y and (yy-node.y)*2 or 0)
local old=data.nodes[key]
if not old or g<old.g then
local candidate={gx=ix,gz=iz,x=x,y=yy,z=z,key=key,g=g,parent=node}
local hh=(Vector3.new(x,0,z)-Vector3.new(data.goal.X,0,data.goal.Z)).Magnitude+math.abs(yy-data.goal.Y)*3
candidate.f=g+hh*1.25
data.nodes[key]=candidate
data.open[#data.open+1]=candidate
end
end
end
end
end
end
end
end
end
if data.done and not data.route then
local finish=data.best
