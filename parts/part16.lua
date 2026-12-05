                    diag('pitPearl',string.format('Pearl attempt toward ledge +%.1f at distance %.1f',floor.height,(floor.point-s.pos).Magnitude),0)
                    navMode='PIT: PEARL ASCENT'
                end
            end
            return true
        end
    end
    -- No safe pearl? Back out of the wall instead of jumping into it forever.
    -- Rotate the retreat side periodically so a corner does not lock us in place.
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

-- Web escape uses ONLY legitimate ender pearls. We intentionally allow the
-- first part of a pearl trajectory through the web that already envelops us.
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
        -- The first clean point along each ray is the boundary of THIS web,
        -- not an arbitrary point 12-24 blocks away.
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
        extra.route=nil -- The old path led INTO the web. Discard it.
        extra.lastRouteStart=-1000
        diag('webAvoid','Web entered: discarding unsafe route and memorizing obstacle',1)
    end
    if mode and mode~='instant' then stopUse() end
    navMode='WEB: BACKTRACK / CHECK EXIT'
    wants.jump=false
    wants.sprint=false
    if mode=='instant' then return true end
    local now=os.clock()
    local away=target and horizontal(state.pos-target.feet) or -horizontal(realLook())
    if away.Magnitude>.1 then steer(away) end
    local dir=extra.webEscapeDir(now,target)
    local slot,stack=slotFor(function(it) return it.id=='ender_pearl' end)
    local sameArea=extra.lastWebAnchor and tick-extra.lastWebPearl<330 and
        Vector3.new(state.pos.X-extra.lastWebAnchor.X,0,state.pos.Z-extra.lastWebAnchor.Z).Magnitude<8
    local trappedLongEnough=tick-webSince>=36 -- brush against a web != immediately pearl
    -- If pearls would return us to the same trap, KEEP mining the blocking
    -- web instead of cancelling the mining press every frame.
    local mustMine=sameArea or (trappedLongEnough and not dir) or
        (not slot and not inventorySlot('ender_pearl'))
    if extra.webMining and not mustMine then
        pcall(function()Input.setVirtual('attack',false)end)
        extra.webMining=false
    end
    if dir and slot and options.pearl and trappedLongEnough and not sameArea and
        tick-lastPearl>=28 and tick-extra.lastWebPearl>=28 then
