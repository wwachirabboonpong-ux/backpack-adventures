--!strict
-- Dual-Bag BattleReplayer (Virtual 360x640, Battle Cell 24x24) with Frame Batching.
-- Seamless slide-in / advance transitions, matching pixel silhouettes, projectile pool,
-- per-item cooldown sweeps, enemy status column, and ref-accurate 3-tab Post-Battle Stats Modal.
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
local UITheme = require(Shared.UI.UITheme)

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
	round: number?,
}

type ItemReplayVisual = {
	slotIdx: number,
	configId: string,
	name: string,
	tag: string,
	color: Color3,
	baseCdTicks: number,
	lastFireTick: number,
	cdOverlay: Frame,
	primaryStroke: UIStroke?,
	pulseTimer: number,
}

type ProjectileEntry = {
	frame: Frame,
	active: boolean,
	t: number,
	dur: number,
	fromPos: Vector2,
	toPos: Vector2,
}

type StatRowUI = {
	row: Frame,
	badge: Frame,
	badgeLbl: TextLabel,
	nameLbl: TextLabel,
	valLbl: TextLabel,
	barFill: Frame,
	actLbl: TextLabel,
	pctLbl: TextLabel,
}

type StatEntry = {
	tag: string,
	name: string,
	color: Color3,
	value: number,
	acts: number,
}

type StatsTab = "Attack" | "Defense" | "Taken"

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

local PLAYER_CARD_BASE_X = 38
local PLAYER_CARD_BASE_Y = 42
local ENEMY_CARD_BASE_X = 222
local ENEMY_CARD_BASE_Y = 42

local EventType = EventLogCodec.EventType
local TOTAL_CHAPTER_ROUNDS = 12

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

local function makeBox(
	parent: Instance,
	name: string,
	pos: UDim2,
	size: UDim2,
	bg: Color3,
	stroke: Color3,
	thickness: number,
	zIndex: number
): (Frame, UIStroke)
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
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = f
	return f, s
end

local BattleReplayer = {}

local rootFrame: Frame? = nil
local enemyPanelRef: Frame? = nil
local arenaRef: Frame? = nil
local ctrlStripRef: Frame? = nil
local enemyItemsLayer: Frame? = nil
local heroItemsLayer: Frame? = nil
local topRoundLbl: TextLabel? = nil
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
local playerHitFlash: Frame? = nil
local enemyHitFlash: Frame? = nil
local enemyTombstone: Frame? = nil
local berserkGlowFrame: Frame? = nil
local calloutBanner: Frame? = nil
local calloutLbl: TextLabel? = nil
local timerLbl: TextLabel? = nil
local buffListLbl: TextLabel? = nil
local enemyStatusLbl: TextLabel? = nil

local pauseBtn: TextButton? = nil
local speed1Btn: TextButton? = nil
local speed2Btn: TextButton? = nil
local speed3Btn: TextButton? = nil

local viewBagBtn: TextButton? = nil
local resultBanner: Frame? = nil
local resultHeaderLbl: TextLabel? = nil
local resultTitleLbl: TextLabel? = nil
local resultSubLbl: TextLabel? = nil
local mapNodes: { Frame } = {}
local mapNodeStrokes: { UIStroke } = {}
local statsTabBtns: { [StatsTab]: TextButton } = {}
local statRows: { StatRowUI } = {}
local activeStatsTab: StatsTab = "Attack"

local projectiles: { ProjectileEntry } = {}
local playerItemVisuals: { [number]: ItemReplayVisual } = {}
local enemyItemVisuals: { [number]: ItemReplayVisual } = {}

local renderConn: RBXScriptConnection? = nil
local connections: { RBXScriptConnection } = {}

-- Speed selection matching screenshots/20: || (Pause), ▶ (1x), > (2x), 🔒 (3x locked until Gamepass)
local activeSpeed = 1
local speed3xUnlocked = false

-- Live replay state
local activeReplay: DecodedReplay? = nil
local activePayload: BattlePayload? = nil
local onBackCallback: (() -> ())? = nil
local currentTickFloat = 0
local eventCursor = 1
local isPaused = false
local isFinished = false
local exitingToPrep = false
local introTimer = 0
local postWinDelay = 0
local waitingForResult = false
local shakeTimer = 0
local playerLungeTimer = 0
local enemyLungeTimer = 0
local playerHitFlashTimer = 0
local enemyHitFlashTimer = 0
local berserkActive = false
local playerHp = 1
local enemyHp = 1
local playerBlock = 0
local enemyBlock = 0
local playerBleedLock = 0
local enemyBleedLock = 0
local playerStatuses: { [string]: number } = {}
local enemyStatuses: { [string]: number } = {}
local playerSlotPos: { [number]: Vector2 } = {}
local enemySlotPos: { [number]: Vector2 } = {}

-- Combat breakdown stats per slot
local playerDamageBySlot: { [number]: number } = {}
local playerDefenseBySlot: { [number]: number } = {}
local playerActBySlot: { [number]: number } = {}
local enemyDamageBySlot: { [number]: number } = {}
local enemyActBySlot: { [number]: number } = {}

-- The arena, bag and shop share edges. Keep the layers at full resolution.
local arenaWindow: Frame? = nil
local bagHost: Frame? = nil
local bagScale: UIScale? = nil
local playerScale: UIScale? = nil
local enemyScale: UIScale? = nil
local moving = false
local heroBagTitle: TextLabel? = nil
local bagPanel: Frame? = nil
local companions: { TextLabel } = {}
function BattleReplayer.SetCompanions(pets: { string }, energy: number)
	for i, slot in companions do
		slot.Text = if i == 1 then "◆ " .. energy .. "/5" elseif pets[i - 1] then string.upper(pets[i - 1]) else "–"
	end
end

function BattleReplayer.SetTravel(p: number): number
	local window, arena, bag, scale = arenaWindow, arenaRef, bagHost, bagScale
	if not window or not arena or not bag or not scale then
		return 412
	end
	moving = p < 1
	local enemyBottom = TOP_H + math.round(ENEMY_H * p * (0.80 + 0.20 * p))
	local bagY = 188 + math.round((HERO_Y - 188) * p)
	local strip = math.round(CTRL_H * math.clamp((p - 0.42) / 0.58, 0, 1))
	if heroBagTitle then
		heroBagTitle.TextTransparency = 1 - p
	end
	local zoom = 1 + (Constants.PREP_CELL_SIZE / Constants.BATTLE_CELL_SIZE - 1) * (1 - p)
	scale.Scale = zoom
	local bagX = math.round(28 + (HERO_GRID_X - 28) * p - HERO_GRID_X * zoom)
	-- Align the first cell (46px below the prep lid, 44px in battle).
	local gridTop = 234 + math.round((HERO_GRID_Y - 234) * p)
	local top = gridTop - math.round((HERO_GRID_Y - HERO_Y) * zoom)
	local bottom = 412 + math.round((640 - 412) * p)
	bag.Position = UDim2.fromOffset(bagX, top)
	bag.Size = UDim2.fromOffset(360, (bottom - top) / zoom)
	window.Position = UDim2.fromOffset(0, enemyBottom)
	window.Size = UDim2.fromOffset(360, bagY - strip - enemyBottom)
	arena.Position = UDim2.fromOffset(0, math.round(-34 * (1 - p)))
	if enemyPanelRef then
		enemyPanelRef.Position = UDim2.fromOffset(0, enemyBottom - ENEMY_H)
	end
	if enemyItemsLayer then
		enemyItemsLayer.Position = UDim2.fromOffset(0, enemyBottom - ARENA_Y)
	end
	if ctrlStripRef then
		ctrlStripRef.Visible = strip > 0
		ctrlStripRef.Position = UDim2.fromOffset(0, bagY - strip)
	end
	if playerScale and enemyScale and playerCard and enemyCard then
		playerScale.Scale = 0.9 + 0.1 * p
		enemyScale.Scale = playerScale.Scale
		local y = math.round(49 - 7 * p)
		playerCard.Position = UDim2.fromOffset(math.round(54 - 16 * p), y)
		enemyCard.Position = UDim2.fromOffset(math.round(216 + 6 * p), y)
	end
	if calloutBanner then
		calloutBanner.Visible = not moving and not exitingToPrep and introTimer > 0
	end
	return bottom
end

