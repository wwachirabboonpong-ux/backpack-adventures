--!strict
-- Dual-Bag BattleReplayer (Virtual 360x640, Battle Cell 24x24) with Frame Batching.
-- Top 36 + EnemyBag 144 (6x5) + ArenaStage 226 + ControlStrip 34 + HeroBag 200 (8x6 + Live Buff Tray) = 640 px.
-- NO UIGridLayout, NO CanvasGroup, Zero Instance Churn during battle playback.

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared.Constants)
local BackpackTiers = require(Shared.Configs.BackpackTiers)
local ItemCatalog = require(Shared.Configs.ItemCatalog)
local GridMath = require(Shared.Engine.GridMath)
local EventLogCodec = require(Shared.Engine.EventLogCodec)
local ItemSchema = require(Shared.Types.ItemSchema)
local CombatTypes = require(Shared.Types.CombatTypes)

local FloatingTextPool = require(script.Parent.FloatingTextPool)
local ItemFlashPool = require(script.Parent.ItemFlashPool)
local ParallaxBackdrop = require(script.Parent.ParallaxBackdrop)

type ItemInstance = ItemSchema.ItemInstance
type BackpackTierId = ItemSchema.BackpackTierId
type CombatantStats = CombatTypes.CombatantStats
type DecodedReplay = EventLogCodec.DecodedReplay

