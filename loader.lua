-- Unstable SMP Hunter — плавная загрузка из 40 частей
-- Каждая часть тянется отдельно, между частями идёт yield, поэтому движок не зависает.

local BASE = "https://raw.githubusercontent.com/dimokayt-ai/UnstableSMPHunter-40parts/main/parts/"
local COUNT = 40

local gui, fill, text
pcall(function()
	local Players = game:GetService("Players")
	local pg = Players.LocalPlayer:WaitForChild("PlayerGui", 5)
	gui = Instance.new("ScreenGui")
	gui.Name = "USMPH_LoadProgress"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.Parent = pg

	local box = Instance.new("Frame", gui)
	box.Size = UDim2.fromOffset(300, 56)
	box.Position = UDim2.fromScale(0.5, 0.5)
	box.AnchorPoint = Vector2.new(0.5, 0.5)
	box.BackgroundColor3 = Color3.fromRGB(18, 20, 26)
	box.BorderSizePixel = 0
	Instance.new("UICorner", box).CornerRadius = UDim.new(0, 8)

	text = Instance.new("TextLabel", box)
	text.Size = UDim2.new(1, 0, 0.55, 0)
	text.BackgroundTransparency = 1
	text.Text = "Загрузка 0 / 40"
	text.TextColor3 = Color3.fromRGB(235, 235, 235)
	text.Font = Enum.Font.Gotham
	text.TextSize = 14

	local track = Instance.new("Frame", box)
	track.Size = UDim2.new(1, -24, 0, 6)
	track.Position = UDim2.new(0, 12, 0.68, 0)
	track.BackgroundColor3 = Color3.fromRGB(45, 48, 58)
	track.BorderSizePixel = 0
	Instance.new("UICorner", track).CornerRadius = UDim.new(0, 3)

	fill = Instance.new("Frame", track)
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = Color3.fromRGB(55, 204, 114)
	fill.BorderSizePixel = 0
	Instance.new("UICorner", fill).CornerRadius = UDim.new(0, 3)
end)

local buf = table.create(COUNT)
for i = 1, COUNT do
	local name = string.format("part%02d.lua", i)
	local ok, src = pcall(game.HttpGet, game, BASE .. name)
	if not ok or type(src) ~= "string" or #src == 0 then
		if gui then gui:Destroy() end
		error(("[USMPH] часть %d/%d не загружена: %s"):format(i, COUNT, tostring(src)), 0)
	end
	buf[i] = src
	pcall(function()
		text.Text = ("Загрузка %d / %d"):format(i, COUNT)
		fill.Size = UDim2.fromScale(i / COUNT, 1)
	end)
	task.wait(0.04) -- плавность: отдаём кадр после каждой части
end

local code = table.concat(buf)
task.wait(0.1)
if gui then gui:Destroy() end

local fn, err = loadstring(code)
if not fn then error("[USMPH] ошибка компиляции: " .. tostring(err), 0) end
return fn()
