--!strict
-- Settings Modal (Master / BGM / SFX volume, Low VFX toggle, Restart Run, Diamond X Close).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared.Constants)
local AudioController = require(script.Parent.AudioController)
local FloatingTextPool = require(script.Parent.FloatingTextPool)

local function hexToColor3(hex: string): Color3
	local clean = string.gsub(hex, "#", "")
	local r = tonumber(string.sub(clean, 1, 2), 16) or 0
	local g = tonumber(string.sub(clean, 3, 4), 16) or 0
	local b = tonumber(string.sub(clean, 5, 6), 16) or 0
	return Color3.fromRGB(r, g, b)
end

local COLOR_PANEL = hexToColor3(Constants.PALETTE_HEX.PanelFill)
local COLOR_OUTLINE = hexToColor3(Constants.PALETTE_HEX.PixelOutline)
local COLOR_GOLD = hexToColor3(Constants.PALETTE_HEX.SocketGold)
local COLOR_TEXT = Color3.fromRGB(241, 245, 249)

local SettingsModal = {}

local overlay: Frame? = nil
local connections: { RBXScriptConnection } = {}
local lowVfxEnabled = false
local onRestartCallback: (() -> ())? = nil
local onAbandonCallback: (() -> ())? = nil

local function nextVolStep(v: number): number
	if v <= 0.05 then
		return 0.4
	elseif v <= 0.45 then
		return 0.8
	elseif v <= 0.85 then
		return 1.0
	end
	return 0.0
end

