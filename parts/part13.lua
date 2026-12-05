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
                -- A close aggressor overrides a distant preferred target instantly.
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

-- Live-tested bow projectile speed ~55-60 blocks/s. Vanilla-style ballistics:
-- ~3 blocks/tick, 0.99 drag, 0.05 gravity/tick.
-- Solve the LOW arc by iterating flight time AND the target's future position.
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
            -- Find the first reachable low-angle crossing.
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
-- Vanilla-like ender pearl physics: 1.5 blocks/tick, drag 0.99, gravity 0.03.
-- Reject shots if ANY segment meets a wall, even when the destination is visible.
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
