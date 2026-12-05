{'practice','Practice Calibration | учится на манекене'},
{'learn','BATTLE BRAIN | учится на PvP-смертях'},
{'tntguard','TNT Defense | щит и отход'},
{'intercept','Pearl Intercept | за целью'},
{'panicpearl','Panic Pearl | экстренный отход'},
{'bow','Bow Sniper'},
{'disc','Disc Aimbot'},
{'pearl','Pearl Rush'},
{'lunge','Lunge III Rush'},
{'gapple','Auto Gapples'},
{'antikb','Anti Knockback'}
}
for i,entry in ipairs(entries) do
local key,desc=entry[1],entry[2]
local button=Instance.new('TextButton',scroll)
button.Name=key
button.LayoutOrder=i
button.Size=UDim2.new(1,-5,0,29)
button.BackgroundColor3=Color3.fromRGB(41,45,54)
button.BorderSizePixel=0
button.Font=Enum.Font.GothamMedium
button.TextSize=11
button.TextXAlignment=Enum.TextXAlignment.Left
button.TextTransparency=0
button.ZIndex=3
button.Text='  '..desc..(options[key] and '   [ON]' or '   [OFF]')
button.TextColor3=options[key] and Color3.fromRGB(169,255,186) or Color3.fromRGB(207,212,217)
Instance.new('UICorner',button).CornerRadius=UDim.new(0,5)
uiRows[key]={button=button,desc=desc}
connect(button.MouseButton1Click,function()
options[key]=not options[key]
button.Text='  '..desc..(options[key] and '   [ON]' or '   [OFF]')
button.TextColor3=options[key] and Color3.fromRGB(169,255,186) or Color3.fromRGB(207,212,217)
if key=='hunt' and not options.hunt then
target=nil
for k in pairs(wants) do wants[k]=false end
desiredLook=nil
if mode then stopUse() end
end
save()
end)
end
local footer=label(main,'Log →',10,Color3.fromRGB(125,137,148))
footer.Position=UDim2.fromOffset(10,380)
footer.Size=UDim2.new(1,-20,0,17)
local copyReport=Instance.new('TextButton',main)
copyReport.Name='CopyCombatReport'
copyReport.Position=UDim2.fromOffset(142,381)
copyReport.Size=UDim2.fromOffset(107,22)
copyReport.Text='Copy battle log'
copyReport.TextColor3=Color3.fromRGB(213,234,249)
copyReport.BackgroundColor3=Color3.fromRGB(49,66,80)
copyReport.Font=Enum.Font.GothamMedium
copyReport.TextSize=10
copyReport.ZIndex=3
Instance.new('UICorner',copyReport).CornerRadius=UDim.new(0,4)

local camInstructions=label(main,'K: FreeCam | mouse look (no RMB) | WASD QE | wheel speed',9,Color3.fromRGB(136,173,198))
camInstructions.Position=UDim2.fromOffset(10,407)
camInstructions.Size=UDim2.new(1,-18,0,15)
local brainStatus=label(main,'BRAIN: loading...',10,Color3.fromRGB(255,221,94))
brainStatus.Position=UDim2.fromOffset(10,432)
brainStatus.Size=UDim2.new(1,-20,0,19)
local copyBrain=Instance.new('TextButton',main)
copyBrain.Name='ExportCombatBrain'
copyBrain.Position=UDim2.fromOffset(10,456)
copyBrain.Size=UDim2.fromOffset(239,24)
copyBrain.Text='Export brain memory JSON'
copyBrain.TextSize=11
copyBrain.Font=Enum.Font.GothamMedium
copyBrain.TextColor3=Color3.fromRGB(255,230,153)
copyBrain.BackgroundColor3=Color3.fromRGB(64,58,41)
Instance.new('UICorner',copyBrain).CornerRadius=UDim.new(0,5)

local healthTags={}
local healthPool={}
local function createHealthTag()
local tag=Instance.new('BillboardGui')
tag.Name='HunterHealth'
tag.ResetOnSpawn=false -- otherwise Roblox deletes all health bars on death
tag.Size=UDim2.fromOffset(126,29)
tag.StudsOffsetWorldSpace=Vector3.new(0,3.7,0)
tag.AlwaysOnTop=true
tag.MaxDistance=420
tag.Enabled=false
tag.Parent=player:WaitForChild('PlayerGui')
local panel=Instance.new('Frame',tag)
panel.Size=UDim2.fromScale(1,1)
panel.BorderSizePixel=0
panel.BackgroundColor3=Color3.fromRGB(14,16,21)
panel.BackgroundTransparency=.15
Instance.new('UICorner',panel).CornerRadius=UDim.new(0,5)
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
