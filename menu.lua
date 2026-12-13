local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local StarterGui = game:GetService("StarterGui")
local CoreGui = game:GetService("CoreGui")

local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

-- Cấu hình hệ thống key & liên kết
local SECRET_KEY = "TAMDZ_12H_SECRET_2026"
local VIP_KEY = "TamdzHub-Key-Premium"
local PORTAL_URL = "https://paneltamdzhub.netlify.app/"
local SCRIPT_URL = "https://raw.githubusercontent.com/Tamdz-2011/Heavy-weight-fishing-Upd/refs/heads/main/Heavyweigh%20Fishing.lua"
local SAVE_FILE = "TamdzHub_KeyCache.txt"
local KEY_DURATION_SEC = 12 * 3600

local MAX_ATTEMPTS = 3
local attempts = 0

local function getGuiRoot()
	local ok, root = pcall(function()
		return CoreGui
	end)
	return (ok and root) and root or PlayerGui
end

local function trimText(str)
	return (tostring(str or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

-- Phép nhân 32-bit chính xác, tránh tràn số float64 trong Luau
local function mul32(a, b)
	local aLow = bit32.band(a, 0xFFFF)
	local aHigh = bit32.rshift(a, 16)
	local bLow = bit32.band(b, 0xFFFF)
	local bHigh = bit32.rshift(b, 16)
	local low = aLow * bLow
	local mid = aHigh * bLow + aLow * bHigh
	return bit32.band(low + bit32.lshift(bit32.band(mid, 0xFFFF), 16), 0xFFFFFFFF)
end

-- Thuật toán ký FNV-1a khớp với phía web
local function signString(input)
	local h1 = 0x811c9dc5
	local h2 = 0x01000193
	local combined = tostring(input) .. "|" .. SECRET_KEY

	for i = 1, #combined do
		local byteVal = string.byte(combined, i)
		h1 = bit32.bxor(h1, byteVal)
		h1 = mul32(h1, 0x01000193)
		h2 = bit32.band(mul32(h2, 31) + byteVal + i, 0xFFFFFFFF)
	end

	return string.upper(string.format("%08X%08X", h1, h2))
end

-- Lưu & đọc key đã xác thực để đồng bộ xuyên suốt phiên và lần vào lại
local function saveKey(key)
	local clean = trimText(key)
	pcall(function()
		local env = getgenv and getgenv() or _G
		env.TamdzHubVerifiedKey = clean
	end)
	pcall(function()
		if writefile then
			writefile(SAVE_FILE, clean)
		end
	end)
end

local function clearSavedKey()
	pcall(function()
		local env = getgenv and getgenv() or _G
		env.TamdzHubVerifiedKey = nil
	end)
	pcall(function()
		if delfile and isfile and isfile(SAVE_FILE) then
			delfile(SAVE_FILE)
		elseif writefile then
			writefile(SAVE_FILE, "")
		end
	end)
end

local function loadSavedKey()
	local env = getgenv and getgenv() or _G
	if env and type(env.TamdzHubVerifiedKey) == "string" and trimText(env.TamdzHubVerifiedKey) ~= "" then
		return trimText(env.TamdzHubVerifiedKey)
	end

	local ok, data = pcall(function()
		if isfile and readfile and isfile(SAVE_FILE) then
			return readfile(SAVE_FILE)
		end
		return ""
	end)

	if ok and type(data) == "string" then
		return trimText(data)
	end
	return ""
end

-- Kiểm tra tính hợp lệ của key -> trả về (ok, message, expireTimestamp, isVip)
local function checkKey(rawKey)
	local key = trimText(rawKey)
	if key == "" then
		return false, "Bạn chưa nhập Key!", nil, false
	end

	if key == VIP_KEY then
		return true, "Xác thực Key VIP thành công!", nil, true
	end

	local expHex, randHex, sigHex = string.match(key, "^Tamdz%-([0-9A-Fa-f]+)%-([0-9A-Fa-f]+)%-([0-9A-Fa-f]+)$")
	if not expHex or not randHex or not sigHex then
		return false, "Key sai định dạng TamdzHub!", nil, false
	end

	if #sigHex ~= 8 then
		return false, "Chữ ký Key phải đủ 8 ký tự!", nil, false
	end

	local expTimestamp = tonumber(expHex, 16)
	if not expTimestamp then
		return false, "Thời hạn Key không hợp lệ!", nil, false
	end

	local nowTimestamp = os.time()
	if nowTimestamp > expTimestamp then
		return false, "Key đã hết hạn 12H! Hãy lấy Key mới.", nil, false
	end

	local payload = string.upper(expHex) .. "-" .. string.upper(randHex)
	local expectedSig = string.sub(signString(payload), 1, 8)
	if string.upper(sigHex) ~= expectedSig then
		return false, "Key không đúng hoặc chữ ký bị sửa!", nil, false
	end

	local remain = expTimestamp - nowTimestamp
	local hours = math.floor(remain / 3600)
	local mins = math.floor((remain % 3600) / 60)
	return true, string.format("Key hợp lệ! Còn %d giờ %d phút.", hours, mins), expTimestamp, false
end

local function formatHMS(sec)
	local s = math.max(0, math.floor(sec))
	local h = math.floor(s / 3600)
	local m = math.floor((s % 3600) / 60)
	local r = s % 60
	return string.format("%02d:%02d:%02d", h, m, r)
end

-- Thanh đếm ngược thời gian sử dụng Key ở góc trên giữa
local function startTopKeyTimerBar(expireTimestamp, isVip)
	local root = getGuiRoot()
	local oldBar = root:FindFirstChild("TamdzHubTopTimerGui")
	if oldBar then
		oldBar:Destroy()
	end

	local timerGui = Instance.new("ScreenGui")
	timerGui.Name = "TamdzHubTopTimerGui"
	timerGui.ResetOnSpawn = false
	timerGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	timerGui.Parent = root

	local barFrame = Instance.new("Frame")
	barFrame.Size = UDim2.new(0, 210, 0, 34)
	barFrame.Position = UDim2.new(0.5, -105, 0, 36)
	barFrame.BackgroundColor3 = Color3.fromRGB(16, 16, 25)
	barFrame.BackgroundTransparency = 0.1
	barFrame.BorderSizePixel = 0
	barFrame.Active = true
	barFrame.Draggable = true
	barFrame.Parent = timerGui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = barFrame

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(168, 85, 247)
	stroke.Thickness = 1.2
	stroke.Parent = barFrame

	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, -12, 1, -6)
	label.Position = UDim2.new(0, 6, 0, 2)
	label.BackgroundTransparency = 1
	label.TextColor3 = Color3.fromRGB(244, 244, 245)
	label.Font = Enum.Font.GothamBold
	label.TextSize = 11
	label.Text = isVip and "KEY VIP: VĨNH VIỄN" or "KEY CÒN: --:--:--"
	label.Parent = barFrame

	local track = Instance.new("Frame")
	track.Size = UDim2.new(1, -14, 0, 4)
	track.Position = UDim2.new(0, 7, 1, -7)
	track.BackgroundColor3 = Color3.fromRGB(39, 39, 56)
	track.BorderSizePixel = 0
	track.Parent = barFrame

	local trackCorner = Instance.new("UICorner")
	trackCorner.CornerRadius = UDim.new(1, 0)
	trackCorner.Parent = track

	local fill = Instance.new("Frame")
	fill.Size = UDim2.new(1, 0, 1, 0)
	fill.BackgroundColor3 = Color3.fromRGB(168, 85, 247)
	fill.BorderSizePixel = 0
	fill.Parent = track

	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(1, 0)
	fillCorner.Parent = fill

	if isVip then
		fill.BackgroundColor3 = Color3.fromRGB(34, 197, 94)
		return
	end

	task.spawn(function()
		while timerGui.Parent do
			local remain = (expireTimestamp or 0) - os.time()
			if remain <= 0 then
				label.Text = "KEY ĐÃ HẾT HẠN (00:00:00)"
				label.TextColor3 = Color3.fromRGB(248, 113, 113)
				fill.Size = UDim2.new(0, 0, 1, 0)
				fill.BackgroundColor3 = Color3.fromRGB(239, 68, 68)
				clearSavedKey()
				break
			end

			local ratio = math.clamp(remain / KEY_DURATION_SEC, 0, 1)
			label.Text = "KEY CÒN: " .. formatHMS(remain)
			fill.Size = UDim2.new(ratio, 0, 1, 0)

			if ratio > 0.35 then
				fill.BackgroundColor3 = Color3.fromRGB(168, 85, 247)
				label.TextColor3 = Color3.fromRGB(244, 244, 245)
			elseif ratio > 0.12 then
				fill.BackgroundColor3 = Color3.fromRGB(250, 204, 21)
				label.TextColor3 = Color3.fromRGB(254, 240, 138)
			else
				fill.BackgroundColor3 = Color3.fromRGB(239, 68, 68)
				label.TextColor3 = Color3.fromRGB(252, 165, 165)
			end

			task.wait(1)
		end
	end)
end

-- Thông báo góc dưới bên trái
local function showBottomLeftNotice(titleText, bodyText, duration)
	local holdTime = duration or 3.5
	local root = getGuiRoot()

	pcall(function()
		StarterGui:SetCore("SendNotification", {
			Title = titleText,
			Text = bodyText,
			Duration = holdTime,
		})
	end)

	local oldToast = root:FindFirstChild("TamdzHubBottomLeftToast")
	if oldToast then
		oldToast:Destroy()
	end

	local toastGui = Instance.new("ScreenGui")
	toastGui.Name = "TamdzHubBottomLeftToast"
	toastGui.ResetOnSpawn = false
	toastGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	toastGui.Parent = root

	local card = Instance.new("Frame")
	card.Size = UDim2.new(0, 290, 0, 68)
	card.Position = UDim2.new(0, -310, 1, -86)
	card.BackgroundColor3 = Color3.fromRGB(16, 16, 25)
	card.BorderSizePixel = 0
	card.Parent = toastGui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = card

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(168, 85, 247)
	stroke.Thickness = 1.5
	stroke.Parent = card

	local accent = Instance.new("Frame")
	accent.Size = UDim2.new(0, 4, 1, -14)
	accent.Position = UDim2.new(0, 8, 0, 7)
	accent.BackgroundColor3 = Color3.fromRGB(34, 197, 94)
	accent.BorderSizePixel = 0
	accent.Parent = card

	local accentCorner = Instance.new("UICorner")
	accentCorner.CornerRadius = UDim.new(1, 0)
	accentCorner.Parent = accent

	local lblTitle = Instance.new("TextLabel")
	lblTitle.Size = UDim2.new(1, -26, 0, 22)
	lblTitle.Position = UDim2.new(0, 20, 0, 8)
	lblTitle.BackgroundTransparency = 1
	lblTitle.Text = titleText
	lblTitle.TextColor3 = Color3.fromRGB(244, 244, 245)
	lblTitle.Font = Enum.Font.GothamBold
	lblTitle.TextSize = 13
	lblTitle.TextXAlignment = Enum.TextXAlignment.Left
	lblTitle.Parent = card

	local lblBody = Instance.new("TextLabel")
	lblBody.Size = UDim2.new(1, -26, 0, 28)
	lblBody.Position = UDim2.new(0, 20, 0, 30)
	lblBody.BackgroundTransparency = 1
	lblBody.Text = bodyText
	lblBody.TextColor3 = Color3.fromRGB(180, 250, 205)
	lblBody.Font = Enum.Font.Gotham
	lblBody.TextSize = 11
	lblBody.TextXAlignment = Enum.TextXAlignment.Left
	lblBody.TextWrapped = true
	lblBody.Parent = card

	TweenService:Create(card, TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = UDim2.new(0, 16, 1, -86)
	}):Play()

	task.delay(holdTime, function()
		if toastGui and toastGui.Parent then
			local outTween = TweenService:Create(card, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				Position = UDim2.new(0, -310, 1, -86)
			})
			outTween:Play()
			outTween.Completed:Connect(function()
				if toastGui and toastGui.Parent then
					toastGui:Destroy()
				end
			end)
		end
	end)
