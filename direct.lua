-- Прямая загрузка целого файла (215 КБ) через request с экранной диагностикой
local URL = "https://raw.githubusercontent.com/dimokayt-ai/UnstableSMPHunter-40parts/main/clean.lua"
local gui, label
pcall(function()
	local pg = game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui", 5)
	gui = Instance.new("ScreenGui", pg)
	gui.Name = "USMPH_DIRECT"
	gui.ResetOnSpawn = false
	local box = Instance.new("Frame", gui)
	box.Size = UDim2.fromOffset(500, 110)
	box.Position = UDim2.fromScale(0.5, 0.15)
	box.BackgroundColor3 = Color3.fromRGB(10, 10, 14)
	label = Instance.new("TextLabel", box)
	label.Size = UDim2.new(1, -12, 1, -12)
	label.Position = UDim2.fromOffset(6, 6)
	label.BackgroundTransparency = 1
	label.TextColor3 = Color3.fromRGB(0, 255, 140)
	label.Font = Enum.Font.Code
	label.TextSize = 13
	label.TextWrapped = true
	label.Text = "DIRECT: старт"
end)
local function say(s) pcall(function() if label then label.Text = s end end) end
local ok, err = pcall(function()
	say("DIRECT: запрос")
	local rq = (syn and syn.request) or request or http_request or (http and http.request)
	if not rq then error("нет request") end
	local r = rq({ Url = URL, Method = "GET" })
	if not r then error("request вернул nil") end
	local body = r.Body
	if type(body) ~= "string" or #body < 100 then error("тело пустое: " .. tostring(r.StatusCode)) end
	say("DIRECT: " .. #body .. " б, компиляция")
	local fn, cerr = loadstring(body)
	if not fn then error("loadstring: " .. tostring(cerr)) end
	say("DIRECT: запуск")
	local a, b = pcall(fn)
	if not a then error("run: " .. tostring(b)) end
	say("DIRECT: ГОТОВО")
end)
if not ok then say("DIRECT ОШИБКА: " .. tostring(err)) end