local function resetPanelPositions()
	BattleReplayer.SetTravel(1)
end

local Skin = require(script.Parent.BagSkin)
local Figures = require(script.Parent.StageFigures)
type Tile = { block: Frame, stroke: UIStroke, overlay: Frame, icon: Frame }
local pools: { [Frame]: { Tile } } = {}
local function initTiles(layer: Frame, count: number)
	local pool: { Tile } = {}
	pools[layer] = pool
	for i = 1, count do
		local block, stroke =
			makeBox(layer, "Tile" .. i, UDim2.new(), UDim2.fromOffset(CELL, CELL), COLOR_LOCKED, COLOR_OUTLINE, 1, 10)
		block.Visible = false
		block.BackgroundTransparency = 0.72
		Skin.item(block)
		stroke.Transparency = 1
		local icon = Instance.new("Frame")
		icon.BackgroundTransparency = 1
		icon.Size = UDim2.fromScale(1, 1)
		icon.ZIndex = 11
		icon.Parent = block
		Figures.icon(icon, "short_bow")
		local cd = Instance.new("Frame")
		cd.AnchorPoint = Vector2.new(0, 1)
		cd.Position = UDim2.fromScale(0, 1)
		cd.BackgroundColor3 = Color3.fromRGB(10, 8, 22)
		cd.BackgroundTransparency = 0.48
		cd.BorderSizePixel = 0
		cd.ZIndex = 12
		cd.Parent = block
		pool[i] = { block = block, stroke = stroke, overlay = cd, icon = icon }
	end
end

local function resetProjectiles()
	for i = 1, #projectiles do
		projectiles[i].active = false
		projectiles[i].frame.Visible = false
	end
end

local function spawnProjectile(fromPos: Vector2, toPos: Vector2, color: Color3)
	for i = 1, #projectiles do
		local p = projectiles[i]
		if not p.active then
			p.active = true
			p.t = 0
			p.dur = 0.12
			p.fromPos = fromPos
			p.toPos = toPos
			p.frame.BackgroundColor3 = color
			p.frame.Position = UDim2.fromOffset(math.round(fromPos.X - 5), math.round(fromPos.Y - 5))
			p.frame.Visible = true
			return
		end
	end
end

local function stepProjectiles(dt: number)
	for i = 1, #projectiles do
		local p = projectiles[i]
		if p.active then
			p.t += dt
			local alpha = math.clamp(p.t / p.dur, 0, 1)
			local x = p.fromPos.X + (p.toPos.X - p.fromPos.X) * alpha
			local y = p.fromPos.Y + (p.toPos.Y - p.fromPos.Y) * alpha - math.sin(alpha * math.pi) * 14
			p.frame.Position = UDim2.fromOffset(math.round(x - 5), math.round(y - 5))
			if alpha >= 1 then
				p.active = false
				p.frame.Visible = false
			end
		end
	end
end

local function populateStaticBagItems(
	layer: Frame?,
	items: { ItemInstance },
	gridOriginX: number,
	gridOriginY: number,
	maxCols: number,
	slotLookup: { [number]: Vector2 },
	visualLookup: { [number]: ItemReplayVisual }
)
	table.clear(slotLookup)
	table.clear(visualLookup)
	if layer == nil then
		return
	end

	local pool = pools[layer]
	for _, tile in pool do
		tile.block.Visible = false
	end
	local cursor = 0
	for i = 1, #items do
		local item = items[i]
		if not item.inHoldingTray then
			local cfg = ItemCatalog.get(item.configId)
			local rot = GridMath.rotateOffsets(cfg.footprint, item.rotation)
			local rarityColor = hexToColor3(Constants.RARITY_HEX[cfg.rarity] or Constants.RARITY_HEX.Common)
			local idx = GridMath.toRowMajorIndex(item.gridCol, item.gridRow, maxCols)
			local tag = string.upper(string.sub(cfg.name, 1, 2))

			local ox = math.round(gridOriginX + (item.gridCol - 1) * CELL)
			local oy = math.round(gridOriginY + (item.gridRow - 1) * CELL)
			slotLookup[idx] = Vector2.new(ox, oy)

			local primaryCdOverlay: Frame? = nil
			local primaryStroke: UIStroke? = nil

			for b = 1, #rot do
				local bx = math.round(ox + rot[b].col * CELL)
				local by = math.round(oy + rot[b].row * CELL)
				cursor += 1
				local tile = pool[cursor]
				if not tile then
					break
				end
				tile.block.Position = UDim2.fromOffset(bx, by)
				Skin.outline(tile.block, rot, b, rarityColor, false)
				tile.block.ZIndex = if b == 1 then 11 else 10
				tile.stroke.Transparency = 1
				tile.block.Visible = true
				tile.stroke.Color = COLOR_OUTLINE
				tile.stroke.Thickness = 1
				tile.overlay.Size = UDim2.fromScale(1, 0)
				tile.icon.Visible = b == 1
				if b == 1 then
					Figures.icon(tile.icon, cfg.id)
					Skin.art(tile.icon, rot, CELL, item.rotation, true)
					primaryStroke = tile.stroke
					primaryCdOverlay = tile.overlay
				end
			end

			if primaryCdOverlay ~= nil then
				visualLookup[idx] = {
					slotIdx = idx,
					configId = item.configId,
					name = cfg.name,
					tag = tag,
					color = rarityColor,
					baseCdTicks = cfg.baseCooldownTicks or 0,
					lastFireTick = 0,
					cdOverlay = primaryCdOverlay,
					primaryStroke = primaryStroke,
					pulseTimer = 0,
				}
			end
		end
	end
end

local function stepItemVisuals(visuals: { [number]: ItemReplayVisual }, tickNow: number, dt: number)
	for _, vis in visuals do
		if vis.baseCdTicks > 0 then
			local elapsed = math.max(0, tickNow - vis.lastFireTick)
			local progress = math.clamp(elapsed / vis.baseCdTicks, 0, 1)
			vis.cdOverlay.Size = UDim2.fromScale(1, 1 - progress)
		else
			vis.cdOverlay.Size = UDim2.fromScale(1, 0)
		end
		if vis.pulseTimer > 0 then
			vis.pulseTimer = math.max(0, vis.pulseTimer - dt)
			if vis.primaryStroke ~= nil then
				vis.primaryStroke.Transparency = if vis.pulseTimer > 0 then 0 else 1
				vis.primaryStroke.Color = if vis.pulseTimer > 0 then Color3.new(1, 1, 1) else COLOR_OUTLINE
				vis.primaryStroke.Thickness = if vis.pulseTimer > 0 then 2 else 1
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
		local remainTicks = math.max(0, payload.maxTicks - math.floor(currentTickFloat))
		local remainSec = remainTicks * Constants.TICK_MS / 1000
		local secs = math.floor(remainSec)
		local cs = math.round((remainSec - secs) * 100)
		timerLbl.Text = string.format("%02d.%02d", secs, cs)
		timerLbl.TextColor3 = if berserkActive then Color3.fromRGB(248, 113, 113) else COLOR_TEXT
	end

	-- Player-only Live Buff Tray
	if buffListLbl ~= nil then
		local pLines: { string } = {}
		local pKeys = {
			{ "Swift", "SWF" },
			{ "Spike", "SPK" },
			{ "Vamp", "VMP" },
			{ "Regen", "REG" },
			{ "Focus", "FOC" },
			{ "Agility", "AGI" },
			{ "Bleed", "BLD" },
		}
		for i = 1, #pKeys do
			local pair = pKeys[i]
			local v = playerStatuses[pair[1]] or 0
			if v > 0 then
				table.insert(pLines, string.format("%s %d", pair[2], v))
			end
		end
		buffListLbl.Text = if #pLines > 0 then table.concat(pLines, "\n") else "No\nBuffs"
	end

	-- Enemy-only Status Column on right side of EnemyBagPanel
	if enemyStatusLbl ~= nil then
		local eLines: { string } = {}
		if enemyBlock > 0 then
			table.insert(eLines, "BLK " .. formatNumber(enemyBlock))
		end
		local eKeys = {
			{ "Burn", "BURN" },
			{ "Poison", "POIS" },
			{ "Bleed", "BLD" },
			{ "Freeze", "FRZ" },
			{ "Stun", "STUN" },
			{ "Seal", "SEAL" },
		}
		for i = 1, #eKeys do
			local pair = eKeys[i]
			local v = enemyStatuses[pair[1]] or 0
			if v > 0 then
				table.insert(eLines, string.format("%s %d", pair[2], v))
			end
		end
		enemyStatusLbl.Text = if #eLines > 0 then table.concat(eLines, "\n") else "CLEAR"
		enemyStatusLbl.TextColor3 = if #eLines > 0 then Color3.fromRGB(251, 146, 60) else COLOR_MUTED
	end