end

local function launchMainScript(expireTimestamp, isVip)
	startTopKeyTimerBar(expireTimestamp, isVip)
	showBottomLeftNotice("TAMDZ HUB • XÁC THỰC THÀNH CÔNG", "Đang khởi chạy Heavyweigh Fishing...", 3.5)
	local ok, err = pcall(function()
		loadstring(game:HttpGet(SCRIPT_URL))()
	end)
	if not ok then
		showBottomLeftNotice("TAMDZ HUB • LỖI TẢI SCRIPT", tostring(err), 4.5)
		warn("[TamdzHub] Không tải được script chính: " .. tostring(err))
	end
end

-- Nếu đã có key hợp lệ lưu sẵn thì bật thanh đếm trên, báo góc dưới trái và tự mở script chính luôn
local savedKey = loadSavedKey()
if savedKey ~= "" then
	local validSaved, _, savedExp, savedIsVip = checkKey(savedKey)
	if validSaved then
		launchMainScript(savedExp, savedIsVip)
		return
	else
		clearSavedKey()
		savedKey = ""
	end
end

-- Dọn UI cũ nếu có
local rootGui = getGuiRoot()
local existingGui = rootGui:FindFirstChild("TamdzHubKeyUI")
if existingGui then
	existingGui:Destroy()
