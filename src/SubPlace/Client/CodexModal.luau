--!strict
-- Code-driven Item Codex Modal (Virtual 360x640, 96 items, class filter, 3 discovery states).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared.Constants)
local ItemCatalog = require(Shared.Configs.ItemCatalog)

local function hexToColor3(hex: string): Color3
	local clean = string.gsub(hex, "#", "")
	local r = tonumber(string.sub(clean, 1, 2), 16) or 0
	local g = tonumber(string.sub(clean, 3, 4), 16) or 0
	local b = tonumber(string.sub(clean, 5, 6), 16) or 0
	return Color3.fromRGB(r, g, b)
end

local COLOR_PANEL = hexToColor3(Constants.PALETTE_HEX.PanelFill)
local COLOR_GRID_LINE = hexToColor3(Constants.PALETTE_HEX.GridLine)
local COLOR_OUTLINE = hexToColor3(Constants.PALETTE_HEX.PixelOutline)
local COLOR_GOLD = hexToColor3(Constants.PALETTE_HEX.SocketGold)
local COLOR_TEXT = Color3.fromRGB(241, 245, 249)
local COLOR_MUTED = Color3.fromRGB(148, 163, 184)

local FILTERS = { "All", "Warrior", "Ranger", "Wizard", "Neutral" }

local CodexModal = {}

local overlay: Frame? = nil
local gridFrame: ScrollingFrame? = nil
local countLabel: TextLabel? = nil
local filterBtns: { TextButton } = {}
local connections: { RBXScriptConnection } = {}
local currentFilter = "All"
local discoveredSet: { [string]: boolean } = {}