function SettingsModal.Init(safeViewport: Frame, onRestartRun: () -> (), onAbandonRun: (() -> ())?)
	SettingsModal.Destroy()
	onRestartCallback = onRestartRun
	onAbandonCallback = onAbandonRun

	local dim = Instance.new("Frame")
	dim.Name = "SettingsOverlay"
	dim.Size = UDim2.fromOffset(Constants.VIRTUAL_WIDTH, Constants.VIRTUAL_HEIGHT)
	dim.BackgroundColor3 = Color3.new(0, 0, 0)
	dim.BackgroundTransparency = 0.45
	dim.BorderSizePixel = 0
	dim.Visible = false
	dim.ZIndex = 70
	dim.Parent = safeViewport
	overlay = dim

	local panel = Instance.new("Frame")
	panel.Name = "SettingsPanel"
	panel.Position = UDim2.fromOffset(36, 132)
	panel.Size = UDim2.fromOffset(288, 348)
	panel.BackgroundColor3 = COLOR_PANEL
	panel.BorderSizePixel = 0
	panel.ZIndex = 71
	panel.Parent = dim
	local pStroke = Instance.new("UIStroke")
	pStroke.Color = COLOR_GOLD
	pStroke.Thickness = 2
	pStroke.Parent = panel

	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Position = UDim2.fromOffset(0, 10)
	title.Size = UDim2.fromOffset(288, 28)
	title.Font = Enum.Font.Code
	title.TextSize = 15
	title.TextColor3 = COLOR_GOLD
	title.Text = "SETTINGS"
	title.ZIndex = 72
	title.Parent = panel

	local function makeRowButton(y: number, label: string, bg: Color3): TextButton
		local btn = Instance.new("TextButton")
		btn.Position = UDim2.fromOffset(22, y)
		btn.Size = UDim2.fromOffset(244, 38)
		btn.BackgroundColor3 = bg
		btn.BorderSizePixel = 0
		btn.Font = Enum.Font.Code
		btn.TextSize = 11
		btn.TextColor3 = COLOR_TEXT
		btn.Text = label
		btn.ZIndex = 73
		btn.Parent = panel
		local st = Instance.new("UIStroke")
		st.Color = COLOR_OUTLINE
		st.Thickness = 1
		st.Parent = btn
		return btn
	end

	local mVol, bVol, sVol = AudioController.GetVolumes()
	local masterBtn =
		makeRowButton(52, string.format("Master Vol: %d%%", math.round(mVol * 100)), Color3.fromRGB(39, 32, 62))
	local bgmBtn = makeRowButton(98, string.format("BGM Vol: %d%%", math.round(bVol * 100)), Color3.fromRGB(39, 32, 62))
	local sfxBtn =
		makeRowButton(144, string.format("SFX Vol: %d%%", math.round(sVol * 100)), Color3.fromRGB(39, 32, 62))
	local vfxBtn = makeRowButton(190, "Low VFX (Hide Numbers): OFF", Color3.fromRGB(39, 32, 62))
	local abandonBtn = makeRowButton(242, "ABANDON RUN (R1: +3 EN)", Color3.fromRGB(127, 29, 29))
	local restartBtn = makeRowButton(290, "RESTART RUN (QA)", Color3.fromRGB(68, 42, 82))

	table.insert(
		connections,
		masterBtn.Activated:Connect(function()
			local mv = AudioController.GetVolumes()
			local nv = nextVolStep(mv)
			AudioController.SetMasterVolume(nv)
			masterBtn.Text = string.format("Master Vol: %d%%", math.round(nv * 100))
		end)
	)
	table.insert(
		connections,
		bgmBtn.Activated:Connect(function()
			local _, bv = AudioController.GetVolumes()
			local nv = nextVolStep(bv)
			AudioController.SetBGMVolume(nv)
			bgmBtn.Text = string.format("BGM Vol: %d%%", math.round(nv * 100))
		end)
	)
	table.insert(
		connections,
		sfxBtn.Activated:Connect(function()
			local _, _, sv = AudioController.GetVolumes()
			local nv = nextVolStep(sv)
			AudioController.SetSFXVolume(nv)
			sfxBtn.Text = string.format("SFX Vol: %d%%", math.round(nv * 100))
		end)
	)
	table.insert(
		connections,
		vfxBtn.Activated:Connect(function()
			lowVfxEnabled = not lowVfxEnabled
			FloatingTextPool.SetEnabled(not lowVfxEnabled)
			vfxBtn.Text = if lowVfxEnabled then "Low VFX (Hide Numbers): ON" else "Low VFX (Hide Numbers): OFF"
			vfxBtn.TextColor3 = if lowVfxEnabled then COLOR_GOLD else COLOR_TEXT
		end)
	)
	table.insert(
		connections,
		abandonBtn.Activated:Connect(function()
			SettingsModal.Hide()
			if onAbandonCallback ~= nil then
				onAbandonCallback()
			end
		end)
	)
	table.insert(
		connections,
		restartBtn.Activated:Connect(function()
			SettingsModal.Hide()
			if onRestartCallback ~= nil then
				onRestartCallback()
			end
		end)
	)

	-- Red Diamond Close (X)
	local closeBtn = Instance.new("TextButton")
	closeBtn.AnchorPoint = Vector2.new(0.5, 0.5)
	closeBtn.Position = UDim2.fromOffset(180, 492)
	closeBtn.Size = UDim2.fromOffset(38, 38)
	closeBtn.Rotation = 45
	closeBtn.BackgroundColor3 = Color3.fromRGB(185, 28, 28)
	closeBtn.BorderSizePixel = 0
	closeBtn.Text = ""
	closeBtn.ZIndex = 75
	closeBtn.Parent = dim
	local cStroke = Instance.new("UIStroke")
	cStroke.Color = COLOR_OUTLINE
	cStroke.Thickness = 2
	cStroke.Parent = closeBtn

	local xLbl = Instance.new("TextLabel")
	xLbl.BackgroundTransparency = 1
	xLbl.Size = UDim2.fromScale(1, 1)
	xLbl.Rotation = -45
	xLbl.Font = Enum.Font.Code
	xLbl.TextSize = 16
	xLbl.TextColor3 = COLOR_TEXT
	xLbl.Text = "X"
	xLbl.ZIndex = 76
	xLbl.Parent = closeBtn

	table.insert(
		connections,
		closeBtn.Activated:Connect(function()
			SettingsModal.Hide()
		end)
	)
end

function SettingsModal.Show()
	if overlay ~= nil then
		overlay.Visible = true
	end
end

function SettingsModal.Hide()
	if overlay ~= nil then
		overlay.Visible = false
	end
end

function SettingsModal.Destroy()
	for i = 1, #connections do
		connections[i]:Disconnect()
	end
	table.clear(connections)
	if overlay ~= nil then
		overlay:Destroy()
	end
	overlay = nil
	onRestartCallback = nil
end

return SettingsModal