end

-- Tạo giao diện nhập Key
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "TamdzHubKeyUI"
screenGui.ResetOnSpawn = false
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.Parent = rootGui

local frame = Instance.new("Frame")
frame.Size = UDim2.new(0, 340, 0, 232)
frame.Position = UDim2.new(0.5, -170, 0.5, -116)
frame.BackgroundColor3 = Color3.fromRGB(15, 15, 22)
frame.BorderSizePixel = 0
frame.Active = true
frame.Draggable = true
frame.Parent = screenGui

local frameCorner = Instance.new("UICorner")
frameCorner.CornerRadius = UDim.new(0, 12)
frameCorner.Parent = frame

local frameStroke = Instance.new("UIStroke")
frameStroke.Color = Color3.fromRGB(168, 85, 247)
frameStroke.Thickness = 1.5
frameStroke.Parent = frame

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -24, 0, 30)
title.Position = UDim2.new(0, 12, 0, 10)
title.BackgroundTransparency = 1
title.Text = "TAMDZ HUB • NHẬN & XÁC THỰC KEY"
title.TextColor3 = Color3.fromRGB(244, 244, 245)
title.Font = Enum.Font.GothamBold
title.TextSize = 14
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = frame

local inputBox = Instance.new("TextBox")
inputBox.Size = UDim2.new(1, -24, 0, 40)
inputBox.Position = UDim2.new(0, 12, 0, 48)
inputBox.BackgroundColor3 = Color3.fromRGB(26, 26, 38)
inputBox.TextColor3 = Color3.fromRGB(255, 255, 255)
inputBox.PlaceholderText = "Dán Key Tamdz-... hoặc Key VIP vào đây"
inputBox.PlaceholderColor3 = Color3.fromRGB(140, 140, 165)
inputBox.Text = savedKey
inputBox.ClearTextOnFocus = false
inputBox.Font = Enum.Font.Code
inputBox.TextSize = 13
inputBox.Parent = frame