end

local function refreshStatsRows()
	local entries: { StatEntry } = {}
	local sourceVals = if activeStatsTab == "Attack"
		then playerDamageBySlot
		elseif activeStatsTab == "Defense" then playerDefenseBySlot
		else enemyDamageBySlot
	local sourceActs = if activeStatsTab == "Taken" then enemyActBySlot else playerActBySlot
	local visMap = if activeStatsTab == "Taken" then enemyItemVisuals else playerItemVisuals

	local total = 0
	for slot, val in sourceVals do
		if val > 0 then
			total += val
			local vis = visMap[slot]
			local tag = if vis ~= nil then vis.tag elseif slot == 0 then "ST" else "??"
			local name = if vis ~= nil then vis.name elseif slot == 0 then "Status / Proc" else "Slot " .. tostring(slot)
			local color = if vis ~= nil then vis.color else COLOR_POISON
			table.insert(entries, {
				tag = tag,
				name = name,
				color = color,
				value = val,
				acts = sourceActs[slot] or 0,
			})
		end
	end

	table.sort(entries, function(a, b)
		if a.value ~= b.value then
			return a.value > b.value
		end
		return a.name < b.name
	end)

	local barColor = if activeStatsTab == "Attack"
		then Color3.fromRGB(56, 189, 248)
		elseif activeStatsTab == "Defense" then COLOR_BUFF_GREEN
		else Color3.fromRGB(244, 63, 94)

	for i = 1, #statRows do
		local ui = statRows[i]
		local e = entries[i]
		if e ~= nil then
			ui.row.Visible = true
			ui.badge.BackgroundColor3 = e.color
			ui.badgeLbl.Text = e.tag
			ui.nameLbl.Text = e.name
			ui.valLbl.Text = formatNumber(e.value)
			local frac = if total > 0 then math.clamp(e.value / total, 0, 1) else 0
			ui.barFill.BackgroundColor3 = barColor
			ui.barFill.Size = UDim2.fromScale(frac, 1)
			ui.actLbl.Text = "Act: " .. tostring(e.acts)
			ui.pctLbl.Text = string.format("%.1f%%", frac * 100)
		else
			ui.row.Visible = false
		end
	end

	local tabKeys: { StatsTab } = { "Attack", "Defense", "Taken" }
	for i = 1, #tabKeys do
		local k = tabKeys[i]
		local btn = statsTabBtns[k]
		if btn ~= nil then
			local isSel = k == activeStatsTab
			btn.BackgroundColor3 = if isSel then Color3.fromRGB(91, 33, 182) else COLOR_UNLOCKED_ALT
			btn.TextColor3 = if isSel then COLOR_GOLD else COLOR_MUTED
			local st = btn:FindFirstChildOfClass("UIStroke")
			if st ~= nil then
				st.Color = if isSel then COLOR_GOLD else COLOR_GRID_LINE
				st.Thickness = if isSel then 2 else 1
			end
		end
	end
end

local function updateChapterMap(currentRound: number)
	for i = 1, #mapNodes do
		local node = mapNodes[i]
		local st = mapNodeStrokes[i]
		if i < currentRound then
			node.BackgroundColor3 = COLOR_GOLD
			st.Color = Color3.fromRGB(254, 240, 138)
			st.Thickness = 1
		elseif i == currentRound then
			node.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
			st.Color = COLOR_GOLD
			st.Thickness = 2
		elseif i == 6 or i == 12 then
			node.BackgroundColor3 = Color3.fromRGB(153, 27, 27)
			st.Color = Color3.fromRGB(248, 113, 113)
			st.Thickness = 1
		else
			node.BackgroundColor3 = Color3.fromRGB(48, 38, 72)
			st.Color = COLOR_GRID_LINE
			st.Thickness = 1
		end
	end
end

local function showResult()
	local replay = activeReplay
	local payload = activePayload
	if replay == nil or resultBanner == nil then
		return
	end
	isFinished = true
	waitingForResult = false
	local roundNum = if payload ~= nil and payload.round ~= nil then payload.round else 1
	if resultHeaderLbl ~= nil then
		resultHeaderLbl.Text = string.format("ROUND %d/%d", roundNum, TOTAL_CHAPTER_ROUNDS)
	end
	if resultTitleLbl ~= nil then
		resultTitleLbl.Text = if replay.winner == "Player" then "WIN" else "DEFEAT"
		resultTitleLbl.TextColor3 = if replay.winner == "Player" then COLOR_GOLD else Color3.fromRGB(248, 113, 113)
	end
	if resultSubLbl ~= nil then
		local sec = replay.endTick * Constants.TICK_MS / 1000
		resultSubLbl.Text = string.format(
			"%.1fs  |  %s  |  %d events",
			sec,
			if replay.endReason == "TimeoutLoss" then "Time up" else replay.endReason,
			#replay.events
		)
	end
	if calloutBanner ~= nil then
		calloutBanner.Visible = false
	end
	if enemyTombstone ~= nil and replay.winner == "Player" then
		enemyTombstone.Visible = true
	end
	updateChapterMap(roundNum)
	activeStatsTab = "Attack"
	refreshStatsRows()
	resultBanner.Visible = true
	if viewBagBtn ~= nil then
		viewBagBtn.Text = "VIEW BAG"
		viewBagBtn.Visible = true
	end
	updateHUD()
end

