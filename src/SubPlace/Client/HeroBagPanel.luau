--!strict
-- Code-driven In-Run Prep UI (Virtual 360x640, Prep Cell 28x28) for Phase 3.
-- Features: 12-Round Top Bar + Hearts + Settings, Mini-Inspector + Recipe Hint,
-- Pet Energy + Mimic Instant Merge, 4-Slot Shop (SALE/Lock/Reroll/Weights),
-- Free-Form Side Storage, Gold, Drag-to-Sell (+XG), Codex Button.
-- NO UIGridLayout, NO CanvasGroup, all coordinates math.round(), zero churn during drag.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared.Constants)
local BackpackTiers = require(Shared.Configs.BackpackTiers)
local ItemCatalog = require(Shared.Configs.ItemCatalog)
local RecipeCatalog = require(Shared.Configs.RecipeCatalog)
local GridMath = require(Shared.Engine.GridMath)
local SynergySolver = require(Shared.Engine.SynergySolver)
local ItemSchema = require(Shared.Types.ItemSchema)
local UITheme = require(Shared.UI.UITheme)

type BackpackTierId = ItemSchema.BackpackTierId
type ItemConfig = ItemSchema.ItemConfig
type ItemInstance = ItemSchema.ItemInstance
type EffectiveItemStats = SynergySolver.EffectiveItemStats
type SynergyResult = SynergySolver.SynergyResult

export type ShopSlotView = {
	index: number,
	configId: string?,
	price: number,
	basePrice: number,
	isSale: boolean,
	locked: boolean,
	sold: boolean,
}

local function hexToColor3(hex: string): Color3
	local clean = string.gsub(hex, "#", "")
	local r = tonumber(string.sub(clean, 1, 2), 16) or 0
	local g = tonumber(string.sub(clean, 3, 4), 16) or 0
	local b = tonumber(string.sub(clean, 5, 6), 16) or 0
	return Color3.fromRGB(r, g, b)
end

-- Exact 640 px vertical budget
local TOP_Y, TOP_H = 0, 36
local INSP_Y, INSP_H = 36, 152
local BAG_Y, BAG_H = 188, 224
local SHOP_Y, SHOP_H = 412, 152
local FOOTER_Y, FOOTER_H = 564, 76

-- HeroBagPanel inner layout (28x28 grid cell + 64x168 Free-Form Side Storage)
local CELL_SIZE = Constants.PREP_CELL_SIZE -- 28
local STORAGE_CELL_SIZE = Constants.STORAGE_CELL_SIZE -- 16
local LID_H = 46
local GRID_LOCAL_X = 28
local STORAGE_LOCAL_X = 258
local STORAGE_W = 64
local GRID_LOCAL_Y = LID_H
local STORAGE_H = 168

local GRID_ORIGIN_VIRTUAL = Vector2.new(GRID_LOCAL_X, BAG_Y + GRID_LOCAL_Y)
local STORAGE_ORIGIN_VIRTUAL = Vector2.new(STORAGE_LOCAL_X, BAG_Y + GRID_LOCAL_Y)
local STORAGE_SIZE_VIRTUAL = Vector2.new(STORAGE_W, STORAGE_H)

local COLOR_BG_DEEP = hexToColor3(Constants.PALETTE_HEX.BackgroundDeep)
local COLOR_PANEL = hexToColor3(Constants.PALETTE_HEX.PanelFill)
local COLOR_GRID_LINE = hexToColor3(Constants.PALETTE_HEX.GridLine)
local COLOR_OUTLINE = hexToColor3(Constants.PALETTE_HEX.PixelOutline)
local COLOR_BUFF_GREEN = hexToColor3(Constants.PALETTE_HEX.BuffGreen)
local COLOR_GOLD = hexToColor3(Constants.PALETTE_HEX.SocketGold)
local COLOR_UNLOCKED_CELL = Color3.fromRGB(54, 45, 88)
local COLOR_UNLOCKED_ALT = Color3.fromRGB(48, 40, 80)
local COLOR_UNLOCKED_BORDER = Color3.fromRGB(16, 12, 28)
local COLOR_LOCKED_CELL = Color3.fromRGB(18, 14, 29)
local COLOR_LOCKED_BORDER = Color3.fromRGB(28, 22, 44)
local COLOR_STORAGE_BG = Color3.fromRGB(20, 16, 34)
local COLOR_STORAGE_STRIPE = Color3.fromRGB(32, 26, 52)
local COLOR_TEXT_MAIN = Color3.fromRGB(241, 245, 249)
local COLOR_TEXT_MUTED = Color3.fromRGB(148, 163, 184)
local COLOR_SELL_BG = Color3.fromRGB(153, 27, 27)
local COLOR_ACTION_BG = Color3.fromRGB(83, 42, 27)

type ItemVisualEntry = {
	container: Frame,
	blocks: { Frame },
	label: TextLabel,
}

type ShopSlotUI = {
	icon: Frame,
	shelf: Frame,
	frame: Frame,
	stroke: UIStroke,
	nameLbl: TextLabel,
	sizeLbl: TextLabel,
	saleBadge: TextLabel,
	buyBtn: TextButton,
	lockBtn: TextButton,
}

local Skin = require(script.Parent.BagSkin)
local Figures = require(script.Parent.StageFigures)
local HeroBagPanel = {}

local rootFrame: Frame? = nil
local stageFrameRef: Frame? = nil
local bagPanelRef: Frame? = nil
local shopFrameRef: Frame? = nil
local footerFrameRef: Frame? = nil
local poolOverlayRef: Frame? = nil
local mergeBannerRef: Frame? = nil
local mergeBannerLbl: TextLabel? = nil
local shopSellStroke: UIStroke? = nil
local transitionToken = 0
local itemsLayer: Frame? = nil
local storageStroke: UIStroke? = nil
local stageTitleLbl: TextLabel? = nil
local roundBadgeLbl: TextLabel? = nil
local heartsLbl: TextLabel? = nil
local tierButton: TextButton? = nil
local settingsButton: TextButton? = nil
local petEnergyLbl: TextLabel? = nil
local petButtons: { TextButton } = {}
local equippedPets: { string } = {}
local rotateButton: TextButton? = nil
local startBattleButton: TextButton? = nil
local startBattleLabel: TextLabel? = nil
local codexButton: TextButton? = nil
local goldLbl: TextLabel? = nil
local shopWeightsLbl: TextLabel? = nil
local rerollButton: TextButton? = nil
local noticeLbl: TextLabel? = nil
local stageEnemyNameLbl: TextLabel? = nil
local closeInfo: TextButton? = nil
local balance = 0
local linkedResults: { [string]: string } = {}
local tooltipOverlay: Frame? = nil
local tooltipHeaderBg: Frame? = nil
local tooltipDmgLbl: TextLabel? = nil
local tooltipCdLbl: TextLabel? = nil
local tooltipHasteLbl: TextLabel? = nil
local tooltipCritLbl: TextLabel? = nil
local tooltipTagLbl: TextLabel? = nil
local shopSellOverlay: Frame? = nil
local shopSellLabel: TextLabel? = nil
local shopGhostEntry: ItemVisualEntry? = nil

-- Inspector labels
local inspTitleLabel: TextLabel? = nil
local inspMetaLabel: TextLabel? = nil
local inspStatsLabel: TextLabel? = nil
local inspRecipeLabel: TextLabel? = nil

local gridCellFrames: { Frame } = {}
local shopSlotUIs: { ShopSlotUI } = {}
local itemVisuals: { [string]: ItemVisualEntry } = {}
local connections: { RBXScriptConnection } = {}
local currentTier: BackpackTierId = "Base"

local function makeLabel(
	parent: Instance,
	name: string,
	text: string,
	pos: UDim2,
	size: UDim2,
	textSize: number,
	color: Color3,
	bold: boolean,
	alignX: Enum.TextXAlignment?
): TextLabel
	local lbl = Instance.new("TextLabel")
	lbl.Name = name
	lbl.BackgroundTransparency = 1
	lbl.Position = pos
	lbl.Size = size
	lbl.Font = if bold then Enum.Font.GothamBold else Enum.Font.Gotham
	lbl.TextSize = textSize
	lbl.TextColor3 = color
	lbl.TextXAlignment = alignX or Enum.TextXAlignment.Left
	lbl.TextYAlignment = Enum.TextYAlignment.Center
	lbl.TextTruncate = Enum.TextTruncate.AtEnd
	lbl.Text = text
	lbl.Parent = parent
	return lbl
end

local function makeBorderFrame(
	parent: Instance,
	name: string,
	pos: UDim2,
	size: UDim2,
	bgColor: Color3,
	strokeColor: Color3,
	strokeThickness: number,
	zIndex: number
): (Frame, UIStroke)
	local f = Instance.new("Frame")
	f.Name = name
	f.Position = pos
	f.Size = size
	f.BackgroundColor3 = bgColor
	f.BorderSizePixel = 0
	f.ZIndex = zIndex
	f.Parent = parent

	local s = Instance.new("UIStroke")
	s.Color = strokeColor
	s.Thickness = strokeThickness
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = f

	return f, s
end

