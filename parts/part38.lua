    local name=label(panel,'',10,Color3.new(1,1,1))
    name.TextXAlignment=Enum.TextXAlignment.Center
    name.Size=UDim2.new(1,-3,0,17)
    local track=Instance.new('Frame',panel)
    track.Position=UDim2.fromOffset(5,20)
    track.Size=UDim2.new(1,-10,0,5)
    track.BackgroundColor3=Color3.fromRGB(67,39,42)
    track.BorderSizePixel=0
    local fill=Instance.new('Frame',track)
    fill.Size=UDim2.fromScale(1,1)
    fill.BackgroundColor3=Color3.fromRGB(72,219,119)
    fill.BorderSizePixel=0
    return {gui=tag,name=name,fill=fill,owner=nil}
end
for i=1,24 do healthPool[i]=createHealthTag() end
local function refreshHealthTags()
    if not running or not gui then return end
    local seen={}
    if options.hpview then
        local ok,people=pcall(World.targets)
        if ok and type(people)=='table' then
            for _,t in ipairs(people) do
                if t.model and t.model.Parent and Controller.state and (t.feet-Controller.state.pos).Magnitude<140 then
                    local m=t.model
                    local part=m.PrimaryPart or m:FindFirstChild('HumanoidRootPart') or m:FindFirstChild('Head')
                    if part then
                        seen[m]=true
                        local item=healthTags[m]
                        if not item then
                            for _,candidate in ipairs(healthPool) do
                                if not candidate.owner then
                                    item=candidate
                                    candidate.owner=m
                                    healthTags[m]=item
                                    break
                                end
                            end
                        end
                        if item then
                            local hp=tonumber(m:GetAttribute('Health')) or 0
                            local max=math.max(1,tonumber(m:GetAttribute('MaxHealth')) or 20)
                            local name=tostring(m:GetAttribute('DisplayName') or m.Name)
                            if #name>14 then name=name:sub(1,14) end
                            item.gui.Adornee=part
                            item.gui.Enabled=true
                            item.name.Text=string.format('%s  %.1f/%.0f',name,hp,max)
                            item.fill.Size=UDim2.fromScale(math.clamp(hp/max,0,1),1)
                            item.fill.BackgroundColor3=hp/max>.55 and Color3.fromRGB(70,217,114) or (hp/max>.28 and Color3.fromRGB(247,192,63) or Color3.fromRGB(241,91,84))
                        end
                    end
                end
            end
        end
    end
    for m,entry in pairs(healthTags) do
        if not seen[m] or not options.hpview or not m.Parent then
            entry.gui.Enabled=false
            entry.gui.Adornee=nil
            entry.owner=nil
            healthTags[m]=nil
        end
    end
end
local dragging,startPos,windowPos=false,nil,nil
connect(title.InputBegan,function(input)
    if input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch then
        dragging=true
        startPos=input.Position
        windowPos=main.Position
    end
end)
connect(UIS.InputEnded,function(input)
    if input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch then dragging=false end
end)
connect(UIS.InputChanged,function(input)
    if dragging and (input.UserInputType==Enum.UserInputType.MouseMovement or input.UserInputType==Enum.UserInputType.Touch) then
        local d=input.Position-startPos
        main.Position=UDim2.new(windowPos.X.Scale,windowPos.X.Offset+d.X,windowPos.Y.Scale,windowPos.Y.Offset+d.Y)
    end
end)
local api={}
function api.freecam() return extra.toggleFreecam() end
function api.cameraPosition() return extra.freecam.position end
function api.unload()
    if not running then return end
    Telemetry.finishPlan(false)
    Telemetry.flush(true) -- persist all detailed frames on Unload
    Brain.save(true) -- persist the latest enemy models even on manual Unload
    extra.maceAI.save(true) -- persist adaptive mace route scores
    if mode then stopUse() end
    if extra.freecam.active then pcall(extra.toggleFreecam) end
    pcall(repairObserverBinds)
    if extra.freecam.blockGui then pcall(function()extra.freecam.blockGui:Destroy()end)end
    if extra.freecam.glow then pcall(function()extra.freecam.glow:Destroy()end)end
    pcall(function()Run:UnbindFromRenderStep('UnstableHunterSpectator')end)
    Input.takeLook=extra.originalTakeLook
    pcall(function() Input.setVirtual('attack',false) end)
    extra.trapMining=false
    extra.webMining=false
    pcall(function() Input.setVirtual('use',false) end)
    for _,entry in ipairs(healthPool) do pcall(function() entry.gui:Destroy() end) end
    table.clear(healthTags)
    running=false
    target=nil
    desiredLook=nil
    for k in pairs(wants) do wants[k]=false end
    Input.isDown=originalIsDown
    for i=#Controller.beforeTick,1,-1 do
        if Controller.beforeTick[i]==protectedCombatTick then table.remove(Controller.beforeTick,i) end
    end
    for i=#Controller.onTick,1,-1 do
        if Controller.onTick[i]==protectedAfterTick then table.remove(Controller.onTick,i) end
    end
    for _,con in ipairs(links) do pcall(function() con:Disconnect() end) end
    table.clear(links)
    if gui then pcall(function() gui:Destroy() end) end
    if env[KEY]==api then env[KEY]=nil end
end
function api.status()
    local state=Controller.state
    local now=os.clock()
    local bomb,pos,dist=explosionThreat(now)
    local pearlDir,n=target and chasePearl(target,now)
    return {active=running,hunt=options.hunt,nav=navMode,mode=mode,
        autoRespawn={enabled=options.respawn,attempts=extra.autoRespawn.attempts,
            successes=extra.autoRespawn.successes,waiting=extra.autoRespawn.wasDead,
            error=extra.autoRespawn.lastError},
        critSpeed=extra.critStats,
        rage={enabled=options.rage,closeHits=extra.rage.closePunches,blocked=extra.rage.blockedMelee,
            earlyDodges=extra.rage.earlyDodge,threatReads=extra.rage.defenseReads,flightLockFrames=extra.rage.flightLockFrames},
        maceAI={enabled=options.maceai,phase=extra.maceAI.phase,method=extra.maceAI.method,
            launches=extra.maceAI.launches,windLaunches=extra.maceAI.windLaunches,
            rocketLaunches=extra.maceAI.rocketLaunches,smashes=extra.maceAI.smashes,
            confirmed=extra.maceAI.confirmedSmashes,damage=extra.maceAI.damage,
            misses=extra.maceAI.misses,fallWindows=extra.maceAI.fallWindows,
            reachWindows=extra.maceAI.reachWindows,lowChargeWindows=extra.maceAI.lowChargeWindows,
            arms=extra.maceAI.arms,chain=extra.maceChain,
            variants=extra.maceAI.variants,currentVariant=extra.maceAI.windVariant,
            mobility=extra.mobility,prematureStrikesPrevented=extra.maceAI.prematureStrikesPrevented or 0,
            glideStartedTick=extra.maceAI.glideStartedTick,
            pearlTests=extra.maceAI.pearlTests,