local function rebuildCards()
	local parent = gridFrame
	if parent == nil then
		return
	end
	local children = parent:GetChildren()
	for i = 1, #children do
		children[i]:Destroy()
	end

	local cols = 5
	local cellW = 57
	local cellH = 54
	local gapX = 5
	local gapY = 5
	local shown = 0
	local discoveredCount = 0

	for i = 1, #ItemCatalog.Order do
		local id = ItemCatalog.Order[i]
		local cfg = ItemCatalog.get(id)
		local isDisc = discoveredSet[id] == true
		if isDisc then
			discoveredCount += 1
		end
		if currentFilter == "All" or cfg.heroClass == currentFilter then
			shown += 1
			local idx0 = shown - 1
			local col = idx0 % cols
			local row = math.floor(idx0 / cols)
			local px = col * (cellW + gapX) + 4
			local py = row * (cellH + gapY) + 4

			local card = Instance.new("Frame")
			card.Name = "Card_" .. id
			card.Position = UDim2.fromOffset(px, py)
			card.Size = UDim2.fromOffset(cellW, cellH)
			card.BackgroundColor3 = if isDisc then Color3.fromRGB(36, 29, 58) else Color3.fromRGB(16, 13, 24)
			card.BorderSizePixel = 0
			card.ZIndex = 63
			card.Parent = parent

			local stroke = Instance.new("UIStroke")
			stroke.Color = if isDisc
				then hexToColor3(Constants.RARITY_HEX[cfg.rarity] or Constants.RARITY_HEX.Common)
				else COLOR_GRID_LINE
			stroke.Thickness = 1
			stroke.Parent = card

			local lbl = Instance.new("TextLabel")
			lbl.BackgroundTransparency = 1
			lbl.Position = UDim2.fromOffset(2, 2)
			lbl.Size = UDim2.fromOffset(cellW - 4, cellH - 4)
			lbl.Font = Enum.Font.Code
			lbl.TextSize = 9
			lbl.TextWrapped = true
			lbl.TextColor3 = if isDisc then COLOR_TEXT else COLOR_MUTED
			lbl.Text = if isDisc then cfg.name else "???"
			lbl.ZIndex = 64
			lbl.Parent = card
		end
	end

	parent.CanvasSize = UDim2.fromOffset(0, math.ceil(shown / cols) * (cellH + gapY) + 4)
	parent.CanvasPosition = Vector2.zero
	if countLabel ~= nil then
		countLabel.Text = string.format("CODEX  (%d / %d)", discoveredCount, #ItemCatalog.Order)
	end
	for i = 1, #filterBtns do
		local b = filterBtns[i]
		local active = b.Text == currentFilter
		b.BackgroundColor3 = if active then Color3.fromRGB(91, 33, 182) else Color3.fromRGB(32, 26, 52)
		b.TextColor3 = if active then COLOR_GOLD else COLOR_MUTED
	end
end

function CodexModal.Init(safeViewport: Frame)
	CodexModal.Destroy()

	local dim = Instance.new("Frame")
	dim.Name = "CodexOverlay"
	dim.Size = UDim2.fromOffset(Constants.VIRTUAL_WIDTH, Constants.VIRTUAL_HEIGHT)
	dim.BackgroundColor3 = Color3.new(0, 0, 0)
	dim.BackgroundTransparency = 0.45
	dim.BorderSizePixel = 0
	dim.Visible = false
	dim.ZIndex = 60
	dim.Parent = safeViewport
	overlay = dim

	local panel = Instance.new("Frame")
	panel.Name = "CodexPanel"
	panel.Position = UDim2.fromOffset(16, 62)
	panel.Size = UDim2.fromOffset(328, 492)
	panel.BackgroundColor3 = COLOR_PANEL
	panel.BorderSizePixel = 0
	panel.ZIndex = 61
	panel.Parent = dim
	local pStroke = Instance.new("UIStroke")
	pStroke.Color = COLOR_GOLD
	pStroke.Thickness = 2
	pStroke.Parent = panel

	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Position = UDim2.fromOffset(12, 8)
	title.Size = UDim2.fromOffset(304, 28)
	title.Font = Enum.Font.Code
	title.TextSize = 14
	title.TextColor3 = COLOR_GOLD
	title.Text = "CODEX  (0 / 96)"
	title.ZIndex = 62
	title.Parent = panel
	countLabel = title

	local grid = Instance.new("ScrollingFrame")
	grid.ScrollBarThickness = 3
	grid.ScrollingDirection = Enum.ScrollingDirection.Y
	grid.Name = "GridArea"
	grid.Position = UDim2.fromOffset(6, 42)
	grid.Size = UDim2.fromOffset(316, 396)
	grid.BackgroundColor3 = Color3.fromRGB(18, 14, 29)
	grid.BorderSizePixel = 0
	grid.ClipsDescendants = true
	grid.ZIndex = 62
	grid.Parent = panel
	gridFrame = grid

	for i = 1, #FILTERS do
		local fName = FILTERS[i]
		local btn = Instance.new("TextButton")
		btn.Name = "Filter_" .. fName
		btn.Position = UDim2.fromOffset(6 + (i - 1) * 63, 446)
		btn.Size = UDim2.fromOffset(60, 32)
		btn.BackgroundColor3 = Color3.fromRGB(32, 26, 52)
		btn.BorderSizePixel = 0
		btn.Font = Enum.Font.Code
		btn.TextSize = 9
		btn.TextColor3 = COLOR_MUTED
		btn.Text = fName
		btn.ZIndex = 63
		btn.Parent = panel
		table.insert(filterBtns, btn)

		table.insert(
			connections,
			btn.Activated:Connect(function()
				currentFilter = fName
				rebuildCards()
			end)
		)
	end

	-- Red Diamond Close (X) overlapping bottom center
	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "CloseDiamond"
	closeBtn.AnchorPoint = Vector2.new(0.5, 0.5)
	closeBtn.Position = UDim2.fromOffset(180, 562)
	closeBtn.Size = UDim2.fromOffset(38, 38)
	closeBtn.Rotation = 45
	closeBtn.BackgroundColor3 = Color3.fromRGB(185, 28, 28)
	closeBtn.BorderSizePixel = 0
	closeBtn.Text = ""
	closeBtn.ZIndex = 65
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
	xLbl.ZIndex = 66
	xLbl.Parent = closeBtn

	table.insert(
		connections,
		closeBtn.Activated:Connect(function()
			CodexModal.Hide()
		end)
	)
end

function CodexModal.Show(discoveredIds: { string })
	table.clear(discoveredSet)
	for i = 1, #discoveredIds do
		discoveredSet[discoveredIds[i]] = true
	end
	rebuildCards()
	if overlay ~= nil then
		overlay.Visible = true
	end
end

function CodexModal.Hide()
	if overlay ~= nil then
		overlay.Visible = false
	end
end

function CodexModal.Destroy()
	for i = 1, #connections do
		connections[i]:Disconnect()
	end
	table.clear(connections)
	table.clear(filterBtns)
	if overlay ~= nil then
		overlay:Destroy()
	end
	overlay = nil
	gridFrame = nil
	countLabel = nil
end

return CodexModal