local function consumeEventsUpTo(tickLimit: number, wasSkipped: boolean)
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
		local vis = if isPlayerActor then playerItemVisuals[ev.sourceSlot] else enemyItemVisuals[ev.sourceSlot]

		if ev.eventType == EventType.ItemFire then
			if vis ~= nil then
				vis.lastFireTick = ev.tick
				vis.pulseTimer = 0.14
			end
			if isPlayerActor then
				playerActBySlot[ev.sourceSlot] = (playerActBySlot[ev.sourceSlot] or 0) + 1
			else
				enemyActBySlot[ev.sourceSlot] = (enemyActBySlot[ev.sourceSlot] or 0) + 1
			end
			if slotPos ~= nil and not wasSkipped then
				ItemFlashPool.Flash(slotPos, Vector2.new(CELL, CELL))
			end
		elseif ev.eventType == EventType.Damage then
			local isProc = bit32.band(ev.flags, 4) ~= 0
			local statSlot = if isProc then 0 else ev.sourceSlot
			if isPlayerActor then
				enemyHp = ev.hpAfter
				enemyBlock = ev.blockAfter
				playerDamageBySlot[statSlot] = (playerDamageBySlot[statSlot] or 0) + ev.value
			else
				playerHp = ev.hpAfter
				playerBlock = ev.blockAfter
				enemyDamageBySlot[statSlot] = (enemyDamageBySlot[statSlot] or 0) + ev.value
			end
			if not wasSkipped then
				local isCrit = bit32.band(ev.flags, 1) ~= 0
				local color = if isCrit
					then COLOR_CRIT
					elseif isProc then COLOR_POISON
					else Color3.fromRGB(248, 113, 113)
				local text = if isCrit then formatNumber(ev.value) .. "!" else "-" .. formatNumber(ev.value)
				local jitter = math.random(-14, 14)
				local hitPos = if isPlayerActor
					then Vector2.new(272 + jitter, ARENA_Y + 68)
					else Vector2.new(88 + jitter, ARENA_Y + 68)
				FloatingTextPool.Spawn(hitPos, text, color)
				if isPlayerActor then
					playerLungeTimer = 0.12
					enemyHitFlashTimer = 0.10
					spawnProjectile(Vector2.new(112, 86), Vector2.new(250, 86), if isCrit then COLOR_CRIT else color)
				else
					enemyLungeTimer = 0.12
					playerHitFlashTimer = 0.10
					spawnProjectile(Vector2.new(248, 86), Vector2.new(110, 86), if isCrit then COLOR_CRIT else color)
				end
				if isCrit then
					shakeTimer = 0.08
				end
			end
		elseif ev.eventType == EventType.BlockGain then
			if isPlayerActor then
				playerBlock = ev.blockAfter
				playerDefenseBySlot[ev.sourceSlot] = (playerDefenseBySlot[ev.sourceSlot] or 0) + ev.value
			else
				enemyBlock = ev.blockAfter
			end
			if not wasSkipped then
				local pos = if slotPos ~= nil
					then Vector2.new(slotPos.X + 12, slotPos.Y)
					else Vector2.new(88, ARENA_Y + 84)
				FloatingTextPool.Spawn(pos, "+" .. formatNumber(ev.value), COLOR_BLOCK)
			end
		elseif ev.eventType == EventType.Heal then
			if isPlayerActor then
				playerHp = ev.hpAfter
				playerBleedLock = math.max(0, playerBleedLock - 0.08)
				if playerBleedLock <= 0.005 then
					playerStatuses.Bleed = 0
				end
				local healSlot = if bit32.band(ev.flags, 4) ~= 0 then 0 else ev.sourceSlot
				playerDefenseBySlot[healSlot] = (playerDefenseBySlot[healSlot] or 0) + ev.value
			else
				enemyHp = ev.hpAfter
				enemyBleedLock = math.max(0, enemyBleedLock - 0.08)
				if enemyBleedLock <= 0.005 then
					enemyStatuses.Bleed = 0
				end
			end
			if not wasSkipped then
				local pos = if slotPos ~= nil
					then Vector2.new(slotPos.X + 12, slotPos.Y)
					else Vector2.new(88, ARENA_Y + 104)
				FloatingTextPool.Spawn(pos, "+" .. formatNumber(ev.value), COLOR_BUFF_GREEN)
			end
		elseif ev.eventType == EventType.Miss then
			if not wasSkipped then
				FloatingTextPool.Spawn(
					Vector2.new(if isPlayerActor then 272 else 88, ARENA_Y + 82),
					"MISS",
					COLOR_MUTED
				)
			end
		elseif ev.eventType == EventType.StatusApply then
			local statusName = EventLogCodec.StatusNameById[ev.meta]
			if statusName ~= nil then
				local targetSelf = statusName == "Swift"
					or statusName == "Spike"
					or statusName == "Vamp"
					or statusName == "Regen"
					or statusName == "Focus"
					or statusName == "Agility"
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
			berserkActive = true
			if berserkGlowFrame ~= nil then
				berserkGlowFrame.Visible = true
			end
			if not wasSkipped then
				FloatingTextPool.Spawn(Vector2.new(180, ARENA_Y + 46), "BERSERK!", Color3.fromRGB(248, 113, 113))
				shakeTimer = 0.14
			end
		elseif ev.eventType == EventType.LethalSave then
			if not wasSkipped then
				FloatingTextPool.Spawn(Vector2.new(180, ARENA_Y + 70), "SAVED!", COLOR_GOLD)
			end
		end
	end

	if tickLimit >= replay.endTick and eventCursor > #replay.events and not isFinished and not waitingForResult then
		if wasSkipped or replay.winner ~= "Player" then
			showResult()
		else
			waitingForResult = true
			postWinDelay = 0.35
			if enemyTombstone ~= nil then
				enemyTombstone.Visible = true
			end
			updateHUD()
		end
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
	root.BackgroundTransparency = 1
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
	top.ZIndex = 20
	topRoundLbl = makeLabel(
		top,
		"RoundLbl",
		"ROUND 1/12",
		UDim2.fromOffset(230, 4),
		UDim2.fromOffset(118, 28),
		11,
		COLOR_GOLD,
		true,
		Enum.TextXAlignment.Right
	)

	-- 2. EnemyBagPanel (144 px, stitched dark-plum leather casing, 6x5 Cell 24x24 + Status Column)
	local enemyPanel = makeBox(
		root,
		"EnemyBagPanel",
		UDim2.fromOffset(0, ENEMY_Y),
		UDim2.fromOffset(360, ENEMY_H),
		Color3.fromRGB(48, 28, 46),
		COLOR_OUTLINE,
		2,
		3
	)
	enemyPanelRef = enemyPanel
	Figures.trim(enemyPanel, 360, ENEMY_H)
	for _, cx in { 76, 232 } do
		local clasp = Instance.new("Frame")
		clasp.Position = UDim2.fromOffset(cx, 6)
		clasp.Size = UDim2.fromOffset(6, 130)
		clasp.BackgroundColor3 = Color3.fromRGB(120, 78, 108)
		clasp.BackgroundTransparency = 0.55
		clasp.BorderSizePixel = 0
		clasp.ZIndex = 3
		clasp.Parent = enemyPanel
	end
	makeLabel(
		enemyPanel,
		"EnemyBagLbl",
		"ENEMY\n6x5",
		UDim2.fromOffset(10, 48),
		UDim2.fromOffset(64, 48),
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
	-- Enemy Status Column (right side of EnemyBagPanel)
	local eStatusBox = makeBox(
		enemyPanel,
		"EnemyStatusPanel",
		UDim2.fromOffset(244, 12),
		UDim2.fromOffset(104, 120),
		Color3.fromRGB(24, 14, 30),
		COLOR_GRID_LINE,
		1,
		4
	)
	makeLabel(
		eStatusBox,
		"Hdr",
		"STATUS",
		UDim2.fromOffset(0, 2),
		UDim2.fromOffset(104, 16),
		8,
		Color3.fromRGB(248, 113, 113),
		true,
		Enum.TextXAlignment.Center
	).ZIndex =
		5
	enemyStatusLbl = makeLabel(
		eStatusBox,
		"List",
		"CLEAR",
		UDim2.fromOffset(6, 20),
		UDim2.fromOffset(92, 94),
		9,
		COLOR_MUTED,
		true,
		Enum.TextXAlignment.Center
	)
	enemyStatusLbl.TextYAlignment = Enum.TextYAlignment.Top
	enemyStatusLbl.ZIndex = 5

	local eItems = Instance.new("Frame")
	eItems.Name = "EnemyItemsLayer"
	eItems.Size = UDim2.fromOffset(360, 640)
	eItems.BackgroundTransparency = 1
	eItems.ZIndex = 8
	eItems.Parent = root
	initTiles(eItems, Constants.ENEMY_GRID_ROWS * Constants.ENEMY_GRID_COLS)
	enemyItemsLayer = eItems

	-- 3. ArenaStage (226 px)
	local window = Instance.new("Frame")
	window.Name = "ArenaWindow"
	window.BackgroundTransparency = 1
	window.ClipsDescendants = true
	window.ZIndex = 4
	window.Parent = root
	arenaWindow = window
	local arena = makeBox(
		window,
		"ArenaStage",
		UDim2.fromOffset(0, ARENA_Y),
		UDim2.fromOffset(360, ARENA_H),
		Color3.fromRGB(18, 13, 30),
		COLOR_GRID_LINE,
		1,
		3
	)
	arena.ClipsDescendants = true
	arenaRef = arena
	Figures.forest(arena, ARENA_H)
	ParallaxBackdrop.Init(arena, 360, ARENA_H)

	-- Berserk crimson border overlay (pre-allocated)
	local bGlow = makeBox(
		arena,
		"BerserkGlow",
		UDim2.fromOffset(2, 2),
		UDim2.fromOffset(356, ARENA_H - 4),
		Color3.fromRGB(220, 38, 38),
		Color3.fromRGB(244, 63, 94),
		4,
		15
	)
	bGlow.BackgroundTransparency = 0.88
	bGlow.Visible = false
	berserkGlowFrame = bGlow

	-- Curved Stone Arena Island beneath Hero & Enemy
	local bIslandShadow = Instance.new("Frame")
	bIslandShadow.Position = UDim2.fromOffset(22, 140)
	bIslandShadow.Size = UDim2.fromOffset(316, 40)
	bIslandShadow.BackgroundColor3 = Color3.fromRGB(18, 20, 38)
	bIslandShadow.BorderSizePixel = 0
	bIslandShadow.ZIndex = 5
	bIslandShadow.Parent = arena
	local bsCorner = Instance.new("UICorner")
	bsCorner.CornerRadius = UDim.new(1, 0)
	bsCorner.Parent = bIslandShadow

	local bIsland = Instance.new("Frame")
	bIsland.Position = UDim2.fromOffset(26, 128)
	bIsland.Size = UDim2.fromOffset(308, 40)
	bIsland.BackgroundColor3 = Color3.fromRGB(58, 66, 110)
	bIsland.BorderSizePixel = 0
	bIsland.ZIndex = 5
	bIsland.Parent = arena
	local biCorner = Instance.new("UICorner")
	biCorner.CornerRadius = UDim.new(1, 0)
	biCorner.Parent = bIsland

	-- Floating Name + CP ribbon banners above Hero & Enemy
	local pRibbon = makeBox(
		arena,
		"PRibbon",
		UDim2.fromOffset(16, 10),
		UDim2.fromOffset(145, 24),
		Color3.fromRGB(44, 24, 72),
		COLOR_GOLD,
		1,
		6
	)
	playerNameLbl = makeLabel(
		pRibbon,
		"PlayerName",
		"HERO",
		UDim2.fromOffset(0, 0),
		UDim2.fromOffset(145, 24),
		10,
		COLOR_TEXT,
		true,
		Enum.TextXAlignment.Center
	)
	playerNameLbl.ZIndex = 7

	local eRibbon = makeBox(
		arena,
		"ERibbon",
		UDim2.fromOffset(199, 10),
		UDim2.fromOffset(145, 24),
		Color3.fromRGB(68, 22, 38),
		Color3.fromRGB(248, 113, 113),
		1,
		6
	)
	enemyNameLbl = makeLabel(
		eRibbon,
		"EnemyName",
		"ENEMY",
		UDim2.fromOffset(0, 0),
		UDim2.fromOffset(145, 24),
		10,
		Color3.fromRGB(248, 113, 113),
		true,
		Enum.TextXAlignment.Center
	)
	enemyNameLbl.ZIndex = 7

	local pCard = makeBox(
		arena,
		"PlayerCard",
		UDim2.fromOffset(PLAYER_CARD_BASE_X, PLAYER_CARD_BASE_Y),
		UDim2.fromOffset(100, 96),
		Color3.fromRGB(40, 32, 68),
		COLOR_GOLD,
		2,
		5
	)
	playerCard = pCard
	playerScale = Instance.new("UIScale")
	playerScale.Parent = pCard
	Figures.hero(pCard, 1.25, 4, 4)
	local pFlash = Instance.new("Frame")
	pFlash.Name = "HitFlash"
	pFlash.Size = UDim2.fromScale(1, 1)
	pFlash.BackgroundColor3 = Color3.new(1, 1, 1)
	pFlash.BackgroundTransparency = 1
	pFlash.BorderSizePixel = 0
	pFlash.ZIndex = 10
	pFlash.Parent = pCard
	playerHitFlash = pFlash

	local eCard = makeBox(
		arena,
		"EnemyCard",
		UDim2.fromOffset(ENEMY_CARD_BASE_X, ENEMY_CARD_BASE_Y),
		UDim2.fromOffset(100, 96),
		Color3.fromRGB(64, 24, 38),
		Color3.fromRGB(248, 113, 113),
		2,
		5
	)
	enemyCard = eCard
	enemyScale = Instance.new("UIScale")
	enemyScale.Parent = eCard
	Figures.foe(eCard)
	local eFlash = Instance.new("Frame")
	eFlash.Name = "HitFlash"
	eFlash.Size = UDim2.fromScale(1, 1)
	eFlash.BackgroundColor3 = Color3.new(1, 1, 1)
	eFlash.BackgroundTransparency = 1
	eFlash.BorderSizePixel = 0
	eFlash.ZIndex = 10
	eFlash.Parent = eCard
	enemyHitFlash = eFlash

	local tomb = makeBox(
		eCard,
		"Tombstone",
		UDim2.fromOffset(18, 12),
		UDim2.fromOffset(64, 72),
		Color3.fromRGB(71, 85, 105),
		Color3.fromRGB(148, 163, 184),
		2,
		11
	)
	tomb.Visible = false
	makeLabel(
		tomb,
		"Cross",
		"†",
		UDim2.fromOffset(0, 6),
		UDim2.fromOffset(64, 58),
		30,
		Color3.fromRGB(226, 232, 240),
		true,
		Enum.TextXAlignment.Center
	).ZIndex =
		12
	enemyTombstone = tomb

	-- Pre-allocated Projectile Pool (8 lightweight bolts)
	table.clear(projectiles)
	for i = 1, 8 do
		local pFrame = makeBox(
			arena,
			"Proj_" .. tostring(i),
			UDim2.fromOffset(0, 0),
			UDim2.fromOffset(10, 10),
			COLOR_GOLD,
			COLOR_OUTLINE,
			1,
			14
		)
		pFrame.Visible = false
		table.insert(projectiles, {
			frame = pFrame,
			active = false,
			t = 0,
			dur = 0.12,
			fromPos = Vector2.zero,
			toPos = Vector2.zero,
		})
	end

	-- Pre-allocated Center Round Intro Callout Banner ("ROUND X" -> "BATTLE!")
	local cBanner = makeBox(
		arena,
		"IntroCallout",
		UDim2.fromOffset(70, 74),
		UDim2.fromOffset(220, 48),
		Color3.fromRGB(36, 18, 64),
		COLOR_GOLD,
		2,
		32
	)
	cBanner.BackgroundTransparency = 0.23
	cBanner.Visible = false
	calloutBanner = cBanner
	calloutLbl = makeLabel(
		cBanner,
		"Txt",
		"ROUND 1",
		UDim2.fromOffset(0, 0),
		UDim2.fromOffset(220, 48),
		22,
		COLOR_GOLD,
		true,
		Enum.TextXAlignment.Center
	)
	calloutLbl.TextStrokeColor3 = COLOR_OUTLINE
	calloutLbl.TextStrokeTransparency = 0.15
	calloutLbl.ZIndex = 33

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
	ctrlStripRef = ctrl
	timerLbl = makeLabel(
		ctrl,
		"Timer",
		string.format("%.2f", Constants.ADVENTURE_TIMER_TICKS * Constants.TICK_MS / 1000),
		UDim2.fromOffset(8, 4),
		UDim2.fromOffset(64, 26),
		15,
		COLOR_TEXT,
		true,
		Enum.TextXAlignment.Center
	)

	local function makeSpeedButton(name: string, x: number, w: number, text: string): TextButton
		local btn = Instance.new("TextButton")
		btn.Name = name
		btn.Position = UDim2.fromOffset(x, 2)
		btn.Size = UDim2.fromOffset(w, 30)
		btn.BackgroundColor3 = COLOR_UNLOCKED
		btn.BorderSizePixel = 0
		btn.Font = Enum.Font.GothamBold
		btn.TextSize = 12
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
	skBtn.Position = UDim2.fromOffset(266, 2)
	skBtn.Size = UDim2.fromOffset(84, 30)
	skBtn.BackgroundColor3 = Color3.fromRGB(153, 84, 20)
	skBtn.BorderSizePixel = 0
	skBtn.Font = Enum.Font.GothamBold
	skBtn.TextSize = 12
	skBtn.TextColor3 = COLOR_TEXT
	skBtn.Text = "SKIP >>"
	skBtn.ZIndex = 6
	skBtn.Parent = ctrl
	UITheme.styleBevel(skBtn, "PrimaryGold")

	-- 5. HeroBagPanel (200 px, stitched dark-plum leather casing, 8x6 + 2x6 Live Buff Tray)
	local host = Instance.new("Frame")
	host.Name = "MovingBag"
	host.ClipsDescendants = true
	host.Size = UDim2.fromOffset(360, HERO_H)
	host.BackgroundTransparency = 1
	host.ZIndex = 10
	host.Parent = root
	bagHost = host
	bagScale = Instance.new("UIScale")
	bagScale.Parent = host
	local heroPanel = makeBox(
		host,
		"BattleHeroBag",
		UDim2.fromOffset(0, 0),
		UDim2.fromOffset(360, HERO_H),
		Color3.fromRGB(48, 30, 52),
		COLOR_OUTLINE,
		2,
		3
	)

	heroPanel.BackgroundColor3 = Color3.fromRGB(22, 16, 36)
	local flap = makeBox(
		heroPanel,
		"Lid",
		UDim2.fromOffset(45, 5),
		UDim2.fromOffset(254, 33),
		Color3.fromRGB(57, 34, 66),
		Color3.fromRGB(129, 78, 103),
		1,
		2
	)
	bagPanel = flap
	Figures.trim(flap, 254, 33)
	for i = 1, 4 do
		local x = if i == 1 then 51 else 104 + (i - 2) * 46
		local slot = makeLabel(
			heroPanel,
			"Companion" .. i,
			"",
			UDim2.fromOffset(x, 7),
			UDim2.fromOffset(42, 19),
			9,
			if i == 1 then Color3.fromRGB(88, 220, 255) else COLOR_GOLD,
			true,
			Enum.TextXAlignment.Center
		)
		slot.ZIndex = 6
		slot.BackgroundTransparency = 0
		slot.BackgroundColor3 = Color3.fromRGB(58, 41, 85)
		companions[i] = slot
	end
	heroBagTitle = makeLabel(
		heroPanel,
		"HeroBagHeader",
		"BACKPACK",
		UDim2.fromOffset(HERO_GRID_X + 14, 26),
		UDim2.fromOffset(156, 13),
		10,
		COLOR_MUTED,
		true,
		Enum.TextXAlignment.Center
	)
	heroBagTitle.BackgroundTransparency = 0
	heroBagTitle.BackgroundColor3 = Color3.fromRGB(57, 34, 66)
	heroBagTitle.ZIndex = 6
	local buffHeading = makeLabel(
		heroPanel,
		"BuffHeader",
		"BUFFS",
		UDim2.fromOffset(BUFF_TRAY_X - 4, 10),
		UDim2.fromOffset(44, 22),
		9,
		COLOR_BUFF_GREEN,
		true,
		Enum.TextXAlignment.Center
	)
	buffHeading.ZIndex = 6

	for row = 1, Constants.GRID_MAX_ROWS do
		for col = 1, Constants.GRID_MAX_COLS do
			local idx = GridMath.toRowMajorIndex(col, row)
			local cx = math.round(HERO_GRID_X + (col - 1) * CELL)
			local cy = math.round(44 + (row - 1) * CELL)
			local cellBg = if (col + row) % 2 == 0 then COLOR_UNLOCKED_CELL else COLOR_UNLOCKED_ALT
			local cell, stroke = makeBox(
				heroPanel,
				"HCell_" .. tostring(idx),
				UDim2.fromOffset(cx, cy),
				UDim2.fromOffset(CELL, CELL),
				cellBg,
				COLOR_UNLOCKED_BORDER,
				1,
				4
			)
			Skin.grid(cell)
			heroGridCells[idx] = cell
			heroGridStrokes[idx] = stroke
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
	hItems.Position = UDim2.fromOffset(0, -HERO_Y)
	hItems.Parent = host
	initTiles(hItems, Constants.GRID_MAX_CELLS)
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

	-- Top-right View Bag Toggle (visible once finished)
	local vbBtn = Instance.new("TextButton")
	vbBtn.Name = "ViewBagBtn"
	vbBtn.Position = UDim2.fromOffset(252, 6)
	vbBtn.Size = UDim2.fromOffset(98, 24)
	vbBtn.BackgroundColor3 = Color3.fromRGB(76, 29, 149)
	vbBtn.BorderSizePixel = 0
	vbBtn.Font = Enum.Font.Code
	vbBtn.TextSize = 9
	vbBtn.TextColor3 = COLOR_GOLD
	vbBtn.Text = "VIEW BAG"
	vbBtn.Visible = false
	vbBtn.ZIndex = 55
	vbBtn.Parent = root
	UITheme.styleBevel(vbBtn, "AccentPurple")
	viewBagBtn = vbBtn

	-- Ref-Accurate Post-Battle Stats Modal (matches 21-round-win-attack-stats.jpg)
	local banner = makeBox(
		root,
		"ResultBanner",
		UDim2.fromOffset(18, 72),
		UDim2.fromOffset(324, 496),
		Color3.fromRGB(22, 16, 36),
		COLOR_GOLD,
		2,
		50
	)
	banner.Visible = false
	resultBanner = banner

	local hdrRibbon = makeBox(
		banner,
		"HeaderRibbon",
		UDim2.fromOffset(62, 10),
		UDim2.fromOffset(200, 56),
		Color3.fromRGB(64, 34, 108),
		COLOR_GOLD,
		2,
		51
	)
	resultHeaderLbl = makeLabel(
		hdrRibbon,
		"Round",
		"ROUND 1/12",
		UDim2.fromOffset(0, 4),
		UDim2.fromOffset(200, 18),
		10,
		Color3.fromRGB(226, 232, 240),
		true,
		Enum.TextXAlignment.Center
	)
	resultHeaderLbl.ZIndex = 52
	resultTitleLbl = makeLabel(
		hdrRibbon,
		"Title",
		"WIN",
		UDim2.fromOffset(0, 20),
		UDim2.fromOffset(200, 32),
		24,
		COLOR_GOLD,
		true,
		Enum.TextXAlignment.Center
	)
	resultTitleLbl.ZIndex = 52
	resultSubLbl = makeLabel(
		banner,
		"Sub",
		"",
		UDim2.fromOffset(12, 68),
		UDim2.fromOffset(300, 18),
		9,
		COLOR_MUTED,
		true,
		Enum.TextXAlignment.Center
	)
	resultSubLbl.ZIndex = 51

	-- Upper Summary Card: Hero Figure (left) + 12-Round Progress Map (right)
	local upperCard = makeBox(
		banner,
		"UpperCard",
		UDim2.fromOffset(12, 90),
		UDim2.fromOffset(300, 112),
		Color3.fromRGB(30, 22, 48),
		COLOR_GRID_LINE,
		1,
		51
	)
	local heroMini = makeBox(
		upperCard,
		"HeroMini",
		UDim2.fromOffset(10, 10),
		UDim2.fromOffset(88, 92),
		Color3.fromRGB(44, 30, 74),
		COLOR_GOLD,
		1,
		52
	)
	Figures.hero(heroMini, 1.0, 8, 8)
	makeLabel(
		heroMini,
		"Lbl",
		"HERO",
		UDim2.fromOffset(0, 74),
		UDim2.fromOffset(88, 16),
		8,
		COLOR_GOLD,
		true,
		Enum.TextXAlignment.Center
	).ZIndex =
		53

	local mapBox = makeBox(
		upperCard,
		"ChapterMap",
		UDim2.fromOffset(106, 10),
		UDim2.fromOffset(184, 92),
		Color3.fromRGB(18, 30, 36),
		COLOR_GRID_LINE,
		1,
		52
	)
	makeLabel(
		mapBox,
		"MapTitle",
		"CHAPTER 1 PATH",
		UDim2.fromOffset(0, 4),
		UDim2.fromOffset(184, 16),
		8,
		Color3.fromRGB(134, 239, 172),
		true,
		Enum.TextXAlignment.Center
	).ZIndex =
		53
	-- Connecting rails (2 rows of 6 nodes)
	local rail1 = Instance.new("Frame")
	rail1.Position = UDim2.fromOffset(22, 39)
	rail1.Size = UDim2.fromOffset(140, 2)
	rail1.BackgroundColor3 = Color3.fromRGB(120, 96, 62)
	rail1.BorderSizePixel = 0
	rail1.ZIndex = 53
	rail1.Parent = mapBox
	local rail2 = Instance.new("Frame")
	rail2.Position = UDim2.fromOffset(22, 69)
	rail2.Size = UDim2.fromOffset(140, 2)
	rail2.BackgroundColor3 = Color3.fromRGB(120, 96, 62)
	rail2.BorderSizePixel = 0
	rail2.ZIndex = 53
	rail2.Parent = mapBox
	local railV = Instance.new("Frame")
	railV.Position = UDim2.fromOffset(161, 39)
	railV.Size = UDim2.fromOffset(2, 32)
	railV.BackgroundColor3 = Color3.fromRGB(120, 96, 62)
	railV.BorderSizePixel = 0
	railV.ZIndex = 53
	railV.Parent = mapBox

	table.clear(mapNodes)
	table.clear(mapNodeStrokes)
	for r = 1, TOTAL_CHAPTER_ROUNDS do
		local rowIdx = if r <= 6 then 0 else 1
		local colIdx = if r <= 6 then (r - 1) else (12 - r)
		local nx = 14 + colIdx * 28
		local ny = if rowIdx == 0 then 32 else 62
		local node, nStroke = makeBox(
			mapBox,
			"Node_" .. tostring(r),
			UDim2.fromOffset(nx, ny),
			UDim2.fromOffset(16, 16),
			Color3.fromRGB(48, 38, 72),
			COLOR_GRID_LINE,
			1,
			54
		)
		local txt = if r == 12 then "B" elseif r == 6 then "M" else tostring(r)
		makeLabel(
			node,
			"N",
			txt,
			UDim2.fromOffset(0, 0),
			UDim2.fromOffset(16, 16),
			7,
			COLOR_OUTLINE,
			true,
			Enum.TextXAlignment.Center
		).ZIndex =
			55
		mapNodes[r] = node
		mapNodeStrokes[r] = nStroke
	end

	-- 3 Interactive Stat Tabs: ATTACK | DEFENSE | TAKEN
	table.clear(statsTabBtns)
	local tabSpecs: { { key: StatsTab, label: string, x: number } } = {
		{ key = "Attack", label = "ATTACK", x = 12 },
		{ key = "Defense", label = "DEFENSE", x = 114 },
		{ key = "Taken", label = "TAKEN", x = 216 },
	}
	for i = 1, #tabSpecs do
		local spec = tabSpecs[i]
		local tBtn = Instance.new("TextButton")
		tBtn.Name = "StatsTab_" .. spec.key
		tBtn.Position = UDim2.fromOffset(spec.x, 212)
		tBtn.Size = UDim2.fromOffset(96, 26)
		tBtn.BackgroundColor3 = COLOR_UNLOCKED_ALT
		tBtn.BorderSizePixel = 0
		tBtn.Font = Enum.Font.Code
		tBtn.TextSize = 10
		tBtn.TextColor3 = COLOR_MUTED
		tBtn.Text = spec.label
		tBtn.ZIndex = 52
		tBtn.Parent = banner
		local st = Instance.new("UIStroke")
		st.Color = COLOR_GRID_LINE
		st.Thickness = 1
		st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		st.Parent = tBtn
		statsTabBtns[spec.key] = tBtn

		table.insert(
			connections,
			tBtn.Activated:Connect(function()
				activeStatsTab = spec.key
				refreshStatsRows()
			end)
		)
	end

	-- Top 5 Pre-Allocated Stat Rows
	table.clear(statRows)
	for i = 1, 5 do
		local ry = 244 + (i - 1) * 38
		local rowFrame = makeBox(
			banner,
			"StatRow_" .. tostring(i),
			UDim2.fromOffset(12, ry),
			UDim2.fromOffset(300, 34),
			Color3.fromRGB(34, 24, 54),
			COLOR_GRID_LINE,
			1,
			51
		)
		local badge = makeBox(
			rowFrame,
			"Badge",
			UDim2.fromOffset(4, 4),
			UDim2.fromOffset(26, 26),
			Color3.fromRGB(76, 29, 149),
			COLOR_OUTLINE,
			1,
			52
		)
		local badgeLbl = makeLabel(
			badge,
			"Tag",
			"--",
			UDim2.fromOffset(0, 0),
			UDim2.fromOffset(26, 26),
			9,
			COLOR_TEXT,
			true,
			Enum.TextXAlignment.Center
		)
		badgeLbl.ZIndex = 53
		local nameLbl = makeLabel(
			rowFrame,
			"ItemName",
			"Item",
			UDim2.fromOffset(36, 2),
			UDim2.fromOffset(146, 15),
			9,
			COLOR_TEXT,
			true
		)
		nameLbl.ZIndex = 52
		local valLbl = makeLabel(
			rowFrame,
			"Value",
			"0",
			UDim2.fromOffset(182, 2),
			UDim2.fromOffset(58, 15),
			9,
			COLOR_GOLD,
			true,
			Enum.TextXAlignment.Right
		)
		valLbl.ZIndex = 52
		local barBg = makeBox(
			rowFrame,
			"BarBg",
			UDim2.fromOffset(36, 19),
			UDim2.fromOffset(204, 10),
			Color3.fromRGB(16, 12, 26),
			COLOR_OUTLINE,
			1,
			52
		)
		local barFill = Instance.new("Frame")
		barFill.Size = UDim2.fromScale(0, 1)
		barFill.BackgroundColor3 = Color3.fromRGB(56, 189, 248)
		barFill.BorderSizePixel = 0
		barFill.ZIndex = 53
		barFill.Parent = barBg
		local actLbl = makeLabel(
			rowFrame,
			"Act",
			"Act: 0",
			UDim2.fromOffset(246, 2),
			UDim2.fromOffset(48, 15),
			8,
			COLOR_MUTED,
			true,
			Enum.TextXAlignment.Right
		)
		actLbl.ZIndex = 52
		local pctLbl = makeLabel(
			rowFrame,
			"Pct",
			"0.0%",
			UDim2.fromOffset(246, 17),
			UDim2.fromOffset(48, 15),
			9,
			COLOR_TEXT,
			true,
			Enum.TextXAlignment.Right
		)
		pctLbl.ZIndex = 52

		statRows[i] = {
			row = rowFrame,
			badge = badge,
			badgeLbl = badgeLbl,
			nameLbl = nameLbl,
			valLbl = valLbl,
			barFill = barFill,
			actLbl = actLbl,
			pctLbl = pctLbl,
		}
	end

	-- Bottom NEXT ROUND Button (exact preserved path: BattleScreen.ResultBanner.BackToPrepBtn)
	local bBtn = Instance.new("TextButton")
	bBtn.Name = "BackToPrepBtn"
	bBtn.Position = UDim2.fromOffset(52, 444)
	bBtn.Size = UDim2.fromOffset(220, 40)
	bBtn.BackgroundColor3 = Color3.fromRGB(180, 118, 22)
	bBtn.Font = Enum.Font.Code
	bBtn.TextSize = 13
	bBtn.TextColor3 = COLOR_TEXT
	bBtn.Text = "NEXT ROUND"
	bBtn.ZIndex = 52
	bBtn.Parent = banner
	UITheme.styleBevel(bBtn, "PrimaryGold")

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
				introTimer = 0
				if calloutBanner ~= nil then
					calloutBanner.Visible = false
				end
				currentTickFloat = activeReplay.endTick
				consumeEventsUpTo(activeReplay.endTick, true)
			end
		end)
	)
	table.insert(
		connections,
		vbBtn.Activated:Connect(function()
			if resultBanner ~= nil then
				local nextVis = not resultBanner.Visible
				resultBanner.Visible = nextVis
				vbBtn.Text = if nextVis then "VIEW BAG" else "VIEW STATS"
			end
		end)
	)
	table.insert(
		connections,
		bBtn.Activated:Connect(function()
			if exitingToPrep then
				return
			end
			exitingToPrep = true
			FloatingTextPool.Clear()
			ItemFlashPool.Clear()
			resetProjectiles()
			if resultBanner ~= nil then
				resultBanner.Visible = false
			end
			if viewBagBtn ~= nil then
				viewBagBtn.Visible = false
			end
			local cb = onBackCallback
			if cb then
				cb()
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
	exitingToPrep = false
	introTimer = 0.62
	postWinDelay = 0
	waitingForResult = false
	shakeTimer = 0
	playerLungeTimer = 0
	enemyLungeTimer = 0
	playerHitFlashTimer = 0
	enemyHitFlashTimer = 0
	berserkActive = false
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
	table.clear(playerDamageBySlot)
	table.clear(playerDefenseBySlot)
	table.clear(playerActBySlot)
	table.clear(enemyDamageBySlot)
	table.clear(enemyActBySlot)

	local roundNum = payload.round or 1
	if topRoundLbl ~= nil then
		topRoundLbl.Text = string.format("ROUND %d/%d", roundNum, TOTAL_CHAPTER_ROUNDS)
	end
	if berserkGlowFrame ~= nil then
		berserkGlowFrame.Visible = false
	end
	if enemyTombstone ~= nil then
		enemyTombstone.Visible = false
	end
	if viewBagBtn ~= nil then
		viewBagBtn.Visible = false
	end
	if playerHitFlash ~= nil then
		playerHitFlash.BackgroundTransparency = 1
	end
	if enemyHitFlash ~= nil then
		enemyHitFlash.BackgroundTransparency = 1
	end
	if playerCard ~= nil then
		playerCard.Position = UDim2.fromOffset(PLAYER_CARD_BASE_X, PLAYER_CARD_BASE_Y)
	end
	if enemyCard ~= nil then
		enemyCard.Position = UDim2.fromOffset(ENEMY_CARD_BASE_X, ENEMY_CARD_BASE_Y)
	end

	-- Style Hero 8x6 grid mask (bright unlocked / recessed locked contrast)
	local tierDef = BackpackTiers.getTier(tierId)
	if bagPanel then
		Figures.colorBag(bagPanel, tierDef.unlockedCount)
	end
	if heroBagTitle then
		heroBagTitle.Text = string.upper(tierDef.id) .. "  ◆  " .. tierDef.unlockedCount .. " SLOTS"
		heroBagTitle.TextColor3 = COLOR_GOLD
	end
	for idx = 1, Constants.GRID_MAX_CELLS do
		local f = heroGridCells[idx]
		if f ~= nil then
			local col = ((idx - 1) % Constants.GRID_MAX_COLS) + 1
			local row = math.floor((idx - 1) / Constants.GRID_MAX_COLS) + 1
			Skin.apply(f, idx, tierDef.mask, tierDef.unlockedCount)
			local unlocked = tierDef.mask[idx]
			if unlocked then
				f.BackgroundColor3 = if (col + row) % 2 == 0 then COLOR_UNLOCKED_CELL else COLOR_UNLOCKED_ALT
				f.BackgroundTransparency = 0
			else
				f.BackgroundColor3 = COLOR_LOCKED_CELL
				f.BackgroundTransparency = 1
			end
			local stroke = heroGridStrokes[idx]
			if stroke ~= nil then
				stroke.Color = if unlocked then COLOR_UNLOCKED_BORDER else COLOR_LOCKED_BORDER
				stroke.Transparency = if unlocked then 0 else 1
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
		enemySlotPos,
		enemyItemVisuals
	)
	populateStaticBagItems(
		heroItemsLayer,
		playerItems,
		HERO_GRID_X,
		HERO_GRID_Y,
		Constants.GRID_MAX_COLS,
		playerSlotPos,
		playerItemVisuals
	)

	FloatingTextPool.Clear()
	ItemFlashPool.Clear()
	resetProjectiles()
	updateControlLabels()
	updateHUD()

	resetPanelPositions()
	root.Visible = true
	if calloutBanner ~= nil and calloutLbl ~= nil then
		calloutBanner.Position = UDim2.fromOffset(70, 58)
		calloutLbl.Text = "ROUND " .. tostring(roundNum)
		calloutBanner.Visible = true
	end

	-- Frame-batched replay loop (single HUD update per RenderStepped)
	renderConn = RunService.RenderStepped:Connect(function(dt: number)
		if moving then
			ParallaxBackdrop.Step(dt, 90)
			return
		end
		FloatingTextPool.Step(dt)
		ItemFlashPool.Step(dt)
		stepProjectiles(dt)

		if exitingToPrep then
			ParallaxBackdrop.Step(dt, 140)
			return
		end

		-- Hit flashes & lunge/shake motion
		if playerHitFlashTimer > 0 then
			playerHitFlashTimer = math.max(0, playerHitFlashTimer - dt)
			if playerHitFlash ~= nil then
				playerHitFlash.BackgroundTransparency = if playerHitFlashTimer > 0 then 0.35 else 1
			end
		end
		if enemyHitFlashTimer > 0 then
			enemyHitFlashTimer = math.max(0, enemyHitFlashTimer - dt)
			if enemyHitFlash ~= nil then
				enemyHitFlash.BackgroundTransparency = if enemyHitFlashTimer > 0 then 0.35 else 1
			end
		end
		local pLunge = 0
		if playerLungeTimer > 0 then
			playerLungeTimer = math.max(0, playerLungeTimer - dt)
			pLunge = math.round(math.sin((playerLungeTimer / 0.12) * math.pi) * 14)
		end
		local eLunge = 0
		if enemyLungeTimer > 0 then
			enemyLungeTimer = math.max(0, enemyLungeTimer - dt)
			eLunge = -math.round(math.sin((enemyLungeTimer / 0.12) * math.pi) * 14)
		end
		local sx, sy = 0, 0
		if shakeTimer > 0 then
			shakeTimer = math.max(0, shakeTimer - dt)
			if shakeTimer > 0 then
				sx = math.random(-3, 3)
				sy = math.random(-2, 2)
			end
		end
		if playerCard ~= nil then
			playerCard.Position = UDim2.fromOffset(PLAYER_CARD_BASE_X + pLunge + sx, PLAYER_CARD_BASE_Y + sy)
		end
		if enemyCard ~= nil then
			enemyCard.Position = UDim2.fromOffset(ENEMY_CARD_BASE_X + eLunge - sx, ENEMY_CARD_BASE_Y - sy)
		end

		-- Round intro phase ("ROUND X" -> "BATTLE!") before combat ticks begin
		if introTimer > 0 then
			introTimer = math.max(0, introTimer - dt)
			ParallaxBackdrop.Step(dt, 18)
			if calloutBanner ~= nil and calloutLbl ~= nil then
				local beat = if introTimer > 0.29 then (0.62 - introTimer) / 0.33 else (0.29 - introTimer) / 0.29
				calloutBanner.Position = UDim2.fromOffset(70, 74 - math.round(16 * (1 - beat) ^ 4))
				calloutLbl.TextSize = 22 + math.round(3 * math.sin(beat * math.pi))
				if introTimer <= 0 then
					calloutBanner.Visible = false
					consumeEventsUpTo(0, false)
					updateHUD()
				elseif introTimer <= 0.29 then
					calloutLbl.Text = "BATTLE!"
				end
			end
			return
		end

		if waitingForResult then
			postWinDelay -= dt
			if postWinDelay <= 0 then
				showResult()
			end
			return
		end

		if not isPaused and not isFinished then
			ParallaxBackdrop.Step(dt, 18 * activeSpeed)
			currentTickFloat += dt * Constants.TICKS_PER_SECOND * activeSpeed
			local tickNow = math.floor(currentTickFloat)
			consumeEventsUpTo(tickNow, false)
			stepItemVisuals(playerItemVisuals, tickNow, dt)
			stepItemVisuals(enemyItemVisuals, tickNow, dt)
			updateHUD()
		end
	end)
end

function BattleReplayer.SetSpeed3xUnlocked(unlocked: boolean)
	speed3xUnlocked = unlocked
	if not unlocked and activeSpeed == 3 then
		activeSpeed = 2
	end
	updateControlLabels()
end

function BattleReplayer.Stop()
	if renderConn ~= nil then
		renderConn:Disconnect()
		renderConn = nil
	end
	resetPanelPositions()
	resetProjectiles()
	FloatingTextPool.Clear()
	ItemFlashPool.Clear()
	if calloutBanner ~= nil then
		calloutBanner.Visible = false
	end
	if viewBagBtn ~= nil then
		viewBagBtn.Visible = false
	end
	if resultBanner ~= nil then
		resultBanner.Visible = false
	end
	if rootFrame ~= nil then
		rootFrame.Visible = false
	end
	exitingToPrep = false
	waitingForResult = false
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
	table.clear(companions)
	bagPanel = nil
	heroBagTitle = nil
	table.clear(pools)
	table.clear(heroGridCells)
	table.clear(heroGridStrokes)
	table.clear(playerSlotPos)
	table.clear(enemySlotPos)
	table.clear(playerItemVisuals)
	table.clear(enemyItemVisuals)
	table.clear(projectiles)
	table.clear(mapNodes)
	table.clear(mapNodeStrokes)
	table.clear(statsTabBtns)
	table.clear(statRows)
	if rootFrame ~= nil then
		rootFrame:Destroy()
	end
	rootFrame = nil
	enemyPanelRef = nil
	arenaRef = nil
	arenaWindow = nil
	bagHost = nil
	bagScale = nil
	playerScale = nil
	enemyScale = nil
	ctrlStripRef = nil

	enemyItemsLayer = nil
	heroItemsLayer = nil
	topRoundLbl = nil
	resultBanner = nil
	viewBagBtn = nil
	calloutBanner = nil
	calloutLbl = nil
	berserkGlowFrame = nil
	enemyTombstone = nil
end

return BattleReplayer
