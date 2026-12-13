local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local CoreGui = game:GetService("CoreGui")

local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

-- Cấu hình hệ thống key & liên kết
local SECRET_KEY = "TAMDZ_12H_SECRET_2026"
local VIP_KEY = "TamdzHub-Key-Premium"
local PORTAL_URL = "https://paneltamdzhub.netlify.app/"
local SCRIPT_URL = "https://raw.githubusercontent.com/Tamdz-2011/TamdzHub/main/Heavyweigh%20Fishing.lua"
local SAVE_FILE = "TamdzHub_KeyCache.txt"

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

-- Thuật toán ký FNV-1a khớp với phía web
local function signString(input)
	local h1 = 0x811c9dc5
	local h2 = 0x01000193
	local combined = tostring(input) .. "|" .. SECRET_KEY

	for i = 1, #combined do
		local byteVal = string.byte(combined, i)
		h1 = bit32.bxor(h1, byteVal)
		h1 = bit32.band(h1 * 0x01000193, 0xFFFFFFFF)
		h2 = bit32.band((h2 * 31) + byteVal + i, 0xFFFFFFFF)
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

-- Kiểm tra tính hợp lệ của key
local function checkKey(rawKey)
	local key = trimText(rawKey)
	if key == "" then
		return false, "Bạn chưa nhập Key!"
	end

	if key == VIP_KEY then
		return true, "Xác thực Key VIP thành công!"
	end

	local expHex, randHex, sigHex = string.match(key, "^Tamdz%-([0-9A-Fa-f]+)%-([0-9A-Fa-f]+)%-([0-9A-Fa-f]+)$")
	if not expHex or not randHex or not sigHex then
		return false, "Key sai định dạng TamdzHub!"
	end

	if #sigHex ~= 8 then
		return false, "Chữ ký Key phải đủ 8 ký tự!"
	end

	local expTimestamp = tonumber(expHex, 16)
	if not expTimestamp then
		return false, "Thời hạn Key không hợp lệ!"
	end

	local nowTimestamp = os.time()
	if nowTimestamp > expTimestamp then
		return false, "Key đã hết hạn 12H! Hãy lấy Key mới."
	end

	local payload = string.upper(expHex) .. "-" .. string.upper(randHex)
	local expectedSig = string.sub(signString(payload), 1, 8)
	if string.upper(sigHex) ~= expectedSig then
		return false, "Key không đúng hoặc chữ ký bị sửa!"
	end

	local remain = expTimestamp - nowTimestamp
	local hours = math.floor(remain / 3600)
	local mins = math.floor((remain % 3600) / 60)
	return true, string.format("Key hợp lệ! Còn %d giờ %d phút.", hours, mins)
end

local function launchMainScript()
	local ok, err = pcall(function()
		loadstring(game:HttpGet(SCRIPT_URL))()
	end)
	if not ok then
		warn("[TamdzHub] Không tải được script chính: " .. tostring(err))
	end
end

-- Nếu đã có key hợp lệ lưu sẵn thì tự mở script chính luôn
local savedKey = loadSavedKey()
if savedKey ~= "" then
	local validSaved = checkKey(savedKey)
	if validSaved then
		launchMainScript()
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
	local ok, message = checkKey(inputBox.Text)
	if ok then
		saveKey(inputBox.Text)
		statusLabel.TextColor3 = Color3.fromRGB(74, 222, 128)
		statusLabel.Text = message .. " Đang mở script..."
		task.delay(0.35, function()
			if screenGui and screenGui.Parent then
				screenGui:Destroy()
			end
			launchMainScript()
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
