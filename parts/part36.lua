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
cam.CameraType=Enum.CameraType.Scriptable
cam.CFrame=CFrame.lookAt(f.position,f.position+direction)
end)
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
local live=(text:find('Цель:') or text:find('Статус:') or text:find('Игроки:'))~=nil
local l=Instance.new(live and 'TextButton' or 'TextLabel')
if live then l.AutoButtonColor=false;l.Active=false;l.Selectable=false end
l.BackgroundTransparency=1
l.Text=text
l.TextSize=size
l.Font=Enum.Font.GothamMedium
l.TextColor3=color or Color3.fromRGB(225,231,238)
l.TextXAlignment=Enum.TextXAlignment.Left
l.Parent=parentObj
return l
end
local title=Instance.new('Frame',main)
title.Size=UDim2.new(1,0,0,37)
title.BackgroundColor3=Color3.fromRGB(34,38,46)
title.BorderSizePixel=0
Instance.new('UICorner',title).CornerRadius=UDim.new(0,9)
local headline=label(title,'  ADAPTIVE PVP HUNTER',12,Color3.new(1,1,1))
headline.Size=UDim2.new(1,-36,1,0)
local close=Instance.new('TextButton',title)
close.Size=UDim2.fromOffset(33,34)
close.Position=UDim2.new(1,-35,0,1)
close.Text='×'
close.TextSize=22
close.Font=Enum.Font.GothamBold
close.TextColor3=Color3.fromRGB(255,112,112)
close.BackgroundTransparency=1
statusBar=Instance.new('Frame',main)
statusBar.Size=UDim2.new(1,-16,0,4)
statusBar.Position=UDim2.fromOffset(8,40)
statusBar.BorderSizePixel=0
statusBar.BackgroundColor3=Color3.fromRGB(55,204,114)
Instance.new('UICorner',statusBar).CornerRadius=UDim.new(1,0)
summary=label(main,'Цель: поиск...',11)
summary.Position=UDim2.fromOffset(10,49)
summary.Size=UDim2.new(1,-20,0,19)
detail=label(main,'Статус: инициализация',10,Color3.fromRGB(162,180,200))
detail.Position=UDim2.fromOffset(10,68)
detail.Size=UDim2.new(1,-20,0,19)
local enemiesHP=label(main,'Игроки: загрузка HP...',10,Color3.fromRGB(217,232,244))
enemiesHP.Position=UDim2.fromOffset(10,87)
enemiesHP.Size=UDim2.new(1,-18,0,35)
enemiesHP.TextYAlignment=Enum.TextYAlignment.Top
enemiesHP.TextWrapped=false
local scroll=Instance.new('ScrollingFrame',main)
scroll.Size=UDim2.new(1,-16,0,251)
scroll.Position=UDim2.fromOffset(8,126)
scroll.BackgroundTransparency=1
scroll.BorderSizePixel=0
scroll.ScrollBarThickness=3
scroll.ScrollBarImageColor3=Color3.fromRGB(112,134,149)
scroll.AutomaticCanvasSize=Enum.AutomaticSize.Y
scroll.CanvasSize=UDim2.new()
local layout=Instance.new('UIListLayout',scroll)
layout.Padding=UDim.new(0,4)
layout.SortOrder=Enum.SortOrder.LayoutOrder
local entries={
{'hunt','Full Auto PvP'},
{'respawn','Auto Respawn | снова в бой'},
{'smooth','Fast Smooth Cam'},
{'hpview','Player HP | над головами'},
{'shield','Smart Shield | защита'},
{'totem','Totem Saver | вторая жизнь'},
{'predict','Bow Prediction | упреждение'},
{'path','Pathfinder | обход стен'},
{'crit','Fast Continuous Crits | быстрые криты'},
{'maceai','MACE AI | ветер + элитры + молот'},
{'macefocus','MACE ONLY | основной молот'},
{'rage','RAGE | давление + анти-молот'},
{'webs','Web Pearl | выход из паутины'},
{'pit','Pit Rescue | выход из ям'},
{'food','Auto Food | голод'},
{'restock','Auto Restock | пополнение'},
{'buffs','Auto Buffs | зелья без врагов'},
{'smashguard','Mace Counter | предикт молота'},
{'axebreak','Axe Shield Break | сбивает щит'},
{'elytra','Elytra Intercept | уклонение'},