local function ensureItemVisual(item: ItemInstance, config: ItemConfig): ItemVisualEntry
	local existing = itemVisuals[item.uid]
	if existing ~= nil then
		return existing
	end
	local parent = itemsLayer
	assert(parent ~= nil, "HeroBagPanel not initialized")

	local container = Instance.new("Frame")
	container.Name = "Item_" .. item.uid
	container.BackgroundTransparency = 1
	container.BorderSizePixel = 0
	container.ZIndex = 15
	container.Parent = parent

	local rarityColor = hexToColor3(Constants.RARITY_HEX[config.rarity] or Constants.RARITY_HEX.Common)
	local blocks: { Frame } = table.create(#config.footprint)
	for i = 1, #config.footprint do
		local block = Instance.new("Frame")
		block.Name = "Block_" .. tostring(i)
		block.Size = UDim2.fromOffset(CELL_SIZE - 2, CELL_SIZE - 2)
		block.BackgroundColor3 = rarityColor
		block.BackgroundTransparency = 0.72
		block.BorderSizePixel = 0
		block.ZIndex = 16
		block.Parent = container

		Skin.item(block)
		blocks[i] = block
	end

	local label = Instance.new("TextLabel")
	label.Name = "Tag"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromOffset(CELL_SIZE - 2, CELL_SIZE - 2)
	label.Position = UDim2.fromOffset(1, 1)
	label.Font = Enum.Font.Code
	label.TextSize = 10
	label.TextColor3 = COLOR_TEXT_MAIN
	label.TextStrokeColor3 = COLOR_OUTLINE
	label.TextStrokeTransparency = 0.2
	label.Text = ""
	Figures.icon(label, config.id)
	label.ZIndex = 18
	label.Parent = container

	local entry: ItemVisualEntry = { container = container, blocks = blocks, label = label }
	itemVisuals[item.uid] = entry
	return entry
end

local function pruneRemovedVisuals(items: { ItemInstance })
	local alive: { [string]: boolean } = {}
	for i = 1, #items do
		alive[items[i].uid] = true
	end
	local toRemove: { string } = {}
	for uid, _ in itemVisuals do
		if not alive[uid] then
			table.insert(toRemove, uid)
		end
	end
	for i = 1, #toRemove do
		local uid = toRemove[i]
		itemVisuals[uid].container:Destroy()
		itemVisuals[uid] = nil
	end
end

local function positionItemVisual(
	entry: ItemVisualEntry,
	config: ItemConfig,
	originX: number,
	originY: number,
	rotation: number,
	cellSize: number,
	zIndexOffset: number,
	isSelected: boolean
)
	local rotated = GridMath.rotateOffsets(config.footprint, rotation)
	entry.container.Position = UDim2.fromOffset(math.round(originX), math.round(originY))
	entry.container.ZIndex = 15 + zIndexOffset

	local color = hexToColor3(Constants.RARITY_HEX[config.rarity] or Constants.RARITY_HEX.Common)
	for i, off in rotated do
		local block = entry.blocks[i]
		block.Size = UDim2.fromOffset(cellSize, cellSize)
		block.Position = UDim2.fromOffset(off.col * cellSize, off.row * cellSize)
		block.ZIndex = 16 + zIndexOffset
		Skin.outline(block, rotated, i, color, isSelected)
	end
	Skin.art(entry.label, rotated, cellSize, rotation, false)
	entry.label.ZIndex = 18 + zIndexOffset
end

function HeroBagPanel.Init(safeViewport: Frame): Instance
	HeroBagPanel.Destroy()

	local root = Instance.new("Frame")
	root.Name = "PrepScreen"
	root.Size = UDim2.fromOffset(Constants.VIRTUAL_WIDTH, Constants.VIRTUAL_HEIGHT)
	root.Position = UDim2.fromOffset(0, 0)
	root.BackgroundColor3 = COLOR_BG_DEEP
	root.BorderSizePixel = 0
	root.Parent = safeViewport
	rootFrame = root

	-- 1. Top Bar (36 px)
	local topBar = makeBorderFrame(
		root,
		"TopBar",
		UDim2.fromOffset(0, TOP_Y),
		UDim2.fromOffset(Constants.VIRTUAL_WIDTH, TOP_H),
		COLOR_PANEL,
		COLOR_GRID_LINE,
		1,
		2
	)
	stageTitleLbl = makeLabel(
		topBar,
		"StageTitle",
		"1 OVERGROWN FOREST",
		UDim2.fromOffset(8, 4),
		UDim2.fromOffset(132, 28),
		11,
		COLOR_TEXT_MAIN,
		true
	)
	roundBadgeLbl = makeLabel(
		topBar,
		"RoundBadge",
		"1/12",
		UDim2.fromOffset(142, 4),
		UDim2.fromOffset(34, 28),
		10,
		COLOR_GOLD,
		true,
		Enum.TextXAlignment.Center
	)
	heartsLbl = makeLabel(
		topBar,
		"Hearts",
		"♥♥♥",
		UDim2.fromOffset(178, 4),
		UDim2.fromOffset(38, 28),
		11,
		Color3.fromRGB(248, 113, 113),
		true,
		Enum.TextXAlignment.Center
	)

	roundBadgeLbl.BackgroundTransparency = 0
	roundBadgeLbl.BackgroundColor3 = Color3.fromRGB(74, 57, 109)
	local tierBtn = Instance.new("TextButton")
	tierBtn.Name = "TierCycleButton"
	tierBtn.Position = UDim2.fromOffset(222, 3)
	tierBtn.Size = UDim2.fromOffset(96, 30)
	tierBtn.BackgroundColor3 = COLOR_UNLOCKED_CELL
	tierBtn.BorderSizePixel = 0
	tierBtn.Font = Enum.Font.GothamBold
	tierBtn.TextSize = 11
	tierBtn.TextColor3 = COLOR_TEXT_MAIN
	tierBtn.Text = "BAG: Base 24"
	tierBtn.ZIndex = 5
	tierBtn.Parent = topBar
	local tierStroke = Instance.new("UIStroke")
	tierStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	tierStroke.Color = COLOR_GRID_LINE
	tierStroke.Thickness = 1
	tierStroke.Parent = tierBtn
	tierButton = tierBtn

	local setBtn = Instance.new("TextButton")
	setBtn.Name = "SettingsButton"
	setBtn.Position = UDim2.fromOffset(322, 3)
	setBtn.Size = UDim2.fromOffset(32, 30)
	setBtn.BackgroundColor3 = COLOR_UNLOCKED_CELL
	setBtn.BorderSizePixel = 0
	setBtn.Font = Enum.Font.Code
	setBtn.TextSize = 9
	setBtn.TextColor3 = COLOR_TEXT_MAIN
	setBtn.Text = "⚙"
	setBtn.TextSize = 17
	setBtn.ZIndex = 5
	setBtn.Parent = topBar
	UITheme.styleBevel(setBtn, "SecondaryStone")
	settingsButton = setBtn

	-- 2. Live Dark Forest Stage + Popup Item Tooltip Overlay (152 px, matches ref 17 & 18)
	local stageFrame = makeBorderFrame(
		root,
		"InspectorStageZone",
		UDim2.fromOffset(0, INSP_Y),
		UDim2.fromOffset(Constants.VIRTUAL_WIDTH, INSP_H),
		Color3.fromRGB(16, 15, 32),
		COLOR_OUTLINE,
		2,
		2
	)
	stageFrame.ClipsDescendants = true
	stageFrameRef = stageFrame

	Figures.forest(stageFrame, INSP_H)
	-- Curved Stone Arena Island
	local islandShadow = Instance.new("Frame")
	islandShadow.Position = UDim2.fromOffset(30, 106)
	islandShadow.Size = UDim2.fromOffset(300, 34)
	islandShadow.BackgroundColor3 = Color3.fromRGB(20, 22, 40)
	islandShadow.BorderSizePixel = 0
	islandShadow.ZIndex = 3
	islandShadow.Parent = stageFrame
	local isCorner = Instance.new("UICorner")
	isCorner.CornerRadius = UDim.new(1, 0)
	isCorner.Parent = islandShadow

	local island = Instance.new("Frame")
	island.Position = UDim2.fromOffset(34, 96)
	island.Size = UDim2.fromOffset(292, 34)
	island.BackgroundColor3 = Color3.fromRGB(58, 66, 110)
	island.BorderSizePixel = 0
	island.ZIndex = 3
	island.Parent = stageFrame
	local islandCorner = Instance.new("UICorner")
	islandCorner.CornerRadius = UDim.new(1, 0)
	islandCorner.Parent = island

	-- Hero figure card (left) + segmented HP / Block bar
	local heroFig = makeBorderFrame(
		stageFrame,
		"StageHeroCard",
		UDim2.fromOffset(66, 28),
		UDim2.fromOffset(66, 70),
		Color3.fromRGB(48, 34, 82),
		COLOR_GOLD,
		2,
		5
	)
	heroFig.Size = UDim2.fromOffset(100, 96)
	heroFig.Position = UDim2.fromOffset(64, 28)
	heroFig.Position = UDim2.fromOffset(54, 15)
	local heroScale = Instance.new("UIScale")
	heroScale.Parent = heroFig
	heroScale.Scale = 0.9
	Figures.hero(heroFig, 1.25, 4, 4)
	local hBar = makeBorderFrame(
		stageFrame,
		"StageHeroHp",
		UDim2.fromOffset(48, 108),
		UDim2.fromOffset(102, 14),
		Color3.fromRGB(16, 12, 26),
		COLOR_OUTLINE,
		1,
		6
	)
	local hFill = Instance.new("Frame")
	hFill.Size = UDim2.fromScale(1, 1)
	hFill.BackgroundColor3 = Color3.fromRGB(220, 38, 38)
	hFill.BorderSizePixel = 0
	hFill.ZIndex = 6
	hFill.Parent = hBar
	makeLabel(
		hBar,
		"T",
		"HP FULL",
		UDim2.fromOffset(0, 0),
		UDim2.fromOffset(102, 14),
		8,
		COLOR_TEXT_MAIN,
		true,
		Enum.TextXAlignment.Center
	).ZIndex =
		7

	local hBlkBar = makeBorderFrame(
		stageFrame,
		"StageHeroBlk",
		UDim2.fromOffset(48, 124),
		UDim2.fromOffset(102, 10),
		Color3.fromRGB(16, 12, 26),
		COLOR_OUTLINE,
		1,
		6
	)
	local hbFill = Instance.new("Frame")
	hbFill.Size = UDim2.fromScale(0.75, 1)
	hbFill.BackgroundColor3 = Color3.fromRGB(56, 189, 248)
	hbFill.BorderSizePixel = 0
	hbFill.ZIndex = 6
	hbFill.Parent = hBlkBar

	-- Next Enemy figure card (right) + segmented HP bar
	local foeFig = makeBorderFrame(
		stageFrame,
		"StageFoeCard",
		UDim2.fromOffset(228, 28),
		UDim2.fromOffset(66, 70),
		Color3.fromRGB(72, 24, 42),
		Color3.fromRGB(248, 113, 113),
		2,
		5
	)
	foeFig.Size = UDim2.fromOffset(100, 96)
	foeFig.Position = UDim2.fromOffset(226, 28)
	foeFig.Position = UDim2.fromOffset(216, 15)
	local foeScale = Instance.new("UIScale")
	foeScale.Parent = foeFig
	foeScale.Scale = 0.9
	Figures.foe(foeFig)
	local fBar = makeBorderFrame(
		stageFrame,
		"StageFoeHp",
		UDim2.fromOffset(210, 108),
		UDim2.fromOffset(102, 14),
		Color3.fromRGB(16, 12, 26),
		COLOR_OUTLINE,
		1,
		6
	)
	local fFill = Instance.new("Frame")
	fFill.Size = UDim2.fromScale(1, 1)
	fFill.BackgroundColor3 = Color3.fromRGB(220, 38, 38)
	fFill.BorderSizePixel = 0
	fFill.ZIndex = 6
	fFill.Parent = fBar
	stageEnemyNameLbl = makeLabel(
		fBar,
		"T",
		"Goblin Scout",
		UDim2.fromOffset(0, 0),
		UDim2.fromOffset(102, 14),
		8,
		COLOR_TEXT_MAIN,
		true,
		Enum.TextXAlignment.Center
	)
	stageEnemyNameLbl.ZIndex = 7

	noticeLbl = makeLabel(
		stageFrame,
		"Notice",
		"VS Goblin Scout",
		UDim2.fromOffset(120, 8),
		UDim2.fromOffset(120, 18),
		8,
		COLOR_GOLD,
		true,
		Enum.TextXAlignment.Center
	)
	noticeLbl.BackgroundTransparency = 0.25
	noticeLbl.BackgroundColor3 = Color3.fromRGB(18, 14, 29)
	noticeLbl.ZIndex = 8

	-- Popup Item Tooltip (HIDDEN when idle — shows only on tap/select, matches ref 18!)
	local ttFrame = makeBorderFrame(
		stageFrame,
		"TooltipOverlay",
		UDim2.fromOffset(12, 8),
		UDim2.fromOffset(Constants.VIRTUAL_WIDTH - 24, INSP_H - 16),
		Color3.fromRGB(20, 15, 34),
		COLOR_GOLD,
		2,
		28
	)
	ttFrame.Active = true
	ttFrame.Visible = false
	tooltipOverlay = ttFrame

	local ttHdr = Instance.new("Frame")
	ttHdr.Name = "Header"
	ttHdr.Position = UDim2.fromOffset(0, 0)
	ttHdr.Size = UDim2.fromOffset(336, 32)
	ttHdr.BackgroundColor3 = Color3.fromRGB(76, 29, 149)
	ttHdr.BorderSizePixel = 0
	ttHdr.ZIndex = 29
	ttHdr.Parent = ttFrame
	tooltipHeaderBg = ttHdr

	inspTitleLabel = makeLabel(
		ttHdr,
		"InspTitle",
		"Item Name",
		UDim2.fromOffset(10, 2),
		UDim2.fromOffset(278, 28),
		14,
		COLOR_TEXT_MAIN,
		true
	)
	inspTitleLabel.ZIndex = 30
	inspTitleLabel.TextScaled = true
	local titleSize = Instance.new("UITextSizeConstraint")
	titleSize.MaxTextSize = 13
	titleSize.MinTextSize = 9
	titleSize.Parent = inspTitleLabel
	local close = Instance.new("TextButton")
	close.Name = "CloseItemInfo"
	close.Size = UDim2.fromOffset(40, 36)
	close.Position = UDim2.fromOffset(296, 0)
	close.BackgroundColor3 = Color3.fromRGB(43, 24, 68)
	close.BorderSizePixel = 0
	close.Text = "×"
	close.Font = Enum.Font.GothamBold
	close.TextSize = 25
	close.TextColor3 = COLOR_TEXT_MAIN
	close.ZIndex = 35
	close.Parent = ttFrame
	closeInfo = close

	-- 4 Stat Chips (DMG / CD / HASTE / CRIT) matching ref 18
	local chipW = 78
	local chipSpecs = {
		{ x = 8, lbl = "DMG", color = Color3.fromRGB(74, 222, 128) },
		{ x = 90, lbl = "CD", color = Color3.fromRGB(56, 189, 248) },
		{ x = 172, lbl = "HASTE", color = Color3.fromRGB(250, 204, 21) },
		{ x = 254, lbl = "CRIT", color = Color3.fromRGB(248, 113, 113) },
	}
	local chipValLabels: { TextLabel } = {}
	for i = 1, #chipSpecs do
		local cs = chipSpecs[i]
		local chip = makeBorderFrame(
			ttFrame,
			"Chip_" .. cs.lbl,
			UDim2.fromOffset(cs.x, 38),
			UDim2.fromOffset(chipW, 24),
			Color3.fromRGB(32, 26, 54),
			COLOR_GRID_LINE,
			1,
			29
		)
		local vLbl = makeLabel(
			chip,
			"V",
			cs.lbl .. " —",
			UDim2.fromOffset(2, 0),
			UDim2.fromOffset(chipW - 4, 24),
			11,
			cs.color,
			true,
			Enum.TextXAlignment.Center
		)
		vLbl.ZIndex = 30
		chipValLabels[i] = vLbl
	end
	tooltipDmgLbl = chipValLabels[1]
	tooltipCdLbl = chipValLabels[2]
	tooltipHasteLbl = chipValLabels[3]
	tooltipCritLbl = chipValLabels[4]

	inspMetaLabel = makeLabel(
		ttFrame,
		"InspMeta",
		"",
		UDim2.fromOffset(10, 64),
		UDim2.fromOffset(316, 16),
		11,
		COLOR_TEXT_MUTED,
		false
	)
	inspMetaLabel.ZIndex = 30
	local statsLbl = makeLabel(
		ttFrame,
		"InspStats",
		"",
		UDim2.fromOffset(10, 82),
		UDim2.fromOffset(316, 16),
		11,
		COLOR_TEXT_MAIN,
		true
	)
	statsLbl.ZIndex = 30
	inspStatsLabel = statsLbl
	inspRecipeLabel = makeLabel(
		ttFrame,
		"InspRecipe",
		"",
		UDim2.fromOffset(10, 100),
		UDim2.fromOffset(316, 16),
		11,
		Color3.fromRGB(34, 211, 238),
		true
	)
	inspRecipeLabel.ZIndex = 30

	local ttFoot = Instance.new("Frame")
	ttFoot.Name = "TagFooter"
	ttFoot.Position = UDim2.fromOffset(0, 118)
	ttFoot.Size = UDim2.fromOffset(Constants.VIRTUAL_WIDTH - 24, 18)
	ttFoot.BackgroundColor3 = Color3.fromRGB(36, 22, 62)
	ttFoot.BorderSizePixel = 0
	ttFoot.ZIndex = 29
	ttFoot.Parent = ttFrame
	tooltipTagLbl = makeLabel(
		ttFoot,
		"Tags",
		"Tags: —",
		UDim2.fromOffset(10, 0),
		UDim2.fromOffset(316, 18),
		8,
		Color3.fromRGB(216, 180, 254),
		true
	)
	tooltipTagLbl.ZIndex = 30

	-- 3. Stitched Dark-Plum Leather Backpack Casing (224 px, matches ref 17)
	local bagPanel = makeBorderFrame(
		root,
		"HeroBagPanel",
		UDim2.fromOffset(0, BAG_Y),
		UDim2.fromOffset(Constants.VIRTUAL_WIDTH, BAG_H),
		Color3.fromRGB(48, 30, 52),
		COLOR_OUTLINE,
		2,
		3
	)
	bagPanelRef = bagPanel
	bagPanel.BackgroundColor3 = Color3.fromRGB(22, 16, 36)
	local lid = makeBorderFrame(
		bagPanel,
		"LeatherLid",
		UDim2.fromOffset(24, 3),
		UDim2.fromOffset(302, 36),
		Color3.fromRGB(57, 34, 66),
		Color3.fromRGB(129, 78, 103),
		2,
		3
	)
	Figures.trim(lid, 302, 36)
	petEnergyLbl = makeLabel(
		bagPanel,
		"PetEnergy",
		"◆ 5/5",
		UDim2.fromOffset(39, 8),
		UDim2.fromOffset(58, 26),
		12,
		hexToColor3("#38BDF8"),
		true
	)
	petEnergyLbl.ZIndex = 6

	for p = 1, 3 do
		local btn = Instance.new("TextButton")
		btn.Name = "PetSlot_" .. p
		btn.Position = UDim2.fromOffset(93 + (p - 1) * 53, 3)
		btn.Size = UDim2.fromOffset(50, 34)
		btn.Font = Enum.Font.Code
		btn.TextSize = 9
		btn.TextColor3 = COLOR_GOLD
		btn.Text = "-"
		btn.ZIndex = 5
		btn.Parent = bagPanel
		UITheme.styleBevel(btn, "AccentPurple")
		petButtons[p] = btn
	end
	local storageHeader = makeLabel(
		bagPanel,
		"StorageHeader",
		"STORAGE",
		UDim2.fromOffset(STORAGE_LOCAL_X - 4, 10),
		UDim2.fromOffset(STORAGE_W, 22),
		8,
		COLOR_TEXT_MUTED,
		true,
		Enum.TextXAlignment.Center
	)
	storageHeader.ZIndex = 6

	for row = 1, Constants.GRID_MAX_ROWS do
		for col = 1, Constants.GRID_MAX_COLS do
			local idx = GridMath.toRowMajorIndex(col, row)
			local px = math.round(GRID_LOCAL_X + (col - 1) * CELL_SIZE)
			local py = math.round(GRID_LOCAL_Y + (row - 1) * CELL_SIZE)
			gridCellFrames[idx] = makeBorderFrame(
				bagPanel,
				"Cell_" .. tostring(idx),
				UDim2.fromOffset(px, py),
				UDim2.fromOffset(CELL_SIZE, CELL_SIZE),
				COLOR_UNLOCKED_CELL,
				COLOR_GRID_LINE,
				1,
				4
			)
		end
	end

	for _, cell in gridCellFrames do
		Skin.grid(cell)
	end
	local storageBox, sStroke = makeBorderFrame(
		bagPanel,
		"SideStorageBox",
		UDim2.fromOffset(STORAGE_LOCAL_X, GRID_LOCAL_Y),
		UDim2.fromOffset(STORAGE_W, STORAGE_H),
		COLOR_STORAGE_BG,
		COLOR_GRID_LINE,
		2,
		4
	)
	storageBox.ClipsDescendants = true
	sStroke.Color = Color3.fromRGB(105, 76, 110)
	storageStroke = sStroke

	for i = 1, 14 do
		local stripe = Instance.new("Frame")
		stripe.AnchorPoint = Vector2.new(0.5, 0.5)
		stripe.Size = UDim2.fromOffset(120, 3)
		stripe.Position = UDim2.fromOffset(32, (i - 2) * 16)
		stripe.Rotation = -28
		stripe.BackgroundColor3 = COLOR_STORAGE_STRIPE
		stripe.BackgroundTransparency = 0.55
		stripe.BorderSizePixel = 0
		stripe.ZIndex = 4
		stripe.Parent = storageBox
	end

	local items = Instance.new("Frame")
	items.Name = "ItemsLayer"
	items.Size = UDim2.fromOffset(Constants.VIRTUAL_WIDTH, Constants.VIRTUAL_HEIGHT)
	items.BackgroundTransparency = 1
	items.ZIndex = 12
	items.Parent = root
	itemsLayer = items

	local overlay = Instance.new("Frame")
	overlay.Name = "PoolOverlay"
	overlay.Size = UDim2.fromOffset(Constants.VIRTUAL_WIDTH, Constants.VIRTUAL_HEIGHT)
	overlay.BackgroundTransparency = 1
	overlay.ZIndex = 20
	overlay.Parent = root
	poolOverlayRef = overlay

	-- Pre-allocated Post-Battle Deferred Merge Flash Banner (zero churn)
	local mBanner = makeBorderFrame(
		root,
		"MergeCalloutBanner",
		UDim2.fromOffset(26, BAG_Y + 96),
		UDim2.fromOffset(Constants.VIRTUAL_WIDTH - 52, 42),
		Color3.fromRGB(36, 20, 62),
		Color3.fromRGB(254, 240, 138),
		2,
		34
	)
	mBanner.BackgroundTransparency = 0.06
	mBanner.Visible = false
	mergeBannerRef = mBanner
	mergeBannerLbl = makeLabel(
		mBanner,
		"MergeText",
		"MERGED!",
		UDim2.fromOffset(8, 0),
		UDim2.fromOffset(Constants.VIRTUAL_WIDTH - 68, 42),
		12,
		Color3.fromRGB(254, 240, 138),
		true,
		Enum.TextXAlignment.Center
	)
	mergeBannerLbl.ZIndex = 35
	mergeBannerLbl.TextWrapped = true

	-- 4. Pedestal Shop Counter (152 px, matches ref 17)
	local shopFrame = makeBorderFrame(
		root,
		"ShopPanel",
		UDim2.fromOffset(0, SHOP_Y),
		UDim2.fromOffset(Constants.VIRTUAL_WIDTH, SHOP_H),
		Color3.fromRGB(34, 22, 30),
		COLOR_OUTLINE,
		2,
		2
	)
	shopFrameRef = shopFrame
	local shopWall = Instance.new("Frame")
	shopWall.Position = UDim2.fromOffset(0, 0)
	shopWall.Size = UDim2.fromOffset(Constants.VIRTUAL_WIDTH, 76)
	shopWall.BackgroundColor3 = Color3.fromRGB(48, 30, 34)
	shopWall.BorderSizePixel = 0
	shopWall.ZIndex = 2
	shopWall.Parent = shopFrame
	local counterEdge = Instance.new("Frame")
	counterEdge.Position = UDim2.fromOffset(0, 74)
	counterEdge.Size = UDim2.fromOffset(Constants.VIRTUAL_WIDTH, 4)
	counterEdge.BackgroundColor3 = Color3.fromRGB(88, 62, 54)
	counterEdge.BorderSizePixel = 0
	counterEdge.ZIndex = 2
	counterEdge.Parent = shopFrame

	for s = 1, 4 do
		local sx = 10 + (s - 1) * 86
		local plat, st = makeBorderFrame(
			shopFrame,
			"ShopSlot_" .. tostring(s),
			UDim2.fromOffset(sx, 10),
			UDim2.fromOffset(82, 104),
			Color3.fromRGB(42, 34, 58),
			COLOR_GRID_LINE,
			1,
			3
		)
		-- Raised stone pedestal shelf inside each slot
		local shelfTop = Instance.new("Frame")
		shelfTop.Position = UDim2.fromOffset(2, 54)
		shelfTop.Size = UDim2.fromOffset(78, 12)
		shelfTop.BackgroundColor3 = Color3.fromRGB(92, 86, 118)
		shelfTop.BorderSizePixel = 0
		shelfTop.ZIndex = 3
		shelfTop.Parent = plat
		local shelfFront = Instance.new("Frame")
		shelfFront.Position = UDim2.fromOffset(2, 66)
		shelfFront.Size = UDim2.fromOffset(78, 6)
		shelfFront.BackgroundColor3 = Color3.fromRGB(48, 44, 68)
		shelfFront.BorderSizePixel = 0
		shelfFront.ZIndex = 3
		shelfFront.Parent = plat
		local saleBadge = makeLabel(
			plat,
			"Sale",
			"SALE",
			UDim2.fromOffset(4, 3),
			UDim2.fromOffset(32, 13),
			8,
			COLOR_TEXT_MAIN,
			true,
			Enum.TextXAlignment.Center
		)
		saleBadge.BackgroundTransparency = 0
		saleBadge.BackgroundColor3 = COLOR_SELL_BG
		saleBadge.ZIndex = 5
		saleBadge.Visible = false
		local nameLbl = makeLabel(
			plat,
			"Name",
			"—",
			UDim2.fromOffset(4, 18),
			UDim2.fromOffset(74, 34),
			9,
			COLOR_TEXT_MAIN,
			true,
			Enum.TextXAlignment.Center
		)
		nameLbl.TextWrapped = true
		local sizeLbl = makeLabel(
			plat,
			"Size",
			"",
			UDim2.fromOffset(4, 52),
			UDim2.fromOffset(74, 16),
			8,
			COLOR_TEXT_MUTED,
			true,
			Enum.TextXAlignment.Center
		)

		local buyBtn = Instance.new("TextButton")
		buyBtn.Name = "BuyBtn"
		buyBtn.Position = UDim2.fromOffset(4, 72)
		buyBtn.Size = UDim2.fromOffset(43, 32)
		buyBtn.BackgroundColor3 = Color3.fromRGB(161, 98, 7)
		buyBtn.BorderSizePixel = 0
		buyBtn.Font = Enum.Font.Code
		buyBtn.TextSize = 10
		buyBtn.TextColor3 = COLOR_TEXT_MAIN
		buyBtn.Text = "0G"
		buyBtn.ZIndex = 5
		buyBtn.Parent = plat

		local lockBtn = Instance.new("TextButton")
		lockBtn.Name = "LockBtn"
		lockBtn.Position = UDim2.fromOffset(49, 72)
		lockBtn.Size = UDim2.fromOffset(32, 32)
		lockBtn.BackgroundColor3 = COLOR_UNLOCKED_CELL
		lockBtn.BorderSizePixel = 0
		lockBtn.Font = Enum.Font.Code
		lockBtn.TextSize = 15
		lockBtn.TextColor3 = COLOR_TEXT_MUTED
		lockBtn.Text = "—"
		lockBtn.ZIndex = 5
		lockBtn.Parent = plat

		plat.BackgroundTransparency = 1
		st.Transparency = 1
		local icon = Instance.new("Frame")
		icon.Name = "Merchandise"
		icon.Position = UDim2.fromOffset(19, 1)
		icon.Size = UDim2.fromOffset(44, 44)
		icon.BackgroundTransparency = 1
		icon.ZIndex = 4
		icon.Parent = plat
		nameLbl.Position = UDim2.fromOffset(1, 40)
		nameLbl.Size = UDim2.fromOffset(80, 15)
		nameLbl.TextSize = 10
		nameLbl.TextScaled = true
		local limit = Instance.new("UITextSizeConstraint")
		limit.MinTextSize = 7
		limit.MaxTextSize = 10
		limit.Parent = nameLbl
		nameLbl.ZIndex = 5
		sizeLbl.ZIndex = 5
		sizeLbl.TextColor3 = COLOR_TEXT_MAIN
		shelfTop.Position = UDim2.fromOffset(5, 55)
		shelfTop.Size = UDim2.fromOffset(72, 12)
		local lip = Instance.new("UIStroke")
		lip.Color = Color3.fromRGB(106, 93, 128)
		lip.Parent = shelfTop
		buyBtn.Font = Enum.Font.GothamBold
		buyBtn.TextSize = 13
		buyBtn.TextColor3 = COLOR_GOLD
		shopSlotUIs[s] = {
			icon = icon,
			shelf = shelfTop,
			frame = plat,
			stroke = st,
			nameLbl = nameLbl,
			sizeLbl = sizeLbl,
			saleBadge = saleBadge,
			buyBtn = buyBtn,
			lockBtn = lockBtn,
		}
	end

	shopWeightsLbl = makeLabel(
		shopFrame,
		"Weights",
		"80% / 20% / 0% / 0%",
		UDim2.fromOffset(12, 120),
		UDim2.fromOffset(228, 24),
		11,
		COLOR_TEXT_MUTED,
		true
	)

	local rerollBtn = Instance.new("TextButton")
	rerollBtn.Name = "RerollButton"
	rerollBtn.Position = UDim2.fromOffset(252, 118)
	rerollBtn.Size = UDim2.fromOffset(96, 31)
	rerollBtn.BackgroundColor3 = Color3.fromRGB(49, 46, 129)
	rerollBtn.BorderSizePixel = 0
	rerollBtn.Font = Enum.Font.GothamBold
	rerollBtn.TextSize = 12
	rerollBtn.TextColor3 = COLOR_GOLD
	rerollBtn.Text = "REROLL 1G"
	rerollBtn.ZIndex = 5
	rerollBtn.Parent = shopFrame
	UITheme.styleBevel(rerollBtn, "AccentPurple")
	rerollButton = rerollBtn

	-- Shop Drag-to-Sell Overlay (pre-allocated, shown when dragging an owned item)
	local sellOv, sellSt = makeBorderFrame(
		shopFrame,
		"ShopSellOverlay",
		UDim2.fromOffset(6, 6),
		UDim2.fromOffset(Constants.VIRTUAL_WIDTH - 12, SHOP_H - 12),
		Color3.fromRGB(108, 22, 42),
		Color3.fromRGB(244, 63, 94),
		2,
		14
	)
	sellOv.BackgroundTransparency = 0.18
	sellOv.Visible = false
	shopSellOverlay = sellOv
	shopSellStroke = sellSt
	shopSellLabel = makeLabel(
		sellOv,
		"SellText",
		"DRAG HERE TO SELL",
		UDim2.fromOffset(0, 0),
		UDim2.fromOffset(Constants.VIRTUAL_WIDTH - 12, SHOP_H - 12),
		14,
		COLOR_TEXT_MAIN,
		true,
		Enum.TextXAlignment.Center
	)
	shopSellLabel.ZIndex = 15

	-- 5. Footer (76 px, centered Gold pill above START BATTLE, flanked by ROTATE / BOOK)
	local footer = makeBorderFrame(
		root,
		"Footer",
		UDim2.fromOffset(0, FOOTER_Y),
		UDim2.fromOffset(Constants.VIRTUAL_WIDTH, FOOTER_H),
		Color3.fromRGB(20, 15, 32),
		COLOR_OUTLINE,
		2,
		5
	)
	footerFrameRef = footer
	local goldPill = makeBorderFrame(
		footer,
		"GoldPill",
		UDim2.fromOffset(132, 2),
		UDim2.fromOffset(96, 18),
		Color3.fromRGB(36, 26, 52),
		COLOR_GOLD,
		1,
		6
	)
	goldLbl = makeLabel(
		goldPill,
		"Gold",
		"GOLD: 8",
		UDim2.fromOffset(0, 0),
		UDim2.fromOffset(96, 18),
		13,
		COLOR_GOLD,
		true,
		Enum.TextXAlignment.Center
	)
	goldLbl.ZIndex = 7

	local rotBtn = Instance.new("TextButton")
	rotBtn.Name = "RotateButton"
	rotBtn.Position = UDim2.fromOffset(14, 22)
	rotBtn.Size = UDim2.fromOffset(56, 46)
	rotBtn.BackgroundColor3 = COLOR_UNLOCKED_CELL
	rotBtn.BorderSizePixel = 0
	rotBtn.Font = Enum.Font.GothamBold
	rotBtn.TextSize = 11
	rotBtn.TextColor3 = COLOR_TEXT_MAIN
	rotBtn.Text = "ROTATE"
	rotBtn.ZIndex = 6
	rotBtn.Parent = footer
	UITheme.styleBevel(rotBtn, "SecondaryStone")
	rotateButton = rotBtn

	local startBtn = Instance.new("TextButton")
	startBtn.Name = "StartBattleButton"
	startBtn.Position = UDim2.fromOffset(82, 22)
	startBtn.Size = UDim2.fromOffset(196, 48)
	startBtn.BackgroundColor3 = COLOR_ACTION_BG
	startBtn.BorderSizePixel = 0
	startBtn.Text = ""
	startBtn.AutoButtonColor = false
	startBtn.ZIndex = 6
	startBtn.Parent = footer
	local rim = Instance.new("UIStroke")
	rim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	rim.Color = COLOR_GOLD
	rim.Thickness = 2
	rim.Parent = startBtn
	local band = Instance.new("Frame")
	band.BackgroundColor3 = Color3.fromRGB(28, 21, 48)
	band.BorderSizePixel = 0
	band.Size = UDim2.fromScale(1, 0.48)
	band.ZIndex = 7
	band.Parent = startBtn
	local badge = Instance.new("Frame")
	badge.Size = UDim2.fromOffset(30, 30)
	badge.BackgroundTransparency = 1
	badge.Position = UDim2.fromOffset(6, 9)
	badge.ZIndex = 8
	badge.Parent = startBtn
	Figures.icon(badge, "tempered_longsword")
	startBtn.Text = ""
	startBattleButton = startBtn
	startBattleLabel = makeLabel(
		startBtn,
		"StartLabel",
		"START\nBATTLE",
		UDim2.fromOffset(0, 0),
		UDim2.fromOffset(196, 48),
		14,
		COLOR_TEXT_MAIN,
		true,
		Enum.TextXAlignment.Center
	)
	startBattleLabel.ZIndex = 8
	startBattleLabel.Size = UDim2.fromOffset(134, 44)
	startBattleLabel.Position = UDim2.fromOffset(34, 2)
	startBattleLabel.TextSize = 17
	startBattleLabel.TextScaled = true
	local cap = Instance.new("UITextSizeConstraint")
	cap.MaxTextSize = 17
	cap.Parent = startBattleLabel
	startBattleLabel.Font = Enum.Font.GothamBlack
	startBattleLabel.TextStrokeColor3 = COLOR_OUTLINE
	startBattleLabel.TextStrokeTransparency = 0.25

	local cBtn = Instance.new("TextButton")
	cBtn.Name = "CodexButton"
	cBtn.Position = UDim2.fromOffset(290, 22)
	cBtn.Size = UDim2.fromOffset(56, 46)
	cBtn.BackgroundColor3 = Color3.fromRGB(76, 29, 149)
	cBtn.BorderSizePixel = 0
	cBtn.Font = Enum.Font.GothamBold
	cBtn.TextSize = 11
	cBtn.TextColor3 = COLOR_TEXT_MAIN
	cBtn.Text = "CODEX"
	cBtn.ZIndex = 6
	cBtn.Parent = footer
	UITheme.styleBevel(cBtn, "AccentPurple")
	codexButton = cBtn

	-- Pre-allocated pooled Shop Drag-to-Buy ghost (max 4 footprint cells, Zero Instance Churn)
	local ghostContainer = Instance.new("Frame")
	ghostContainer.Name = "ShopDragGhost"
	ghostContainer.BackgroundTransparency = 1
	ghostContainer.BorderSizePixel = 0
	ghostContainer.ZIndex = 36
	ghostContainer.Visible = false
	ghostContainer.Parent = items
	local ghostBlocks: { Frame } = {}
	for i = 1, 4 do
		local blk = Instance.new("Frame")
		blk.Name = "GBlock_" .. tostring(i)
		blk.Size = UDim2.fromOffset(CELL_SIZE - 2, CELL_SIZE - 2)
		blk.BackgroundColor3 = COLOR_GOLD
		blk.BackgroundTransparency = 0.2
		blk.BorderSizePixel = 0
		blk.ZIndex = 37
		blk.Visible = false
		blk.Parent = ghostContainer
		Skin.item(blk)
		ghostBlocks[i] = blk
	end
	local ghostLabel = Instance.new("TextLabel")
	ghostLabel.Name = "GTag"
	ghostLabel.BackgroundTransparency = 1
	ghostLabel.Size = UDim2.fromOffset(CELL_SIZE - 2, CELL_SIZE - 2)
	ghostLabel.Font = Enum.Font.Code
	ghostLabel.TextSize = 9
	ghostLabel.TextColor3 = COLOR_TEXT_MAIN
	ghostLabel.TextStrokeColor3 = COLOR_OUTLINE
	ghostLabel.TextStrokeTransparency = 0.2
	ghostLabel.ZIndex = 38
	ghostLabel.Parent = ghostContainer
	shopGhostEntry = { container = ghostContainer, blocks = ghostBlocks, label = ghostLabel }

	HeroBagPanel.SetBackpackTier("Base")
	return overlay
end

-- Shrink merchandise toward its pedestal before the shop leaves.
function HeroBagPanel.SetMarketTravel(progress: number)
	for i, ui in shopSlotUIs do
		local amount = math.clamp(progress * 1.24 - (i - 1) * 0.08, 0, 1)
		local size = math.round(44 * (1 - amount * amount))
		ui.icon.Position = UDim2.fromOffset(math.round(41 - size / 2), 45 - size)
		ui.icon.Size = UDim2.fromOffset(size, size)
		ui.nameLbl.TextTransparency = amount
		ui.sizeLbl.TextTransparency = amount
		ui.saleBadge.TextTransparency = amount
		ui.saleBadge.BackgroundTransparency = amount
	end
end
function HeroBagPanel.GetGridOriginVirtual(): Vector2
	return GRID_ORIGIN_VIRTUAL
end

function HeroBagPanel.GetStorageRectVirtual(): (Vector2, Vector2)
	return STORAGE_ORIGIN_VIRTUAL, STORAGE_SIZE_VIRTUAL
end

function HeroBagPanel.GetSellZoneRectVirtual(): (Vector2, Vector2)
	return Vector2.new(100, FOOTER_Y + 16), Vector2.new(182, 50)
end

function HeroBagPanel.GetShopPanelRectVirtual(): (Vector2, Vector2)
	return Vector2.new(0, SHOP_Y), Vector2.new(Constants.VIRTUAL_WIDTH, SHOP_H)
end

function HeroBagPanel.HitTestShopSlot(virtualPos: Vector2): number?
	-- Upper card area above the Buy/Lock buttons (y: SHOP_Y + 10 .. SHOP_Y + 78)
	if virtualPos.Y < SHOP_Y + 10 or virtualPos.Y > SHOP_Y + 78 then
		return nil
	end
	for s = 1, 4 do
		local sx = 10 + (s - 1) * 86
		if virtualPos.X >= sx and virtualPos.X <= sx + 82 then
			return s
		end
	end
	return nil
end

function HeroBagPanel.RenderShopGhost(
	configId: string,
	virtualX: number,
	virtualY: number,
	rotation: number,
	cellSize: number
)
	local entry = shopGhostEntry
	if entry == nil then
		return
	end
	local cfg = ItemCatalog.get(configId)
	local rotated = GridMath.rotateOffsets(cfg.footprint, rotation)
	local rarityColor = hexToColor3(Constants.RARITY_HEX[cfg.rarity] or Constants.RARITY_HEX.Common)
	local blockDim = cellSize

	entry.container.Position = UDim2.fromOffset(math.round(virtualX), math.round(virtualY))
	for i = 1, #entry.blocks do
		local blk = entry.blocks[i]
		if i <= #rotated then
			local off = rotated[i]
			blk.Size = UDim2.fromOffset(blockDim, blockDim)
			blk.Position = UDim2.fromOffset(math.round(off.col * cellSize), math.round(off.row * cellSize))
			Skin.outline(blk, rotated, i, rarityColor, true)
			blk.Visible = true
		else
			blk.Visible = false
		end
	end
	entry.label.Size = UDim2.fromOffset(blockDim, blockDim)
	entry.label.TextSize = if cellSize <= 18 then 7 else 9
	entry.label.Text = ""
	Figures.icon(entry.label, cfg.id)
	Skin.art(entry.label, rotated, cellSize, rotation, false)
	entry.container.Visible = true
end

function HeroBagPanel.HideShopGhost()
	if shopGhostEntry ~= nil then
		shopGhostEntry.container.Visible = false
	end
end

function HeroBagPanel.GetShopSlotCenterVirtual(slotIndex: number): Vector2
	local sx = 10 + (slotIndex - 1) * 86
	return Vector2.new(sx + 41, SHOP_Y + 33)
end

function HeroBagPanel.GetCellSize(): number
	return CELL_SIZE
end

function HeroBagPanel.GetStorageCellSize(): number
	return STORAGE_CELL_SIZE
end

function HeroBagPanel.SetStorageHighlight(active: boolean)
	if storageStroke ~= nil then
		storageStroke.Color = if active then COLOR_BUFF_GREEN else COLOR_GRID_LINE
	end
end

function HeroBagPanel.SetBackpackTier(tierId: BackpackTierId)
	currentTier = tierId
	local def = BackpackTiers.getTier(tierId)

	if tierButton ~= nil then
		tierButton.Text = string.upper(tierId) .. " • " .. def.unlockedCount
		tierButton.TextColor3 = if def.unlockedCount == 48
			then COLOR_GOLD
			elseif def.unlockedCount == 36 then Color3.fromRGB(96, 224, 255)
			else COLOR_TEXT_MAIN
	end
	for row = 1, Constants.GRID_MAX_ROWS do
		for col = 1, Constants.GRID_MAX_COLS do
			local idx = GridMath.toRowMajorIndex(col, row)
			local cell = gridCellFrames[idx]
			if cell ~= nil then
				Skin.apply(cell, idx, def.mask, def.unlockedCount)
				local st = cell:FindFirstChildOfClass("UIStroke")
				if def.mask[idx] then
					local isAlt = (row + col) % 2 == 1
					cell.BackgroundColor3 = if isAlt then COLOR_UNLOCKED_ALT else COLOR_UNLOCKED_CELL
					cell.BackgroundTransparency = 0
					if st ~= nil then
						st.Color = COLOR_UNLOCKED_BORDER
						st.Transparency = 0
					end
				else
					cell.BackgroundColor3 = COLOR_LOCKED_CELL
					cell.BackgroundTransparency = 1
					if st ~= nil then
						st.Color = COLOR_LOCKED_BORDER
						st.Transparency = 1
					end
				end
			end
		end
	end
end

function HeroBagPanel.GetBackpackTier(): BackpackTierId
	return currentTier
end

function HeroBagPanel.SetDraggingMode(isDragging: boolean, sellValue: number?, isShopBuy: boolean?)
	local btn = startBattleButton
	local lbl = startBattleLabel
	if btn ~= nil and lbl ~= nil then
		if isDragging and isShopBuy then
			btn.BackgroundColor3 = Color3.fromRGB(49, 46, 129)
			lbl.Text = "DROP ON BAG TO BUY"
		elseif isDragging then
			btn.BackgroundColor3 = COLOR_SELL_BG
			lbl.Text = if sellValue ~= nil then string.format("Drag to Sell +%dG", sellValue) else "Drag to Sell"
		else
			btn.BackgroundColor3 = COLOR_ACTION_BG
			lbl.Text = "START\nBATTLE"
		end
	end

	if shopSellOverlay ~= nil then
		local showSell = isDragging and not isShopBuy
		shopSellOverlay.Visible = showSell
		if showSell and shopSellLabel ~= nil then
			shopSellLabel.Text = if sellValue ~= nil
				then string.format("DRAG HERE TO SELL  +%dG", sellValue)
				else "DRAG HERE TO SELL"
		end
		if showSell and shopSellStroke ~= nil then
			shopSellStroke.Color = Color3.fromRGB(251, 113, 133)
		end
	end
end

function HeroBagPanel.ApplyRunMeta(state: any)
	table.clear(linkedResults)
	for _, pair in ipairs(state.lockedPairs or {}) do
		linkedResults[pair.uidA] = pair.resultId
		linkedResults[pair.uidB] = pair.resultId
	end
	balance = state.gold or 0
	if stageTitleLbl ~= nil then
		stageTitleLbl.Text = tostring(state.chapterId or 1) .. " " .. tostring(state.chapterName or "OVERGROWN FOREST")
	end
	if roundBadgeLbl ~= nil then
		roundBadgeLbl.Text = string.format("%d/%d", state.round or 1, state.totalRounds or 12)
	end
	if heartsLbl ~= nil then
		local h = math.max(0, state.hearts or 0)
		heartsLbl.Text = string.rep("♥", h) .. string.rep("♡", math.max(0, 3 - h))
	end
	if goldLbl ~= nil then
		goldLbl.Text = string.format("GOLD: %d", state.gold or 0)
	end
	equippedPets = state.pets or {}
	for i, btn in petButtons do
		local id = equippedPets[i]
		btn.BackgroundColor3 = if id then Color3.fromRGB(86, 49, 129) else Color3.fromRGB(44, 30, 61)
		btn.Text = if id == "mimic"
			then "MIMIC\n1 EN"
			elseif id == "phoenix" then (if state.phoenixArmed then "PHOENIX\nREADY" else "PHOENIX\n3 EN")
			elseif id then string.upper(string.sub(id, 1, 8))
			else "-"
	end
	if petEnergyLbl ~= nil then
		petEnergyLbl.Text = string.format("◆ %d/%d", state.petEnergy or 0, state.petEnergyMax or 5)
	end
	if rerollButton ~= nil then
		rerollButton.Text = string.format("REROLL %dG", state.rerollCost or 1)
	end
	if shopWeightsLbl ~= nil and state.shopWeights ~= nil then
		local w = state.shopWeights
		shopWeightsLbl.Text = string.format("C %d%%  U %d%%  R %d%%", w.Common + w.Epic, w.Uncommon, w.Rare)
	end
	if stageEnemyNameLbl ~= nil and state.enemyName ~= nil then
		stageEnemyNameLbl.Text = tostring(state.enemyName)
	end
	if noticeLbl ~= nil then
		noticeLbl.Visible = state.lastMergeNotice ~= nil
		if state.lastMergeNotice ~= nil then
			noticeLbl.Text = tostring(state.lastMergeNotice)
		else
			noticeLbl.Text = ""
		end
	end
	if startBattleButton ~= nil and startBattleLabel ~= nil then
		if state.phase == "Defeat" and not state.reviveUsed and state.gemsAvailable >= 100 then
			startBattleButton.BackgroundColor3 = Color3.fromRGB(153, 27, 27)
			startBattleLabel.Text = "REVIVE (100 GEMS)"
		elseif state.phase == "Victory" or state.phase == "Defeat" then
			startBattleButton.BackgroundColor3 = Color3.fromRGB(91, 33, 182)
			startBattleLabel.Text = if game:GetService("RunService"):IsStudio() then "NEW RUN" else "RETURN TO LOBBY"
		else
			startBattleButton.BackgroundColor3 = COLOR_ACTION_BG
			startBattleLabel.Text = "START\nBATTLE"
		end
	end

	-- Update 4 Shop Slots
	local slots: { ShopSlotView } = state.shopSlots or {}
	for i = 1, 4 do
		local ui = shopSlotUIs[i]
		local data = slots[i]
		if ui ~= nil then
			if data == nil or data.sold or data.configId == nil then
				ui.icon.Visible = false
				ui.nameLbl.Text = if data ~= nil and data.sold then "SOLD" else "—"
				ui.nameLbl.TextColor3 = COLOR_TEXT_MUTED
				ui.sizeLbl.Text = ""
				ui.saleBadge.Visible = false
				ui.buyBtn.Text = "—"
				ui.buyBtn.BackgroundColor3 = COLOR_LOCKED_CELL
				ui.lockBtn.Text = "—"
				ui.lockBtn.BackgroundColor3 = COLOR_UNLOCKED_CELL
				ui.lockBtn.TextColor3 = COLOR_TEXT_MUTED
				ui.stroke.Color = COLOR_GRID_LINE
				ui.stroke.Transparency = 1
				ui.shelf.BackgroundColor3 = COLOR_GRID_LINE
			else
				local cfg = ItemCatalog.get(data.configId)
				local bw, bh = GridMath.getBoundingSize(cfg.footprint)
				local rColor = hexToColor3(Constants.RARITY_HEX[cfg.rarity] or Constants.RARITY_HEX.Common)
				ui.icon.Visible = true
				Figures.icon(ui.icon, cfg.id)
				ui.shelf.BackgroundColor3 = rColor:Lerp(Color3.fromRGB(38, 31, 57), 0.58)
				ui.nameLbl.Text = cfg.name
				ui.nameLbl.TextColor3 = rColor
				ui.sizeLbl.Text = string.format("%dx%d", bw, bh)
				ui.saleBadge.Visible = data.isSale
				ui.buyBtn.Text = string.format("%dG", data.price)
				ui.buyBtn.TextColor3 = if balance >= data.price then COLOR_GOLD else Color3.fromRGB(255, 139, 120)
				ui.buyBtn.BackgroundColor3 = if (state.gold or 0) >= data.price
					then Color3.fromRGB(56, 49, 85)
					else COLOR_LOCKED_CELL
				ui.lockBtn.Text = if data.locked then "🔒" else "🔓"
				ui.lockBtn.BackgroundColor3 = if data.locked then Color3.fromRGB(91, 33, 182) else COLOR_UNLOCKED_CELL
				ui.lockBtn.TextColor3 = if data.locked then COLOR_GOLD else COLOR_TEXT_MUTED
				ui.stroke.Transparency = if data.locked then 0.2 else 1
				ui.stroke.Color = if data.locked then COLOR_GOLD else rColor
			end
		end
	end
end

function HeroBagPanel.RenderItemAtVirtual(
	item: ItemInstance,
	virtualX: number,
	virtualY: number,
	rotation: number,
	cellSize: number,
	isDragging: boolean,
	isSelected: boolean
)
	local config = ItemCatalog.get(item.configId)
	local entry = ensureItemVisual(item, config)
	positionItemVisual(
		entry,
		config,
		virtualX,
		virtualY,
		rotation,
		cellSize,
		if isDragging then 18 else 0,
		isSelected or isDragging
	)
end

function HeroBagPanel.RenderAll(
	items: { ItemInstance },
	_synergy: SynergyResult,
	selectedUid: string?,
	draggedUid: string?
)
	pruneRemovedVisuals(items)
	local storageOrder = 0
	for i = 1, #items do
		local item = items[i]
		if item.uid ~= draggedUid then
			local config = ItemCatalog.get(item.configId)
			local entry = ensureItemVisual(item, config)
			if item.inHoldingTray then
				storageOrder += 1
				local sx = item.storageX or 8
				local sy = item.storageY or ((storageOrder - 1) * 44 + 8)
				positionItemVisual(
					entry,
					config,
					STORAGE_ORIGIN_VIRTUAL.X + sx,
					STORAGE_ORIGIN_VIRTUAL.Y + sy,
					item.rotation,
					STORAGE_CELL_SIZE,
					storageOrder,
					item.uid == selectedUid
				)
			else
				local px = GRID_ORIGIN_VIRTUAL.X + (item.gridCol - 1) * CELL_SIZE
				local py = GRID_ORIGIN_VIRTUAL.Y + (item.gridRow - 1) * CELL_SIZE
				positionItemVisual(entry, config, px, py, item.rotation, CELL_SIZE, 0, item.uid == selectedUid)
			end
		end
	end
end

function HeroBagPanel.UpdateInspector(item: ItemInstance?, config: ItemConfig?, effectiveStats: EffectiveItemStats?)
	if tooltipOverlay == nil then
		return
	end
	if item == nil or config == nil then
		-- Hide tooltip when idle so the live Dark Forest Stage shines (matches ref 17)
		tooltipOverlay.Visible = false
		return
	end
	tooltipOverlay.Visible = true
	local rColor = hexToColor3(Constants.RARITY_HEX[config.rarity] or Constants.RARITY_HEX.Common)
	if tooltipHeaderBg ~= nil then
		tooltipHeaderBg.BackgroundColor3 = rColor:Lerp(Color3.fromRGB(49, 25, 85), 0.73)
	end
	local inShop = item.uid == "__shop_drag_preview__"
	local cost = if inShop
		then "Buy " .. item.actualPaidPrice .. "G"
		else "Sell +"
			.. (if item.isPermanentGear then 1 else math.max(1, math.floor(item.actualPaidPrice * 0.5)))
			.. "G"
	if inspTitleLabel then
		inspTitleLabel.Text = config.name .. "   •   " .. cost
		inspTitleLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
		inspTitleLabel.TextStrokeColor3 = COLOR_OUTLINE
		inspTitleLabel.TextStrokeTransparency = 0.2
	end
	local locationLabel = if inShop
		then "Shop"
		elseif item.inHoldingTray then "Storage (inactive)"
		else string.format("Grid (%d,%d)", item.gridCol, item.gridRow)
	if inspMetaLabel ~= nil then
		local w, h = GridMath.getBoundingSize(GridMath.rotateOffsets(config.footprint, item.rotation))
		inspMetaLabel.Text = string.format("%s   •   %d × %d   •   %s", config.rarity, w, h, locationLabel)
	end
	if tooltipTagLbl ~= nil then
		tooltipTagLbl.Text = "Tags: " .. table.concat(config.tags, " · ")
	end

	if effectiveStats ~= nil then
		local cdStr = if config.baseCooldownTicks > 0
			then string.format("%.2fs", effectiveStats.effectiveCooldownSec)
			elseif effectiveStats.activatedBySocket then "ACT"
			else "—"
		if tooltipDmgLbl ~= nil then
			tooltipDmgLbl.Text = string.format("DMG %d%%", math.round(effectiveStats.effectiveDamageCoeff * 100))
		end
		if tooltipCdLbl ~= nil then
			tooltipCdLbl.Text = "CD " .. cdStr
		end
		if tooltipHasteLbl ~= nil then
			tooltipHasteLbl.Text = string.format("HST +%d%%", math.round(effectiveStats.bonusHastePct * 100))
		end
		if tooltipCritLbl ~= nil then
			tooltipCritLbl.Text = string.format("CRT +%d%%", math.round(effectiveStats.bonusCritPct * 100))
		end
		if inspStatsLabel ~= nil then
			inspStatsLabel.Text = if effectiveStats.hasGreenBuff
				then "Synergy Buff ACTIVE!"
				else "Place near matching sockets"
			inspStatsLabel.TextColor3 = if effectiveStats.hasGreenBuff then COLOR_BUFF_GREEN else COLOR_TEXT_MAIN
		end
	else
		local baseCd = if config.baseCooldownTicks > 0
			then string.format("%.2fs", config.baseCooldownTicks * Constants.TICK_MS / 1000)
			else "—"
		if tooltipDmgLbl ~= nil then
			tooltipDmgLbl.Text = string.format("DMG %d%%", math.round((config.damageCoeff or 0) * 100))
		end
		if tooltipCdLbl ~= nil then
			tooltipCdLbl.Text = "CD " .. baseCd
		end
		if tooltipHasteLbl ~= nil then
			tooltipHasteLbl.Text = "HST +0%"
		end
		if tooltipCritLbl ~= nil then
			tooltipCritLbl.Text = "CRT +0%"
		end
		if inspStatsLabel ~= nil then
			local short = inShop and balance < item.actualPaidPrice
			inspStatsLabel.Text = if short
				then "Need " .. (item.actualPaidPrice - balance) .. " more gold"
				elseif inShop then "Drag to a free space or tap the price to buy"
				else "Stored • Inactive in battle"
			inspStatsLabel.TextColor3 = if short then Color3.fromRGB(255, 150, 115) else COLOR_TEXT_MAIN
		end
	end

	if inspRecipeLabel ~= nil then
		local recipes = RecipeCatalog.getRecipesUsing(config.id)
		local linked = linkedResults[item.uid]
		inspRecipeLabel.TextColor3 = if linked then COLOR_GOLD else Color3.fromRGB(34, 211, 238)
		if linked then
			inspRecipeLabel.Text = "Linked • After battle → " .. ItemCatalog.get(linked).name
		elseif #recipes > 0 then
			local r = recipes[1]
			local partnerId = if r.ingredients[1] == config.id then r.ingredients[2] else r.ingredients[1]
			inspRecipeLabel.Text =
				string.format("Merge: + %s -> %s", ItemCatalog.get(partnerId).name, ItemCatalog.get(r.resultId).name)
		else
			inspRecipeLabel.Text = "No further merges"
		end
	end
end

function HeroBagPanel.OnCloseInspector(cb: () -> ())
	if closeInfo then
		table.insert(connections, closeInfo.Activated:Connect(cb))
	end
end
function HeroBagPanel.OnRotateButtonActivated(cb: () -> ())
	if rotateButton ~= nil then
		table.insert(connections, rotateButton.Activated:Connect(cb))
	end
end

function HeroBagPanel.OnTierCycleActivated(cb: () -> ())
	if tierButton ~= nil then
		table.insert(connections, tierButton.Activated:Connect(cb))
	end
end

function HeroBagPanel.OnStartBattleActivated(cb: () -> ())
	if startBattleButton ~= nil then
		table.insert(connections, startBattleButton.Activated:Connect(cb))
	end
end

function HeroBagPanel.OnPetActivated(cb: (string) -> ())
	for i, button in petButtons do
		table.insert(
			connections,
			button.Activated:Connect(function()
				if equippedPets[i] then
					cb(equippedPets[i])
				end
			end)
		)
	end
end

function HeroBagPanel.OnCodexActivated(cb: () -> ())
	if codexButton ~= nil then
		table.insert(connections, codexButton.Activated:Connect(cb))
	end
end

function HeroBagPanel.OnSettingsActivated(cb: () -> ())
	if settingsButton ~= nil then
		table.insert(connections, settingsButton.Activated:Connect(cb))
	end
end

function HeroBagPanel.OnRerollActivated(cb: () -> ())
	if rerollButton ~= nil then
		table.insert(connections, rerollButton.Activated:Connect(cb))
	end
end

function HeroBagPanel.OnShopBuyActivated(cb: (slotIndex: number) -> ())
	for i = 1, #shopSlotUIs do
		local idx = i
		table.insert(
			connections,
			shopSlotUIs[i].buyBtn.Activated:Connect(function()
				cb(idx)
			end)
		)
	end
end

function HeroBagPanel.OnShopLockActivated(cb: (slotIndex: number) -> ())
	for i = 1, #shopSlotUIs do
		local idx = i
		table.insert(
			connections,
			shopSlotUIs[i].lockBtn.Activated:Connect(function()
				cb(idx)
			end)
		)
	end
end

local function cancelTransitions()
	transitionToken += 1
end
function HeroBagPanel.ResetLayoutPositions()
	cancelTransitions()
	if stageFrameRef ~= nil then
		stageFrameRef.Position = UDim2.fromOffset(0, INSP_Y)
	end
	if bagPanelRef ~= nil then
		bagPanelRef.Position = UDim2.fromOffset(0, BAG_Y)
	end
	if itemsLayer ~= nil then
		itemsLayer.Position = UDim2.fromOffset(0, 0)
	end
	if poolOverlayRef ~= nil then
		poolOverlayRef.Position = UDim2.fromOffset(0, 0)
	end
	if shopFrameRef ~= nil then
		shopFrameRef.Position = UDim2.fromOffset(0, SHOP_Y)
	end
	if footerFrameRef ~= nil then
		footerFrameRef.Position = UDim2.fromOffset(0, FOOTER_Y)
	end
	if mergeBannerRef ~= nil then
		mergeBannerRef.Visible = false
	end
end

function HeroBagPanel.ShowMerge(mergedNames: { string }?)
	cancelTransitions()
	local myToken = transitionToken
	if mergedNames ~= nil and #mergedNames > 0 and mergeBannerRef ~= nil and mergeBannerLbl ~= nil then
		mergeBannerLbl.Text = "★ MERGED: " .. table.concat(mergedNames, ", ")
		mergeBannerRef.Visible = true
		task.delay(1.4, function()
			if transitionToken ~= myToken then
				return
			end
			if mergeBannerRef ~= nil then
				mergeBannerRef.Visible = false
			end
		end)
	elseif mergeBannerRef ~= nil then
		mergeBannerRef.Visible = false
	end
end

function HeroBagPanel.SetVisible(visible: boolean)
	if rootFrame ~= nil then
		rootFrame.Visible = visible
	end
end

function HeroBagPanel.Destroy()
	closeInfo = nil
	cancelTransitions()
	for i = 1, #connections do
		connections[i]:Disconnect()
	end
	table.clear(connections)
	table.clear(gridCellFrames)
	table.clear(shopSlotUIs)
	table.clear(itemVisuals)
	if rootFrame ~= nil then
		rootFrame:Destroy()
	end
	rootFrame = nil
	stageFrameRef = nil
	bagPanelRef = nil
	shopFrameRef = nil
	footerFrameRef = nil
	poolOverlayRef = nil
	mergeBannerRef = nil
	mergeBannerLbl = nil
	shopSellStroke = nil
	itemsLayer = nil
	storageStroke = nil
	shopSellOverlay = nil
	shopSellLabel = nil
	shopGhostEntry = nil
end

return HeroBagPanel