local inputCorner = Instance.new("UICorner")
inputCorner.CornerRadius = UDim.new(0, 8)
inputCorner.Parent = inputBox

local statusLabel = Instance.new("TextLabel")
statusLabel.Size = UDim2.new(1, -24, 0, 30)
statusLabel.Position = UDim2.new(0, 12, 0, 96)
statusLabel.BackgroundTransparency = 1
statusLabel.Text = "Dán Key rồi bấm XÁC NHẬN, hoặc bấm LẤY KEY để copy link."
statusLabel.TextColor3 = Color3.fromRGB(161, 161, 170)
statusLabel.Font = Enum.Font.Gotham
statusLabel.TextSize = 12
statusLabel.TextWrapped = true
statusLabel.Parent = frame

local verifyBtn = Instance.new("TextButton")
verifyBtn.Size = UDim2.new(0.5, -16, 0, 38)
verifyBtn.Position = UDim2.new(0, 12, 0, 136)
verifyBtn.BackgroundColor3 = Color3.fromRGB(124, 58, 237)
verifyBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
verifyBtn.Text = "XÁC NHẬN KEY"
verifyBtn.Font = Enum.Font.GothamBold
verifyBtn.TextSize = 13
verifyBtn.Parent = frame

local verifyCorner = Instance.new("UICorner")
verifyCorner.CornerRadius = UDim.new(0, 8)
verifyCorner.Parent = verifyBtn

