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
    -- Created in the injected executor thread, not from Heartbeat's lower identity.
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
