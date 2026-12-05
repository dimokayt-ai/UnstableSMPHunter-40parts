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
    -- Planning is amortized: no multi-thousand-ray freeze on a single frame.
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
    -- Sample every visible player; target teleports must be detected BEFORE retargeting.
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
