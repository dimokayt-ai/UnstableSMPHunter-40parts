        f.oldMouseFree=Input.mouseFree
        f.oldMouseBehavior=UIS.MouseBehavior
        f.oldMouseIconEnabled=UIS.MouseIconEnabled
        local cam=workspace.CurrentCamera
        f.position=cam.CFrame.Position -- independent absolute world position (studs)
        local dir=cam.CFrame.LookVector
        f.yaw=math.atan2(dir.X,dir.Z)
        f.pitch=math.asin(math.clamp(dir.Y,-1,1))
        f.targetYaw,f.targetPitch=f.yaw,f.pitch
        f.velocity=Vector3.zero
        f.oldPerspective=Controller.perspective
        -- Only transient ContextActionService interception; never poison game settings.
        repairObserverBinds()
        if mode then stopUse() end
        Input.releaseAll() -- clears any physical attack/use keys held before K
        extra.observerBlocked=true
        local CAS=game:GetService('ContextActionService')
        local keys={}
        for _,code in ipairs(Enum.KeyCode:GetEnumItems()) do
            if code~=Enum.KeyCode.Unknown and code~=Enum.KeyCode.K then
                keys[#keys+1]=code
            end
        end
        keys[#keys+1]=Enum.UserInputType.MouseButton1
        keys[#keys+1]=Enum.UserInputType.MouseButton2
        keys[#keys+1]=Enum.UserInputType.MouseButton3
        local ok=pcall(function()
            CAS:BindActionAtPriority('HunterFreeCamInputSink',function()
                return Enum.ContextActionResult.Sink
            end,false,30000,table.unpack(keys))
        end)
        f.contextSink=ok
        if f.blockGui then pcall(function() f.blockGui:Destroy() end) end
        f.blockGui=Instance.new('ScreenGui')
        f.blockGui.Name='HunterObserverInputShield'
        f.blockGui.IgnoreGuiInset=true
        f.blockGui.ResetOnSpawn=false
        f.blockGui.DisplayOrder=100000
        f.blockGui.Parent=(gui and gui.Parent) or game:GetService('CoreGui')
        local curtain=Instance.new('TextButton')
        curtain.Name='ObserverInputBlocker'
        curtain.Size=UDim2.fromScale(1,1)
        curtain.BackgroundTransparency=1
        curtain.BorderSizePixel=0
        curtain.Text=''
        curtain.AutoButtonColor=false
        curtain.Active=true
        curtain.Modal=false
        curtain.Parent=f.blockGui
        extra.refreshObserverGlow()
        -- Game hides the local player in first-person; third-person reveals rig.
        Controller.perspective=1
        Input.mouseFree=true
        UIS.MouseBehavior=Enum.MouseBehavior.LockCenter
        UIS.MouseIconEnabled=false
        diag('freecam','K FreeCam: move mouse to look, no RMB required',0)
    else
        Controller.perspective=f.oldPerspective or 0
        pcall(function() game:GetService('ContextActionService'):UnbindAction('HunterFreeCamInputSink') end)
        f.contextSink=nil
        extra.observerBlocked=false
        if f.blockGui then pcall(function()f.blockGui:Destroy()end);f.blockGui=nil end
        if f.glow then pcall(function()f.glow:Destroy()end);f.glow=nil end
        f.velocity=Vector3.zero
        Input.mouseFree=f.oldMouseFree
        UIS.MouseBehavior=f.oldMouseBehavior or Enum.MouseBehavior.Default
        UIS.MouseIconEnabled=f.oldMouseIconEnabled~=false
        diag('freecam','K FreeCam disabled, native camera restored',0)
    end
    return f.active
end
connect(UIS.InputBegan,function(k,processed)
    if not running then return end
    if k.KeyCode==Enum.KeyCode.K and not UIS:GetFocusedTextBox() then
        extra.toggleFreecam()
        return
    end
    local f=extra.freecam
    if not f.active or UIS:GetFocusedTextBox() then return end
    f.held[k.KeyCode]=true
end)
connect(UIS.InputEnded,function(k)
    if not running then return end
    local f=extra.freecam
    f.held[k.KeyCode]=nil
end)
connect(UIS.InputChanged,function(k)
    if not running or not extra.freecam.active then return end
    local f=extra.freecam
    if k.UserInputType==Enum.UserInputType.MouseMovement then
        f.targetYaw=f.targetYaw-k.Delta.X*f.lookSensitivity
        f.targetPitch=math.clamp(f.targetPitch-k.Delta.Y*f.lookSensitivity,-1.52,1.52)
    elseif k.UserInputType==Enum.UserInputType.MouseWheel then
        f.speed=math.clamp(f.speed*math.exp(k.Position.Z*.21),5,350)
    end
end)
Run:BindToRenderStep('UnstableHunterSpectator',Enum.RenderPriority.Camera.Value+40,function(dt)
    if not running or not extra.freecam.active then return end
    local f=extra.freecam
    local cam=workspace.CurrentCamera
    if not cam or not f.position then return end
    Input.mouseFree=true
    UIS.MouseBehavior=Enum.MouseBehavior.LockCenter
    UIS.MouseIconEnabled=false
    Controller.perspective=1
    extra.refreshObserverGlow()
    local dtSafe=math.min(.07,math.max(0,dt))
    local blend=1-math.exp(-dtSafe*18)
    f.yaw+=deltaYaw(f.yaw,f.targetYaw)*blend
    f.pitch+=(f.targetPitch-f.pitch)*blend
    local cp,sp=math.cos(f.pitch),math.sin(f.pitch)
    local direction=Vector3.new(math.sin(f.yaw)*cp,sp,math.cos(f.yaw)*cp)
    -- For LookVector pointing -Z, right MUST be +X, not -X.
    local right=Vector3.new(-math.cos(f.yaw),0,math.sin(f.yaw))
    local keys=f.held
    local move=Vector3.zero
    if keys[Enum.KeyCode.W] then move+=direction end
    if keys[Enum.KeyCode.S] then move-=direction end
    if keys[Enum.KeyCode.A] then move-=right end
    if keys[Enum.KeyCode.D] then move+=right end
    if keys[Enum.KeyCode.E] or keys[Enum.KeyCode.Space] then move+=Vector3.yAxis end
    if keys[Enum.KeyCode.Q] then move-=Vector3.yAxis end
    local requested=Vector3.zero
    if move.Magnitude>.1 then
        local speed=f.speed*(keys[Enum.KeyCode.LeftShift] and 3 or (keys[Enum.KeyCode.LeftControl] and .25 or 1))
        requested=move.Unit*speed
    end
    f.velocity=f.velocity:Lerp(requested,1-math.exp(-dtSafe*9))
    f.position+=f.velocity*dtSafe
    -- No follows, tethering, max distance or collision checks: REAL FreeCam.
    cam.CameraType=Enum.CameraType.Scriptable
    cam.CFrame=CFrame.lookAt(f.position,f.position+direction)
end)
-- Compact, draggable GUI with a scrollable feature list.
local parent=game:GetService('CoreGui')
if type(gethui)=='function' then
    local ok,p=pcall(gethui)
    if ok and p then parent=p end
end
gui=Instance.new('ScreenGui')
gui.Name='UnstableSMPHunterGUI'
gui.ResetOnSpawn=false
gui.IgnoreGuiInset=true
gui.DisplayOrder=990
gui.Parent=parent
main=Instance.new('Frame')
main.Size=UDim2.fromOffset(264,493)
main.Position=UDim2.new(0,18,0,100)
main.BackgroundColor3=Color3.fromRGB(21,23,29)
main.BorderSizePixel=0
main.Active=true
main.Parent=gui
Instance.new('UICorner',main).CornerRadius=UDim.new(0,9)
local outline=Instance.new('UIStroke',main)
outline.Color=Color3.fromRGB(69,75,85)
outline.Thickness=1
local function label(parentObj,text,size,color)
    -- CoreGui TextLabel writes may be denied in certain Roblox callbacks;
    -- use a non-interactive TextButton for dynamic text fields.
    local live=(text:find('Цель:') or text:find('Статус:') or text:find('Игроки:'))~=nil
    local l=Instance.new(live and 'TextButton' or 'TextLabel')
    if live then l.AutoButtonColor=false;l.Active=false;l.Selectable=false end