local getKeyBtn = Instance.new("TextButton")
getKeyBtn.Size = UDim2.new(0.5, -16, 0, 38)
getKeyBtn.Position = UDim2.new(0.5, 4, 0, 136)
getKeyBtn.BackgroundColor3 = Color3.fromRGB(34, 197, 94)
getKeyBtn.TextColor3 = Color3.fromRGB(5, 17, 9)
getKeyBtn.Text = "LẤY KEY"
getKeyBtn.Font = Enum.Font.GothamBold
getKeyBtn.TextSize = 13
getKeyBtn.Parent = frame

local getKeyCorner = Instance.new("UICorner")
getKeyCorner.CornerRadius = UDim.new(0, 8)
getKeyCorner.Parent = getKeyBtn

local footer = Instance.new("TextLabel")
footer.Size = UDim2.new(1, -24, 0, 22)
footer.Position = UDim2.new(0, 12, 0, 188)
footer.BackgroundTransparency = 1
footer.Text = "Sai quá 3 lần sẽ tự động ngắt kết nối"
footer.TextColor3 = Color3.fromRGB(113, 113, 122)
footer.Font = Enum.Font.Gotham
footer.TextSize = 11
footer.Parent = frame

getKeyBtn.MouseButton1Click:Connect(function()
	local copied = false
	pcall(function()
		if setclipboard then
			setclipboard(PORTAL_URL)
			copied = true
		end
	end)
	statusLabel.TextColor3 = Color3.fromRGB(74, 222, 128)
	statusLabel.Text = copied and ("Đã copy link: " .. PORTAL_URL) or ("Link lấy key: " .. PORTAL_URL)
end)

verifyBtn.MouseButton1Click:Connect(function()
	local ok, message, expTs, isVip = checkKey(inputBox.Text)
	if ok then
		saveKey(inputBox.Text)
		statusLabel.TextColor3 = Color3.fromRGB(74, 222, 128)
		statusLabel.Text = message
		if screenGui and screenGui.Parent then
			screenGui:Destroy()
		end
		task.spawn(function()
			launchMainScript(expTs, isVip)
		end)
	else
		attempts += 1
		local remainAttempts = MAX_ATTEMPTS - attempts
		statusLabel.TextColor3 = Color3.fromRGB(248, 113, 113)
		if remainAttempts > 0 then
			statusLabel.Text = string.format("%s (Còn %d lần thử)", message, remainAttempts)
			local shake = TweenService:Create(frame, TweenInfo.new(0.06), {
				Position = UDim2.new(0.5, -162, 0.5, -116)
			})
			shake:Play()
			shake.Completed:Connect(function()
				TweenService:Create(frame, TweenInfo.new(0.06), {
					Position = UDim2.new(0.5, -170, 0.5, -116)
				}):Play()
			end)
		else
			statusLabel.Text = "Nhập sai quá 3 lần! Đang ngắt kết nối..."
			task.delay(0.6, function()
				LocalPlayer:Kick("[TamdzHub] Bạn đã nhập sai Key quá 3 lần.")
			end)
		end
	end
end)
