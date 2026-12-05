-- Unstable SMP Hunter — 40-part loader v3: экранная диагностика, ничего не скрывается
local BASE = "https://raw.githubusercontent.com/dimokayt-ai/UnstableSMPHunter-40parts/main/parts/"
local COUNT = 40
local LOG = {}
local function log(s)
	s = tostring(s)
	LOG[#LOG + 1] = s
	pcall(print, "[USMPH] " .. s)
	pcall(function()
		if writefile then writefile("usmph_log.txt", table.concat(LOG, "\n")) end
	end)
end

local gui, label
pcall(function()
	local pg = game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui", 5)
	gui = Instance.new("ScreenGui", pg)
	gui.Name = "USMPH_DIAG"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	local box = Instance.new("Frame", gui)
	box.Size = UDim2.fromOffset(460, 96)
	box.Position = UDim2.fromScale(0.5, 0.1)
	box.AnchorPoint = Vector2.new(0.5, 0)
	box.BackgroundColor3 = Color3.fromRGB(10, 10, 14)
	box.BorderSizePixel = 0
	Instance.new("UICorner", box).CornerRadius = UDim.new(0, 6)
	label = Instance.new("TextLabel", box)
	label.Size = UDim2.new(1, -16, 1, -16)
	label.Position = UDim2.fromOffset(8, 8)
	label.BackgroundTransparency = 1
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Top
	label.TextWrapped = true
	label.Font = Enum.Font.Code
	label.TextSize = 13
	label.TextColor3 = Color3.fromRGB(0, 255, 140)
	label.Text = "СТАРТ ЗАГРУЗЧИКА"
end)

local function say(s)
	log(s)
	pcall(function() if label then label.Text = s end end)
end

local ok, err = pcall(function()
	say("Шаг 1: запросы к GitHub")
	local buf = table.create(COUNT)
	for i = 1, COUNT do
		local good, src = pcall(game.HttpGet, game, BASE .. string.format("part%02d.lua", i))
		if not good or type(src) ~= "string" or #src == 0 then
			error(("часть %d: %s"):format(i, tostring(src)))
		end
		buf[i] = src
		say(("часть %d/%d (%d б)"):format(i, COUNT, #src))
		task.wait(0.03)
	end
	local code = table.concat(buf)
	say("Шаг 2: компиляция " .. #code .. " б")
	local fn, cerr = loadstring(code)
	if not fn then error("loadstring: " .. tostring(cerr)) end
	say("Шаг 3: запуск")
	local ok2, rerr = pcall(fn)
	if not ok2 then error("run: " .. tostring(rerr)) end
	say("ГОТОВО: скрипт запущен")
end)

if not ok then
	say("ОШИБКА: " .. tostring(err))
end
return ok
