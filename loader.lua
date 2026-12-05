-- Unstable SMP Hunter — загрузчик v5: сначала request/syn.request, потом HttpGet
local BASE = "https://raw.githubusercontent.com/dimokayt-ai/UnstableSMPHunter-40parts/main/parts/"
local function fetch(url)
	local rq = (syn and syn.request) or request or http_request or (http and http.request)
	if rq then
		local r = rq({ Url = url, Method = "GET" })
		if r and type(r.Body) == "string" and #r.Body > 0 then return r.Body end
	end
	return game:HttpGet(url)
end

local gui, label
pcall(function()
	local pg = game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui", 5)
	gui = Instance.new("ScreenGui", pg)
	gui.Name = "USMPH_DIAG"
	gui.ResetOnSpawn = false
	local box = Instance.new("Frame", gui)
	box.Size = UDim2.fromOffset(440, 80)
	box.Position = UDim2.fromScale(0.5, 0.1)
	box.BackgroundColor3 = Color3.fromRGB(10, 10, 14)
	label = Instance.new("TextLabel", box)
	label.Size = UDim2.new(1, -10, 1, -10)
	label.Position = UDim2.fromOffset(5, 5)
	label.BackgroundTransparency = 1
	label.TextColor3 = Color3.fromRGB(0, 255, 140)
	label.Font = Enum.Font.Code
	label.TextSize = 13
	label.TextWrapped = true
	label.Text = "СТАРТ"
end)
local function say(s) pcall(function() if label then label.Text = s end end) end

local ok, err = pcall(function()
	local buf = {}
	for i = 1, 40 do
		local good, src = pcall(fetch, BASE .. string.format("part%02d.lua", i))
		if not good or type(src) ~= "string" or #src == 0 then error("часть " .. i .. ": " .. tostring(src)) end
		buf[i] = src
		say("часть " .. i .. "/40")
		wait(0.03)
	end
	local code = table.concat(buf)
	say("компиляция " .. #code .. " б")
	local fn, cerr = loadstring(code)
	if not fn then error("loadstring: " .. tostring(cerr)) end
	say("запуск")
	local a, b = pcall(fn)
	if not a then error("run: " .. tostring(b)) end
	say("ГОТОВО")
end)
if not ok then say("ОШИБКА: " .. tostring(err)) end
