extra.diagStats.webEscapes+=1
diag('webEnter','Entered cobweb at '..tostring(state.pos),0)
extra.lastLogTimes.webEnter=os.clock()
elseif state and not state.inWeb then
extra.lastLogTimes.webEnter=nil
end
end
local function protectedAfterTick(...)
if not running then return end
local ok,err=pcall(afterTick,...)
if not ok then diag('learnRecover','Learning tick recovered: '..tostring(err),3) end
end
table.insert(Controller.onTick,protectedAfterTick)
connect(Run.Heartbeat,function(dt)
if not running then return end
observeLife('Heartbeat')
autoRespawnTick()
tokens=math.min(1,tokens+math.min(dt,.15)*400)
turnCamera(dt)
if options.hunt then inventoryWork() end
if options.learn and os.clock()-Brain.lastSave>8 then Brain.save(false) end
if options.learn and #Telemetry.buffer>=200 and os.clock()-Telemetry.lastFlush>15 then Telemetry.flush(false) end
end)
connect(player.Idled,function()
pcall(function() VirtualUser:CaptureController();VirtualUser:ClickButton2(Vector2.zero) end)
end)

extra.originalTakeLook=Input.takeLook
Input.takeLook=function(...)
if running and extra.freecam.active then
pcall(extra.originalTakeLook,...)
return Vector2.zero
end
return extra.originalTakeLook(...)
end
extra.refreshObserverGlow=function()
local f=extra.freecam
local char=player.Character
if not f.active or not char then return end
if f.glow and f.glow.Adornee==char and f.glow.Parent then return end
if f.glow then pcall(function()f.glow:Destroy()end) end
local gl=Instance.new('Highlight')
gl.Name='HunterSpectatorYellow'
gl.Adornee=char
gl.FillColor=Color3.fromRGB(255,221,0)
gl.OutlineColor=Color3.fromRGB(255,231,45)
gl.FillTransparency=.55
gl.OutlineTransparency=0
gl.DepthMode=Enum.HighlightDepthMode.AlwaysOnTop
gl.Parent=char
f.glow=gl
end
extra.toggleFreecam=function()
local f=extra.freecam
f.active=not f.active
f.dragging=f.active -- capture mouse on entry; movement rotates without RMB
f.held={}
if f.active then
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
