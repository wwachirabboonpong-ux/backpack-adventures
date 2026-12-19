--!strict
-- Lobby edge-to-edge BackdropHUD (#120E1D) + adaptive MainHUD (SafeViewport 360x640, 9:16).
-- Mirrors SubPlace UILayoutController so PC/Tablet/Phone render full-screen with zero sky strip.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local Constants = require(ReplicatedStorage.Shared.Constants)

local LobbyLayoutController = {}

local activeBackdropGui: ScreenGui? = nil
local activeMainGui: ScreenGui? = nil
local activeBackdrop: Frame? = nil
local activeSafeContainer: Frame? = nil
local activeUiScale: UIScale? = nil
local connections: { RBXScriptConnection } = {}

local WIDESCREEN_RATIO_THRESHOLD = 0.75

local function hexToColor3(hex: string): Color3
	local clean = string.gsub(hex, "#", "")
	local r = tonumber(string.sub(clean, 1, 2), 16) or 0
	local g = tonumber(string.sub(clean, 3, 4), 16) or 0
	local b = tonumber(string.sub(clean, 5, 6), 16) or 0
	return Color3.fromRGB(r, g, b)
end

local function disableUnusedCoreGui()
	local disabledTypes = {
		Enum.CoreGuiType.Health,
		Enum.CoreGuiType.Backpack,
		Enum.CoreGuiType.PlayerList,
		Enum.CoreGuiType.EmotesMenu,
	}
	for i = 1, #disabledTypes do
		local coreType = disabledTypes[i]
		pcall(function()
			StarterGui:SetCoreGuiEnabled(coreType, false)
		end)
	end
end

local function updateLayout()
	local backdrop = activeBackdrop
	local mainGui = activeMainGui
	local safeContainer = activeSafeContainer
	local uiScale = activeUiScale
	if backdrop == nil or mainGui == nil or safeContainer == nil or uiScale == nil then
		return
	end

	local backdropSize = backdrop.AbsoluteSize
	if backdropSize.X > 0 and backdropSize.Y > 0 then
		local isWidescreen = (backdropSize.X / backdropSize.Y) > WIDESCREEN_RATIO_THRESHOLD
		if isWidescreen then
			if mainGui.ScreenInsets ~= Enum.ScreenInsets.DeviceSafeInsets then
				mainGui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
			end
			if not mainGui.IgnoreGuiInset then
				mainGui.IgnoreGuiInset = true
			end
		else
			if mainGui.ScreenInsets ~= Enum.ScreenInsets.CoreUISafeInsets then
				mainGui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
			end
			if mainGui.IgnoreGuiInset then
				mainGui.IgnoreGuiInset = false
			end
		end
	end

	local containerSize = safeContainer.AbsoluteSize
	if containerSize.X <= 0 or containerSize.Y <= 0 then
		return
	end

	local scaleX = containerSize.X / Constants.VIRTUAL_WIDTH
	local scaleY = containerSize.Y / Constants.VIRTUAL_HEIGHT
	uiScale.Scale = math.min(scaleX, scaleY)
end

function LobbyLayoutController.Init(playerGui: PlayerGui): Frame
	LobbyLayoutController.Destroy()
	disableUnusedCoreGui()

	local backdropGui = Instance.new("ScreenGui")
	backdropGui.Name = "LobbyBackdropHUD"
	backdropGui.DisplayOrder = 0
	backdropGui.ResetOnSpawn = false
	backdropGui.IgnoreGuiInset = true
	backdropGui.ScreenInsets = Enum.ScreenInsets.None
	backdropGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	backdropGui.Parent = playerGui

	local pillarBackdrop = Instance.new("Frame")
	pillarBackdrop.Name = "PillarBackdrop"
	pillarBackdrop.Size = UDim2.fromScale(1, 1)
	pillarBackdrop.Position = UDim2.fromScale(0, 0)
	pillarBackdrop.BorderSizePixel = 0
	pillarBackdrop.BackgroundColor3 = hexToColor3(Constants.PALETTE_HEX.BackgroundDeep)
	pillarBackdrop.Parent = backdropGui

	local mainGui = Instance.new("ScreenGui")
	mainGui.Name = "LobbyMainHUD"
	mainGui.DisplayOrder = 1
	mainGui.ResetOnSpawn = false
	mainGui.IgnoreGuiInset = false
	mainGui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	mainGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	mainGui.Parent = playerGui

	local safeContainer = Instance.new("Frame")
	safeContainer.Name = "SafeContainer"
	safeContainer.Size = UDim2.fromScale(1, 1)
	safeContainer.Position = UDim2.fromScale(0, 0)
	safeContainer.BackgroundTransparency = 1
	safeContainer.BorderSizePixel = 0
	safeContainer.Parent = mainGui

	local safeViewport = Instance.new("Frame")
	safeViewport.Name = "SafeViewport"
	safeViewport.AnchorPoint = Vector2.new(0.5, 0.5)
	safeViewport.Position = UDim2.fromScale(0.5, 0.5)
	safeViewport.Size = UDim2.fromOffset(Constants.VIRTUAL_WIDTH, Constants.VIRTUAL_HEIGHT)
	safeViewport.BorderSizePixel = 0
	safeViewport.BackgroundColor3 = hexToColor3(Constants.PALETTE_HEX.PanelFill)
	safeViewport.ClipsDescendants = true
	safeViewport.Parent = safeContainer

	local aspectConstraint = Instance.new("UIAspectRatioConstraint")
	aspectConstraint.AspectRatio = Constants.ASPECT_RATIO
	aspectConstraint.AspectType = Enum.AspectType.FitWithinMaxSize
	aspectConstraint.DominantAxis = Enum.DominantAxis.Height
	aspectConstraint.Parent = safeViewport

	local uiScale = Instance.new("UIScale")
	uiScale.Scale = 1
	uiScale.Parent = safeViewport

	activeBackdropGui = backdropGui
	activeMainGui = mainGui
	activeBackdrop = pillarBackdrop
	activeSafeContainer = safeContainer
	activeUiScale = uiScale

	table.insert(connections, pillarBackdrop:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateLayout))
	table.insert(connections, safeContainer:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateLayout))
	updateLayout()

	return safeViewport
end

function LobbyLayoutController.Destroy()
	for i = 1, #connections do
		connections[i]:Disconnect()
	end
	table.clear(connections)

	if activeMainGui ~= nil then
		activeMainGui:Destroy()
	end
	if activeBackdropGui ~= nil then
		activeBackdropGui:Destroy()
	end

	activeBackdropGui = nil
	activeMainGui = nil
	activeBackdrop = nil
	activeSafeContainer = nil
	activeUiScale = nil
end

return LobbyLayoutController