export type BattlePayload = {
	replayBuffer: buffer,
	playerName: string,
	enemyName: string,
	playerStats: CombatantStats,
	enemyStats: CombatantStats,
	playerCP: number,
	enemyCP: number,
	enemyItems: { ItemInstance },
	maxTicks: number,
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
local ENEMY_Y, ENEMY_H = 36, 144
local ARENA_Y, ARENA_H = 180, 226
local CTRL_Y, CTRL_H = 406, 34
local HERO_Y, HERO_H = 440, 200

local CELL = Constants.BATTLE_CELL_SIZE -- 24

-- EnemyBagPanel (6x5 centered): 6*24 = 144 px wide
local ENEMY_GRID_X = 84
local ENEMY_GRID_Y = ENEMY_Y + 12

-- HeroBagPanel (8x6 + 2x6 Live Buff Tray): 192 + 6 + 48 = 246 px wide
local HERO_GRID_X = 49
local HERO_GRID_Y = HERO_Y + 44
local BUFF_TRAY_X = HERO_GRID_X + 8 * CELL + 6 -- 247

local COLOR_BG_DEEP = hexToColor3(Constants.PALETTE_HEX.BackgroundDeep)
local COLOR_PANEL = hexToColor3(Constants.PALETTE_HEX.PanelFill)
local COLOR_GRID_LINE = hexToColor3(Constants.PALETTE_HEX.GridLine)
local COLOR_OUTLINE = hexToColor3(Constants.PALETTE_HEX.PixelOutline)
local COLOR_GOLD = hexToColor3(Constants.PALETTE_HEX.SocketGold)
local COLOR_BUFF_GREEN = hexToColor3(Constants.PALETTE_HEX.BuffGreen)
local COLOR_HP = Color3.fromRGB(220, 38, 38)
local COLOR_BLOCK = Color3.fromRGB(56, 189, 248)
local COLOR_CRIT = Color3.fromRGB(251, 191, 36)
local COLOR_POISON = Color3.fromRGB(168, 85, 247)
local COLOR_TEXT = Color3.fromRGB(241, 245, 249)
local COLOR_MUTED = Color3.fromRGB(148, 163, 184)
local COLOR_UNLOCKED_CELL = Color3.fromRGB(54, 45, 88)
local COLOR_UNLOCKED_ALT = Color3.fromRGB(48, 40, 80)
local COLOR_UNLOCKED_BORDER = Color3.fromRGB(16, 12, 28)
local COLOR_LOCKED_CELL = Color3.fromRGB(18, 14, 29)
local COLOR_LOCKED_BORDER = Color3.fromRGB(28, 22, 44)
local COLOR_UNLOCKED = COLOR_UNLOCKED_CELL
local COLOR_LOCKED = COLOR_LOCKED_CELL

local EventType = EventLogCodec.EventType

local function formatNumber(n: number): string
	local v = math.max(0, math.round(n))
	if v < 10000 then
		return tostring(v)
	end
	return string.format("%.1fK", v / 1000)
end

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
	lbl.Font = if bold then Enum.Font.Code else Enum.Font.Gotham
	lbl.TextSize = textSize
	lbl.TextColor3 = color
	lbl.TextXAlignment = alignX or Enum.TextXAlignment.Left
	lbl.TextYAlignment = Enum.TextYAlignment.Center
	lbl.Text = text
	lbl.Parent = parent
	return lbl
end

local function makeBox(
	parent: Instance,
	name: string,
	pos: UDim2,
	size: UDim2,
	bg: Color3,
	stroke: Color3,
	thickness: number,
	zIndex: number
): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.Position = pos
	f.Size = size
	f.BackgroundColor3 = bg
	f.BorderSizePixel = 0
	f.ZIndex = zIndex
	f.Parent = parent

	local s = Instance.new("UIStroke")
	s.Color = stroke
	s.Thickness = thickness
	s.Parent = f
	return f
end

local BattleReplayer = {}

local rootFrame: Frame? = nil
local enemyItemsLayer: Frame? = nil
local heroItemsLayer: Frame? = nil
local heroGridCells: { Frame } = {}
local heroGridStrokes: { UIStroke } = {}

local playerNameLbl: TextLabel? = nil
local enemyNameLbl: TextLabel? = nil
local playerHpFill: Frame? = nil
local enemyHpFill: Frame? = nil
local playerBleedBar: Frame? = nil
local enemyBleedBar: Frame? = nil
local playerHpLbl: TextLabel? = nil
local enemyHpLbl: TextLabel? = nil
local playerBlockLbl: TextLabel? = nil
local enemyBlockLbl: TextLabel? = nil
local playerCard: Frame? = nil
local enemyCard: Frame? = nil
local timerLbl: TextLabel? = nil
local buffListLbl: TextLabel? = nil

local pauseBtn: TextButton? = nil
local speed1Btn: TextButton? = nil
local speed2Btn: TextButton? = nil
local speed3Btn: TextButton? = nil

local resultBanner: Frame? = nil
local resultTitleLbl: TextLabel? = nil
local resultSubLbl: TextLabel? = nil

local renderConn: RBXScriptConnection? = nil
local connections: { RBXScriptConnection } = {}

-- Speed selection matching screenshots/20: || (Pause), ▶ (1x), > (2x), 🔒 (3x locked until Gamepass)
local activeSpeed = 1 -- 1, 2, or 3
local speed3xUnlocked = false

-- Live replay state
local activeReplay: DecodedReplay? = nil
local activePayload: BattlePayload? = nil
local onBackCallback: (() -> ())? = nil
local currentTickFloat = 0
local eventCursor = 1
local isPaused = false
local isFinished = false
local shakeTimer = 0
local playerHp = 1
local enemyHp = 1
local playerBlock = 0
local enemyBlock = 0
local playerBleedLock = 0 -- 0..0.8 locked portion from right edge of HP bar
local enemyBleedLock = 0
local playerStatuses: { [string]: number } = {}
local enemyStatuses: { [string]: number } = {}
local playerSlotPos: { [number]: Vector2 } = {}
local enemySlotPos: { [number]: Vector2 } = {}

local function clearLayer(layer: Frame?)
	if layer == nil then
		return
	end
	local children = layer:GetChildren()
	for i = 1, #children do
		children[i]:Destroy()
	end
end

local function populateStaticBagItems(
	layer: Frame?,
	items: { ItemInstance },
	gridOriginX: number,
	gridOriginY: number,
	maxCols: number,
	slotLookup: { [number]: Vector2 }
)
	clearLayer(layer)
	table.clear(slotLookup)
	if layer == nil then
		return
	end

	for i = 1, #items do
		local item = items[i]
		if not item.inHoldingTray then
			local cfg = ItemCatalog.get(item.configId)
			local rot = GridMath.rotateOffsets(cfg.footprint, item.rotation)
			local rarityColor = hexToColor3(Constants.RARITY_HEX[cfg.rarity] or Constants.RARITY_HEX.Common)
			local idx = GridMath.toRowMajorIndex(item.gridCol, item.gridRow, maxCols)

			local ox = math.round(gridOriginX + (item.gridCol - 1) * CELL)
			local oy = math.round(gridOriginY + (item.gridRow - 1) * CELL)
			slotLookup[idx] = Vector2.new(ox, oy)

			for b = 1, #rot do
				local bx = math.round(ox + rot[b].col * CELL + 1)
				local by = math.round(oy + rot[b].row * CELL + 1)
				local block = makeBox(
					layer,
					item.uid .. "_" .. tostring(b),
					UDim2.fromOffset(bx, by),
					UDim2.fromOffset(CELL - 2, CELL - 2),
					rarityColor,
					COLOR_OUTLINE,
					1,
					10
				)
				block.BackgroundTransparency = 0.2
				if b == 1 then
					makeLabel(
						block,
						"Tag",
						string.upper(string.sub(cfg.name, 1, 2)),
						UDim2.fromOffset(0, 0),
						UDim2.fromOffset(CELL - 2, CELL - 2),
						8,
						COLOR_TEXT,
						true,
						Enum.TextXAlignment.Center
					)
				end
			end
		end
	end
end

local function updateHUD()
	local payload = activePayload
	if payload == nil then
		return
	end

	local pMax = math.max(1, payload.playerStats.maxHp)
	local eMax = math.max(1, payload.enemyStats.maxHp)

	if playerHpFill ~= nil then
		playerHpFill.Size = UDim2.fromScale(math.clamp(playerHp / pMax, 0, 1), 1)
	end
	if enemyHpFill ~= nil then
		enemyHpFill.Size = UDim2.fromScale(math.clamp(enemyHp / eMax, 0, 1), 1)
	end
	if playerBleedBar ~= nil then
		playerBleedBar.Size = UDim2.fromScale(math.clamp(playerBleedLock, 0, 0.8), 1)
		playerBleedBar.Visible = playerBleedLock > 0.005
	end
	if enemyBleedBar ~= nil then
		enemyBleedBar.Size = UDim2.fromScale(math.clamp(enemyBleedLock, 0, 0.8), 1)
		enemyBleedBar.Visible = enemyBleedLock > 0.005
	end
	if playerHpLbl ~= nil then
		playerHpLbl.Text = "HP " .. formatNumber(playerHp)
	end
	if enemyHpLbl ~= nil then
		enemyHpLbl.Text = "HP " .. formatNumber(enemyHp)
	end
	if playerBlockLbl ~= nil then
		playerBlockLbl.Text = "BLK " .. formatNumber(playerBlock)
	end
	if enemyBlockLbl ~= nil then
		enemyBlockLbl.Text = "BLK " .. formatNumber(enemyBlock)
	end

	if timerLbl ~= nil then
		local remainTicks = math.max(0, Constants.ROUND_TIMER_TICKS - math.floor(currentTickFloat))
		local remainSec = remainTicks * Constants.TICK_MS / 1000
		local secs = math.floor(remainSec)
		local cs = math.floor((remainSec - secs) * 100)
		timerLbl.Text = string.format("%02d:%02d", secs, cs)
		timerLbl.TextColor3 = if math.floor(currentTickFloat) >= Constants.BERSERK_START_TICKS
			then Color3.fromRGB(248, 113, 113)
			else COLOR_TEXT
	end

	if buffListLbl ~= nil then
		local lines: { string } = {}
		local keys = { "Swift", "Spike", "Vamp", "Burn", "Poison", "Bleed" }
		for i = 1, #keys do
			local k = keys[i]
			local pv = playerStatuses[k] or 0
			local ev = enemyStatuses[k] or 0
			if pv > 0 or ev > 0 then
				table.insert(lines, string.format("%s %d/%d", string.sub(k, 1, 3), pv, ev))
			end
		end
		buffListLbl.Text = if #lines > 0 then table.concat(lines, "\n") else "No\nBuffs"
	end
end

local function showResult()
	local replay = activeReplay
	if replay == nil or resultBanner == nil then
		return
	end
	isFinished = true
	if resultTitleLbl ~= nil then
		resultTitleLbl.Text = if replay.winner == "Player" then "VICTORY" else "DEFEAT"
		resultTitleLbl.TextColor3 = if replay.winner == "Player" then COLOR_GOLD else Color3.fromRGB(248, 113, 113)
	end
	if resultSubLbl ~= nil then
		local sec = replay.endTick * Constants.TICK_MS / 1000
		resultSubLbl.Text = string.format("%.1fs  |  %s  |  %d events", sec, replay.endReason, #replay.events)
	end
	resultBanner.Visible = true
	updateHUD()
end

local function consumeEventsUpTo(tickLimit: number)
	local replay = activeReplay
	if replay == nil then
		return
	end

	while eventCursor <= #replay.events do
		local ev = replay.events[eventCursor]
		if ev.tick > tickLimit then
			break
		end
		eventCursor += 1

		local isPlayerActor = ev.actorSide == 1
		local slotPos = if isPlayerActor then playerSlotPos[ev.sourceSlot] else enemySlotPos[ev.sourceSlot]

		if ev.eventType == EventType.ItemFire and slotPos ~= nil then
			ItemFlashPool.Flash(slotPos, Vector2.new(CELL, CELL))
		elseif ev.eventType == EventType.Damage then
			if isPlayerActor then
				enemyHp = ev.hpAfter
				enemyBlock = ev.blockAfter
			else
				playerHp = ev.hpAfter
				playerBlock = ev.blockAfter
			end
			local isCrit = bit32.band(ev.flags, 1) ~= 0
			local isProc = bit32.band(ev.flags, 4) ~= 0
			local color = if isCrit then COLOR_CRIT elseif isProc then COLOR_POISON else Color3.fromRGB(248, 113, 113)
			local text = if isCrit then formatNumber(ev.value) .. "!" else "-" .. formatNumber(ev.value)
			local pos = if slotPos ~= nil
				then Vector2.new(slotPos.X + 12, slotPos.Y)
				else Vector2.new(if isPlayerActor then 255 else 105, ARENA_Y + 95)
			FloatingTextPool.Spawn(pos, text, color)
			if isCrit then
				shakeTimer = 0.08
			end
		elseif ev.eventType == EventType.BlockGain then
			if isPlayerActor then
				playerBlock = ev.blockAfter
			else
				enemyBlock = ev.blockAfter
			end
			local pos = if slotPos ~= nil
				then Vector2.new(slotPos.X + 12, slotPos.Y)
				else Vector2.new(105, ARENA_Y + 80)
			FloatingTextPool.Spawn(pos, "+" .. formatNumber(ev.value), COLOR_BLOCK)
		elseif ev.eventType == EventType.Heal then
			if isPlayerActor then
				playerHp = ev.hpAfter
				playerBleedLock = math.max(0, playerBleedLock - 0.08)
				if playerBleedLock <= 0.005 then
					playerStatuses.Bleed = 0
				end
			else
				enemyHp = ev.hpAfter
				enemyBleedLock = math.max(0, enemyBleedLock - 0.08)
				if enemyBleedLock <= 0.005 then
					enemyStatuses.Bleed = 0
				end
			end
			local pos = if slotPos ~= nil
				then Vector2.new(slotPos.X + 12, slotPos.Y)
				else Vector2.new(105, ARENA_Y + 110)
			FloatingTextPool.Spawn(pos, "+" .. formatNumber(ev.value), COLOR_BUFF_GREEN)
		elseif ev.eventType == EventType.Miss then
			FloatingTextPool.Spawn(Vector2.new(if isPlayerActor then 255 else 105, ARENA_Y + 90), "MISS", COLOR_MUTED)
		elseif ev.eventType == EventType.StatusApply then
			local statusName = EventLogCodec.StatusNameById[ev.meta]
			if statusName ~= nil then
				local targetSelf = statusName == "Swift"
					or statusName == "Spike"
					or statusName == "Vamp"
					or statusName == "Regen"
				local map = if isPlayerActor == targetSelf then playerStatuses else enemyStatuses
				map[statusName] = (map[statusName] or 0) + ev.value
				if statusName == "Bleed" then
					local lockDelta = math.min(0.8, ev.value * 0.05)
					if isPlayerActor then
						enemyBleedLock = math.clamp(enemyBleedLock + lockDelta, 0, 0.8)
					else
						playerBleedLock = math.clamp(playerBleedLock + lockDelta, 0, 0.8)
					end
				end
			end
		elseif ev.eventType == EventType.BerserkEnter then
			FloatingTextPool.Spawn(Vector2.new(180, ARENA_Y + 46), "BERSERK!", Color3.fromRGB(248, 113, 113))
			shakeTimer = 0.14
		elseif ev.eventType == EventType.LethalSave then
			FloatingTextPool.Spawn(Vector2.new(180, ARENA_Y + 70), "SAVED!", COLOR_GOLD)
		end
	end

	if tickLimit >= replay.endTick and eventCursor > #replay.events then
		showResult()
	end
end

local function styleCtrlBtn(btn: TextButton?, isSelected: boolean, isLocked: boolean)
	if btn == nil then
		return
	end
	local stroke = btn:FindFirstChildOfClass("UIStroke")
	if isLocked then
		btn.BackgroundColor3 = COLOR_LOCKED
		btn.TextColor3 = COLOR_MUTED
		if stroke ~= nil then
			stroke.Color = COLOR_GRID_LINE
			stroke.Thickness = 1
		end
	elseif isSelected then
		btn.BackgroundColor3 = Color3.fromRGB(91, 33, 182)
		btn.TextColor3 = COLOR_GOLD
		if stroke ~= nil then
			stroke.Color = COLOR_TEXT
			stroke.Thickness = 2
		end
	else
		btn.BackgroundColor3 = COLOR_UNLOCKED
		btn.TextColor3 = COLOR_MUTED
		if stroke ~= nil then
			stroke.Color = COLOR_GRID_LINE
			stroke.Thickness = 1
		end
	end
end

local function updateControlLabels()
	styleCtrlBtn(pauseBtn, isPaused, false)
	styleCtrlBtn(speed1Btn, not isPaused and activeSpeed == 1, false)
	styleCtrlBtn(speed2Btn, not isPaused and activeSpeed == 2, false)
	styleCtrlBtn(speed3Btn, not isPaused and activeSpeed == 3, not speed3xUnlocked)
	if speed3Btn ~= nil then
		speed3Btn.Text = if speed3xUnlocked then ">> 3x" else "🔒 3x"
	end
end

function BattleReplayer.Init(safeViewport: Frame)
	BattleReplayer.Destroy()

	local root = Instance.new("Frame")
	root.Name = "BattleScreen"
	root.Size = UDim2.fromOffset(Constants.VIRTUAL_WIDTH, Constants.VIRTUAL_HEIGHT)
	root.Position = UDim2.fromOffset(0, 0)
	root.BackgroundColor3 = COLOR_BG_DEEP
	root.BorderSizePixel = 0
	root.Visible = false
	root.ZIndex = 2
	root.Parent = safeViewport
	rootFrame = root

	-- 1. Top Bar (36 px)
	local top = makeBox(
		root,
		"BattleTop",
		UDim2.fromOffset(0, TOP_Y),
		UDim2.fromOffset(360, TOP_H),
		COLOR_PANEL,
		COLOR_GRID_LINE,
		1,
		3
	)
	makeLabel(
		top,
		"StageLbl",
		"1 OVERGROWN FOREST",
		UDim2.fromOffset(10, 4),
		UDim2.fromOffset(220, 28),
		12,
		COLOR_TEXT,
		true
	)
	makeLabel(
		top,
		"RoundLbl",
		"BATTLE",
		UDim2.fromOffset(250, 4),
		UDim2.fromOffset(96, 28),
		11,
		COLOR_GOLD,
		true,
		Enum.TextXAlignment.Right
	)

	-- 2. EnemyBagPanel (144 px, 6x5, Cell 24x24)
	local enemyPanel = makeBox(
		root,
		"EnemyBagPanel",
		UDim2.fromOffset(0, ENEMY_Y),
		UDim2.fromOffset(360, ENEMY_H),
		Color3.fromRGB(24, 15, 32),
		COLOR_GRID_LINE,
		1,
		3
	)
	makeLabel(
		enemyPanel,
		"EnemyBagLbl",
		"ENEMY\n6x5",
		UDim2.fromOffset(12, 48),
		UDim2.fromOffset(62, 48),
		10,
		COLOR_MUTED,
		true,
		Enum.TextXAlignment.Center
	)
	for row = 1, Constants.ENEMY_GRID_ROWS do
		for col = 1, Constants.ENEMY_GRID_COLS do
			local cx = math.round(ENEMY_GRID_X + (col - 1) * CELL)
			local cy = math.round(12 + (row - 1) * CELL)
			local cellBg = if (col + row) % 2 == 0 then COLOR_UNLOCKED_CELL else COLOR_UNLOCKED_ALT
			makeBox(
				enemyPanel,
				"ECell_" .. tostring(col) .. "_" .. tostring(row),
				UDim2.fromOffset(cx, cy),
				UDim2.fromOffset(CELL, CELL),
				cellBg,
				COLOR_UNLOCKED_BORDER,
				1,
				4
			)
		end
	end
	local eItems = Instance.new("Frame")
	eItems.Name = "EnemyItemsLayer"
	eItems.Size = UDim2.fromOffset(360, 640)
	eItems.BackgroundTransparency = 1
	eItems.ZIndex = 8
	eItems.Parent = root
	enemyItemsLayer = eItems

	-- 3. ArenaStage (226 px)
	local arena = makeBox(
		root,
		"ArenaStage",
		UDim2.fromOffset(0, ARENA_Y),
		UDim2.fromOffset(360, ARENA_H),
		Color3.fromRGB(18, 13, 30),
		COLOR_GRID_LINE,
		1,
		3
	)
	ParallaxBackdrop.Init(arena, 360, ARENA_H)
	playerNameLbl = makeLabel(
		arena,
		"PlayerName",
		"HERO",
		UDim2.fromOffset(16, 12),
		UDim2.fromOffset(145, 22),
		11,
		COLOR_TEXT,
		true,
		Enum.TextXAlignment.Center
	)
	playerNameLbl.ZIndex = 7
	enemyNameLbl = makeLabel(
		arena,
		"EnemyName",
		"ENEMY",
		UDim2.fromOffset(199, 12),
		UDim2.fromOffset(145, 22),
		11,
		Color3.fromRGB(248, 113, 113),
		true,
		Enum.TextXAlignment.Center
	)
	enemyNameLbl.ZIndex = 7

	playerCard = makeBox(
		arena,
		"PlayerCard",
		UDim2.fromOffset(38, 42),
		UDim2.fromOffset(100, 96),
		Color3.fromRGB(40, 32, 68),
		COLOR_GOLD,
		2,
		5
	)
	makeLabel(
		playerCard :: Frame,
		"PArt",
		"HERO",
		UDim2.fromOffset(0, 0),
		UDim2.fromOffset(100, 96),
		14,
		COLOR_GOLD,
		true,
		Enum.TextXAlignment.Center
	)
	enemyCard = makeBox(
		arena,
		"EnemyCard",
		UDim2.fromOffset(222, 42),
		UDim2.fromOffset(100, 96),
		Color3.fromRGB(64, 24, 38),
		Color3.fromRGB(248, 113, 113),
		2,
		5
	)
	makeLabel(
		enemyCard :: Frame,
		"EArt",
		"FOE",
		UDim2.fromOffset(0, 0),
		UDim2.fromOffset(100, 96),
		14,
		Color3.fromRGB(248, 113, 113),
		true,
		Enum.TextXAlignment.Center
	)

	local pBarBg =
		makeBox(arena, "PHpBg", UDim2.fromOffset(20, 152), UDim2.fromOffset(136, 18), COLOR_LOCKED, COLOR_OUTLINE, 1, 5)
	playerHpFill = Instance.new("Frame")
	playerHpFill.Name = "Fill"
	playerHpFill.Size = UDim2.fromScale(1, 1)
	playerHpFill.BackgroundColor3 = COLOR_HP
	playerHpFill.BorderSizePixel = 0
	playerHpFill.ZIndex = 6
	playerHpFill.Parent = pBarBg
	playerBleedBar = Instance.new("Frame")
	playerBleedBar.Name = "BleedCap"
	playerBleedBar.AnchorPoint = Vector2.new(1, 0)
	playerBleedBar.Position = UDim2.fromScale(1, 0)
	playerBleedBar.Size = UDim2.fromScale(0, 1)
	playerBleedBar.BackgroundColor3 = Color3.fromRGB(88, 12, 48)
	playerBleedBar.BorderSizePixel = 0
	playerBleedBar.Visible = false
	playerBleedBar.ZIndex = 6
	playerBleedBar.Parent = pBarBg
	playerHpLbl = makeLabel(
		pBarBg,
		"Lbl",
		"HP 0",
		UDim2.fromOffset(0, 0),
		UDim2.fromOffset(136, 18),
		10,
		COLOR_TEXT,
		true,
		Enum.TextXAlignment.Center
	)
	playerHpLbl.ZIndex = 7
	playerBlockLbl = makeLabel(
		arena,
		"PBlk",
		"BLK 0",
		UDim2.fromOffset(20, 174),
		UDim2.fromOffset(136, 18),
		10,
		COLOR_BLOCK,
		true,
		Enum.TextXAlignment.Center
	)
	playerBlockLbl.ZIndex = 7

	local eBarBg = makeBox(
		arena,
		"EHpBg",
		UDim2.fromOffset(204, 152),
		UDim2.fromOffset(136, 18),
		COLOR_LOCKED,
		COLOR_OUTLINE,
		1,
		5
	)
	enemyHpFill = Instance.new("Frame")
	enemyHpFill.Name = "Fill"
	enemyHpFill.Size = UDim2.fromScale(1, 1)
	enemyHpFill.BackgroundColor3 = COLOR_HP
	enemyHpFill.BorderSizePixel = 0
	enemyHpFill.ZIndex = 6
	enemyHpFill.Parent = eBarBg
	enemyBleedBar = Instance.new("Frame")
	enemyBleedBar.Name = "BleedCap"
	enemyBleedBar.AnchorPoint = Vector2.new(1, 0)
	enemyBleedBar.Position = UDim2.fromScale(1, 0)
	enemyBleedBar.Size = UDim2.fromScale(0, 1)
	enemyBleedBar.BackgroundColor3 = Color3.fromRGB(88, 12, 48)
	enemyBleedBar.BorderSizePixel = 0
	enemyBleedBar.Visible = false
	enemyBleedBar.ZIndex = 6
	enemyBleedBar.Parent = eBarBg
	enemyHpLbl = makeLabel(
		eBarBg,
		"Lbl",
		"HP 0",
		UDim2.fromOffset(0, 0),
		UDim2.fromOffset(136, 18),
		10,
		COLOR_TEXT,
		true,
		Enum.TextXAlignment.Center
	)
	enemyHpLbl.ZIndex = 7
	enemyBlockLbl = makeLabel(
		arena,
		"EBlk",
		"BLK 0",
		UDim2.fromOffset(204, 174),
		UDim2.fromOffset(136, 18),
		10,
		COLOR_BLOCK,
		true,
		Enum.TextXAlignment.Center
	)
	enemyBlockLbl.ZIndex = 7

	-- 4. Control Strip (34 px): Timer | || Pause | ▶ 1x | > 2x | 🔒 3x | SKIP >>
	local ctrl = makeBox(
		root,
		"ControlStrip",
		UDim2.fromOffset(0, CTRL_Y),
		UDim2.fromOffset(360, CTRL_H),
		COLOR_PANEL,
		COLOR_GRID_LINE,
		1,
		5
	)
	timerLbl = makeLabel(
		ctrl,
		"Timer",
		"30:00",
		UDim2.fromOffset(8, 4),
		UDim2.fromOffset(64, 26),
		12,
		COLOR_TEXT,
		true,
		Enum.TextXAlignment.Center
	)

	local function makeSpeedButton(name: string, x: number, w: number, text: string): TextButton
		local btn = Instance.new("TextButton")
		btn.Name = name
		btn.Position = UDim2.fromOffset(x, 5)
		btn.Size = UDim2.fromOffset(w, 24)
		btn.BackgroundColor3 = COLOR_UNLOCKED
		btn.BorderSizePixel = 0
		btn.Font = Enum.Font.Code
		btn.TextSize = 10
		btn.TextColor3 = COLOR_MUTED
		btn.Text = text
		btn.ZIndex = 6
		btn.Parent = ctrl
		local st = Instance.new("UIStroke")
		st.Color = COLOR_GRID_LINE
		st.Thickness = 1
		st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		st.Parent = btn
		return btn
	end

	local pBtn = makeSpeedButton("PauseBtn", 78, 32, "||")
	pauseBtn = pBtn

	local s1Btn = makeSpeedButton("Speed1Btn", 114, 42, "▶ 1x")
	speed1Btn = s1Btn

	local s2Btn = makeSpeedButton("Speed2Btn", 160, 42, "> 2x")
	speed2Btn = s2Btn

	local s3Btn = makeSpeedButton("Speed3Btn", 206, 52, "🔒 3x")
	speed3Btn = s3Btn

	local skBtn = Instance.new("TextButton")
	skBtn.Name = "SkipBtn"
	skBtn.Position = UDim2.fromOffset(266, 5)
	skBtn.Size = UDim2.fromOffset(84, 24)
	skBtn.BackgroundColor3 = Color3.fromRGB(153, 84, 20)
	skBtn.BorderSizePixel = 0
	skBtn.Font = Enum.Font.Code
	skBtn.TextSize = 10
	skBtn.TextColor3 = COLOR_TEXT
	skBtn.Text = "SKIP >>"
	skBtn.ZIndex = 6
	skBtn.Parent = ctrl

	-- 5. HeroBagPanel (200 px, 8x6 + 2x6 Live Buff Tray, Cell 24x24)
	local heroPanel = makeBox(
		root,
		"BattleHeroBag",
		UDim2.fromOffset(0, HERO_Y),
		UDim2.fromOffset(360, HERO_H),
		Color3.fromRGB(22, 17, 36),
		COLOR_GRID_LINE,
		1,
		3
	)
	makeLabel(
		heroPanel,
		"HeroBagHeader",
		"YOUR BAG (24x24)",
		UDim2.fromOffset(HERO_GRID_X, 10),
		UDim2.fromOffset(180, 24),
		10,
		COLOR_MUTED,
		true
	)
	makeLabel(
		heroPanel,
		"BuffHeader",
		"BUFFS",
		UDim2.fromOffset(BUFF_TRAY_X, 10),
		UDim2.fromOffset(48, 24),
		9,
		COLOR_BUFF_GREEN,
		true,
		Enum.TextXAlignment.Center
	)

	for row = 1, Constants.GRID_MAX_ROWS do
		for col = 1, Constants.GRID_MAX_COLS do
			local idx = GridMath.toRowMajorIndex(col, row)
			local cx = math.round(HERO_GRID_X + (col - 1) * CELL)
			local cy = math.round(44 + (row - 1) * CELL)
			local cellBg = if (col + row) % 2 == 0 then COLOR_UNLOCKED_CELL else COLOR_UNLOCKED_ALT
			local cell = makeBox(
				heroPanel,
				"HCell_" .. tostring(idx),
				UDim2.fromOffset(cx, cy),
				UDim2.fromOffset(CELL, CELL),
				cellBg,
				COLOR_UNLOCKED_BORDER,
				1,
				4
			)
			heroGridCells[idx] = cell
			local stroke = cell:FindFirstChildOfClass("UIStroke")
			if stroke ~= nil then
				heroGridStrokes[idx] = stroke
			end
		end
	end

	local buffTray = makeBox(
		heroPanel,
		"LiveBuffPanel",
		UDim2.fromOffset(BUFF_TRAY_X, 44),
		UDim2.fromOffset(2 * CELL, 6 * CELL),
		COLOR_LOCKED,
		COLOR_GRID_LINE,
		1,
		4
	)
	buffListLbl = makeLabel(
		buffTray,
		"BuffList",
		"No\nBuffs",
		UDim2.fromOffset(2, 6),
		UDim2.fromOffset(44, 132),
		8,
		COLOR_BUFF_GREEN,
		true,
		Enum.TextXAlignment.Center
	)
	buffListLbl.TextYAlignment = Enum.TextYAlignment.Top

	local hItems = Instance.new("Frame")
	hItems.Name = "HeroItemsLayer"
	hItems.Size = UDim2.fromOffset(360, 640)
	hItems.BackgroundTransparency = 1
	hItems.ZIndex = 8
	hItems.Parent = root
	heroItemsLayer = hItems

	-- VFX overlay housing FloatingTextPool (40) & ItemFlashPool (20)
	local vfx = Instance.new("Frame")
	vfx.Name = "VfxOverlay"
	vfx.Size = UDim2.fromOffset(360, 640)
	vfx.BackgroundTransparency = 1
	vfx.ZIndex = 38
	vfx.Parent = root
	FloatingTextPool.Init(vfx)
	ItemFlashPool.Init(vfx)

	-- Result Banner Overlay
	local banner = makeBox(
		root,
		"ResultBanner",
		UDim2.fromOffset(50, ARENA_Y + 46),
		UDim2.fromOffset(260, 140),
		COLOR_PANEL,
		COLOR_GOLD,
		2,
		50
	)
	banner.Visible = false
	resultBanner = banner
	resultTitleLbl = makeLabel(
		banner,
		"Title",
		"VICTORY",
		UDim2.fromOffset(0, 16),
		UDim2.fromOffset(260, 36),
		22,
		COLOR_GOLD,
		true,
		Enum.TextXAlignment.Center
	)
	resultSubLbl = makeLabel(
		banner,
		"Sub",
		"",
		UDim2.fromOffset(0, 56),
		UDim2.fromOffset(260, 22),
		10,
		COLOR_MUTED,
		true,
		Enum.TextXAlignment.Center
	)

	local bBtn = Instance.new("TextButton")
	bBtn.Name = "BackToPrepBtn"
	bBtn.Position = UDim2.fromOffset(55, 88)
	bBtn.Size = UDim2.fromOffset(150, 38)
	bBtn.BackgroundColor3 = Color3.fromRGB(180, 118, 22)
	bBtn.Font = Enum.Font.Code
	bBtn.TextSize = 12
	bBtn.TextColor3 = COLOR_TEXT
	bBtn.Text = "NEXT ROUND"
	bBtn.ZIndex = 51
	bBtn.Parent = banner

	table.insert(
		connections,
		pBtn.Activated:Connect(function()
			isPaused = not isPaused
			updateControlLabels()
		end)
	)
	table.insert(
		connections,
		s1Btn.Activated:Connect(function()
			isPaused = false
			activeSpeed = 1
			updateControlLabels()
		end)
	)
	table.insert(
		connections,
		s2Btn.Activated:Connect(function()
			isPaused = false
			activeSpeed = 2
			updateControlLabels()
		end)
	)
	table.insert(
		connections,
		s3Btn.Activated:Connect(function()
			if not speed3xUnlocked then
				FloatingTextPool.Spawn(Vector2.new(210, CTRL_Y - 12), "3x Locked (Pass)", COLOR_GOLD)
				return
			end
			isPaused = false
			activeSpeed = 3
			updateControlLabels()
		end)
	)
	table.insert(
		connections,
		skBtn.Activated:Connect(function()
			if activeReplay ~= nil and not isFinished then
				currentTickFloat = activeReplay.endTick
				consumeEventsUpTo(activeReplay.endTick)
			end
		end)
	)
	table.insert(
		connections,
		bBtn.Activated:Connect(function()
			BattleReplayer.Stop()
			if onBackCallback ~= nil then
				onBackCallback()
			end
		end)
	)
end

function BattleReplayer.Play(
	payload: BattlePayload,
	playerItems: { ItemInstance },
	tierId: BackpackTierId,
	onReturnToPrep: () -> ()
)
	local root = rootFrame
	if root == nil then
		return
	end

	BattleReplayer.Stop()
	activePayload = payload
	activeReplay = EventLogCodec.decode(payload.replayBuffer)
	onBackCallback = onReturnToPrep
	currentTickFloat = 0
	eventCursor = 1
	isPaused = false
	isFinished = false
	shakeTimer = 0
	if activeSpeed == 3 and not speed3xUnlocked then
		activeSpeed = 2
	end

	playerHp = payload.playerStats.maxHp
	enemyHp = payload.enemyStats.maxHp
	playerBlock = payload.playerStats.initialBlock
	enemyBlock = payload.enemyStats.initialBlock
	playerBleedLock = 0
	enemyBleedLock = 0
	table.clear(playerStatuses)
	table.clear(enemyStatuses)

	-- Style Hero 8x6 grid mask (matching HeroBagPanel bright unlocked / recessed locked contrast)
	local tierDef = BackpackTiers.getTier(tierId)
	for idx = 1, Constants.GRID_MAX_CELLS do
		local f = heroGridCells[idx]
		if f ~= nil then
			local col = ((idx - 1) % Constants.GRID_MAX_COLS) + 1
			local row = math.floor((idx - 1) / Constants.GRID_MAX_COLS) + 1
			local unlocked = tierDef.mask[idx]
			if unlocked then
				f.BackgroundColor3 = if (col + row) % 2 == 0 then COLOR_UNLOCKED_CELL else COLOR_UNLOCKED_ALT
				f.BackgroundTransparency = 0
			else
				f.BackgroundColor3 = COLOR_LOCKED_CELL
				f.BackgroundTransparency = 0.35
			end
			local stroke = heroGridStrokes[idx]
			if stroke ~= nil then
				stroke.Color = if unlocked then COLOR_UNLOCKED_BORDER else COLOR_LOCKED_BORDER
				stroke.Transparency = if unlocked then 0 else 0.72
			end
		end
	end

	if playerNameLbl ~= nil then
		playerNameLbl.Text = string.format("%s  (%s)", payload.playerName, formatNumber(payload.playerCP))
	end
	if enemyNameLbl ~= nil then
		enemyNameLbl.Text = string.format("%s  (%s)", payload.enemyName, formatNumber(payload.enemyCP))
	end
	if resultBanner ~= nil then
		resultBanner.Visible = false
	end

	populateStaticBagItems(
		enemyItemsLayer,
		payload.enemyItems,
		ENEMY_GRID_X,
		ENEMY_GRID_Y,
		Constants.ENEMY_GRID_COLS,
		enemySlotPos
	)
	populateStaticBagItems(
		heroItemsLayer,
		playerItems,
		HERO_GRID_X,
		HERO_GRID_Y,
		Constants.GRID_MAX_COLS,
		playerSlotPos
	)

	FloatingTextPool.Clear()
	ItemFlashPool.Clear()
	updateControlLabels()
	consumeEventsUpTo(0)
	updateHUD()
	root.Visible = true

	-- Frame-batched replay loop (single HUD update per RenderStepped)
	renderConn = RunService.RenderStepped:Connect(function(dt: number)
		FloatingTextPool.Step(dt)
		ItemFlashPool.Step(dt)

		if shakeTimer > 0 then
			shakeTimer -= dt
			local dx = if shakeTimer > 0 then math.random(-3, 3) else 0
			local dy = if shakeTimer > 0 then math.random(-2, 2) else 0
			if playerCard ~= nil then
				playerCard.Position = UDim2.fromOffset(38 + dx, 42 + dy)
			end
			if enemyCard ~= nil then
				enemyCard.Position = UDim2.fromOffset(222 - dx, 42 - dy)
			end
		end

		if not isPaused and not isFinished then
			ParallaxBackdrop.Step(dt, 18 * activeSpeed)
			currentTickFloat += dt * Constants.TICKS_PER_SECOND * activeSpeed
			consumeEventsUpTo(math.floor(currentTickFloat))
			updateHUD()
		end
	end)
end

function BattleReplayer.Stop()
	if renderConn ~= nil then
		renderConn:Disconnect()
		renderConn = nil
	end
	FloatingTextPool.Clear()
	ItemFlashPool.Clear()
	if rootFrame ~= nil then
		rootFrame.Visible = false
	end
	activeReplay = nil
	activePayload = nil
end

function BattleReplayer.Destroy()
	BattleReplayer.Stop()
	for i = 1, #connections do
		connections[i]:Disconnect()
	end
	table.clear(connections)
	FloatingTextPool.Destroy()
	ItemFlashPool.Destroy()
	ParallaxBackdrop.Destroy()
	table.clear(heroGridCells)
	table.clear(heroGridStrokes)
	table.clear(playerSlotPos)
	table.clear(enemySlotPos)
	if rootFrame ~= nil then
		rootFrame:Destroy()
	end
	rootFrame = nil
	enemyItemsLayer = nil
	heroItemsLayer = nil
	resultBanner = nil
end

return BattleReplayer
