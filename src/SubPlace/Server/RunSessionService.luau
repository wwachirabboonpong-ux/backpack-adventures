--!strict
-- Authoritative In-Run 12-Round Session Service (Server-Only).
-- Controls Gold, 3 Hearts, 4-Slot Shop (Server RNG, SALE 12%, Lock, Reroll +1G/10),
-- Drag-to-Sell (ActualPaidPrice anti-arbitrage), Pet Mimic Instant Merge, and Deferred Merge.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Deck = require(Shared.Engine.DeckMigration)
local Meta = require(Shared.Configs.MetaCatalog)
local StagePrep = require(Shared.Engine.StagePrep)
local CombatLoadout = require(Shared.Engine.CombatLoadout)
local Constants = require(Shared.Constants)
local ItemCatalog = require(Shared.Configs.ItemCatalog)
local Chapter1Config = require(Shared.Configs.Chapter1Config)
local BackpackTiers = require(Shared.Configs.BackpackTiers)
local GridMath = require(Shared.Engine.GridMath)
local MergeEngine = require(Shared.Engine.MergeEngine)
local DeterministicRng = require(Shared.Engine.DeterministicRng)
local BoardCompiler = require(Shared.Engine.BoardCompiler)
local CombatSimulator = require(Shared.Engine.CombatSimulator)
local HandoffSecurity = require(Shared.Engine.HandoffSecurity)
local ItemSchema = require(Shared.Types.ItemSchema)
local CombatTypes = require(Shared.Types.CombatTypes)
local ProfileTypes = require(Shared.Types.ProfileTypes)
local SimulationQueue = require(script.Parent.SimulationQueue)
local AnalyticsHelper = require(script.Parent.AnalyticsHelper)

type ItemInstance = ItemSchema.ItemInstance
type BackpackTierId = ItemSchema.BackpackTierId
type CombatantStats = CombatTypes.CombatantStats

export type ShopSlot = {
	index: number,
	configId: string?,
	price: number,
	basePrice: number,
	isSale: boolean,
	locked: boolean,
	sold: boolean,
}

export type RunSession = {
	heroClass: string,
	userId: number,
	matchToken: string,
	loadout: ProfileTypes.RunLoadout?,
	phoenixArmed: boolean,
	chapterId: number,
	round: number,
	hearts: number,
	gold: number,
	rerollCount: number,
	petEnergy: number,
	petEnergyMax: number,
	phase: "Prep" | "Battle" | "Victory" | "Defeat",
	reviveUsed: boolean,
	reviveGemsSpent: number,
	gemsAvailable: number,
	isPractice: boolean,
	speed3xUnlocked: boolean,
	baseMaxHp: number,
	baseTotalAtk: number,
	baseInitialBlock: number,
	bonusCritChance: number,
	firstMergeLogged: boolean,
	tierId: BackpackTierId,
	unlockedTierId: BackpackTierId,
	items: { ItemInstance },
	shopSlots: { ShopSlot },
	discoveredIds: { [string]: boolean },
	lastPlacedUid: string?,
	lastMergeNotice: string?,
	lastMergedNames: { string },
	nextUidCounter: number,
	rng: DeterministicRng.Rng,
}

local sessions: { [number]: RunSession } = {}

local RunSessionService = {}

local function isFiniteInt(n: any): boolean
	return typeof(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge and math.floor(n) == n
end

local function isValidTierId(tierId: any): boolean
	return tierId == "Base" or tierId == "Rare" or tierId == "Legendary"
end

local function allocUid(session: RunSession): string
	session.nextUidCounter += 1
	return "it_" .. tostring(session.nextUidCounter)
end

local function computeRerollCost(rerollCount: number): number
	-- Patch 1.36.0: starts at 1G, +1G every 10 rerolls in the same round.
	return 1 + math.floor(rerollCount / 10)
end

local function rollRarity(session: RunSession): string
	local weights = Chapter1Config.getShopWeights(session.round)
	local roll = (session.rng:nextInt() % 100) + 1
	if roll <= weights.Common then
		return "Common"
	elseif roll <= weights.Common + weights.Uncommon then
		return "Uncommon"
	elseif roll <= weights.Common + weights.Uncommon + weights.Rare then
		return "Rare"
	end
	return "Epic"
end

local function pickItemFromRarity(session: RunSession, rarity: string): string
	local classRoll = session.rng:nextFloat() * 100
	return ItemCatalog.pick(session.heroClass, rarity, classRoll, session.rng:nextInt())
end

local function rollShop(session: RunSession, forceAll: boolean)
	for i = 1, 4 do
		local existing = session.shopSlots[i]
		if existing ~= nil and existing.locked and not existing.sold and not forceAll then
			continue
		end
		local rarity = rollRarity(session)
		local configId = pickItemFromRarity(session, rarity)
		local cfg = ItemCatalog.get(configId)
		local isSale = session.rng:chance(0.12) -- 12% SALE chance
		local price = if isSale then math.max(1, math.floor(cfg.basePrice * 0.5)) else cfg.basePrice

		session.shopSlots[i] = {
			index = i,
			configId = configId,
			price = price,
			basePrice = cfg.basePrice,
			isSale = isSale,
			locked = false,
			sold = false,
		}
	end
end

local function buildGridOccupancy(session: RunSession): { [number]: string }
	local occ: { [number]: string } = {}
	for i = 1, #session.items do
		local item = session.items[i]
		if not item.inHoldingTray then
			local cfg = ItemCatalog.ById[item.configId]
			if cfg ~= nil then
				local cells = GridMath.getOccupiedCells(cfg.footprint, item.rotation, item.gridCol, item.gridRow)
				for c = 1, #cells do
					local cell = cells[c]
					if GridMath.getCellState(session.tierId, cell.col, cell.row) == "Unlocked" then
						occ[GridMath.toRowMajorIndex(cell.col, cell.row)] = item.uid
					end
				end
			end
		end
	end
	return occ
end

local function findFirstFreePlacement(session: RunSession, configId: string): (boolean, number, number, number)
	local cfg = ItemCatalog.get(configId)
	local occ = buildGridOccupancy(session)
	local rotations = { 0, 90, 180, 270 }
	for row = 1, Constants.GRID_MAX_ROWS do
		for col = 1, Constants.GRID_MAX_COLS do
			for rIdx = 1, #rotations do
				local rot = rotations[rIdx]
				if GridMath.canPlaceItem(occ, session.tierId, cfg.footprint, rot, col, row, nil) then
					return true, col, row, rot
				end
			end
		end
	end
	return false, 0, 0, 0
end

local function relocateLockedItems(session: RunSession)
	local nextY = 12
	for i = 1, #session.items do
		local item = session.items[i]
		if not item.inHoldingTray then
			local cfg = ItemCatalog.get(item.configId)
			local cells = GridMath.getOccupiedCells(cfg.footprint, item.rotation, item.gridCol, item.gridRow)
			local bad = false
			for c = 1, #cells do
				if GridMath.getCellState(session.tierId, cells[c].col, cells[c].row) ~= "Unlocked" then
					bad = true
					break
				end
			end
			if bad then
				item.gridCol = 0
				item.gridRow = 0
				item.inHoldingTray = true
				item.storageX = 8
				item.storageY = nextY
				nextY = (nextY + 26) % 120
			end
		end
	end
end

local function markDiscovered(session: RunSession, configId: string)
	session.discoveredIds[configId] = true
end

function RunSessionService.StartNewRun(player: Player, snapshot: ProfileTypes.MatchSnapshot?): RunSession
	local seed = bit32.bxor(math.floor(os.clock() * 100000), player.UserId + math.random(1, 99999))
	local unlockedTier: BackpackTierId = "Base"
	if snapshot ~= nil then
		unlockedTier = BackpackTiers.fromSave(snapshot.backpackTier)
	end
	local defaultGems = if RunService:IsStudio() then 500 else 0
	local hero = Meta.HeroById[if snapshot
		then (if snapshot.loadout then snapshot.loadout.heroId else snapshot.heroId)
		else "fighter"]
	local session: RunSession = {
		heroClass = if hero then hero.heroClass else "Warrior",
		userId = player.UserId,
		loadout = if snapshot then snapshot.loadout else nil,
		phoenixArmed = false,
		matchToken = if snapshot ~= nil then snapshot.token else ("solo_" .. tostring(player.UserId)),
		chapterId = if snapshot ~= nil then snapshot.chapterId else Chapter1Config.ChapterId,
		round = 1,
		hearts = 3,
		gold = 8,
		rerollCount = 0,
		petEnergy = 5,
		petEnergyMax = 5,
		phase = "Prep",
		reviveUsed = false,
		reviveGemsSpent = 0,
		gemsAvailable = if snapshot ~= nil and typeof(snapshot.gemsBalance) == "number"
			then math.max(0, math.floor(snapshot.gemsBalance))
			else defaultGems,
		isPractice = snapshot ~= nil and snapshot.isPractice == true,
		speed3xUnlocked = snapshot ~= nil and snapshot.speed3xUnlocked == true,
		baseMaxHp = if snapshot ~= nil and typeof(snapshot.baseMaxHp) == "number"
			then math.max(100, math.round(snapshot.baseMaxHp))
			else 1800,
		baseTotalAtk = if snapshot ~= nil and typeof(snapshot.baseTotalAtk) == "number"
			then math.max(10, math.round(snapshot.baseTotalAtk))
			else 120,
		baseInitialBlock = if snapshot ~= nil and typeof(snapshot.baseInitialBlock) == "number"
			then math.max(0, math.round(snapshot.baseInitialBlock))
			else 150,
		bonusCritChance = if snapshot ~= nil and typeof(snapshot.bonusCritChance) == "number"
			then snapshot.bonusCritChance
			else 0.08,
		firstMergeLogged = false,
		tierId = unlockedTier,
		unlockedTierId = if snapshot
				and snapshot.loadout
				and snapshot.loadout.unlockedTier
			then BackpackTiers.fromSave(snapshot.loadout.unlockedTier)
			else unlockedTier,
		items = {},
		shopSlots = {},
		discoveredIds = {},
		lastPlacedUid = nil,
		lastMergeNotice = nil,
		lastMergedNames = {},
		nextUidCounter = 0,
		rng = DeterministicRng.new(seed),
	}

	-- Restore full ActiveRunState checkpoint on disconnect-resume (0 Energy re-charge)
	if snapshot ~= nil and snapshot.isResume and snapshot.resumeState ~= nil then
		local rs = snapshot.resumeState
		session.matchToken = rs.matchId
		session.phoenixArmed = rs.phoenixArmed == true
		session.isPractice = rs.isPractice ~= false
		session.round = math.clamp(math.floor(rs.round or 1), 1, Chapter1Config.TotalRounds)
		session.hearts = math.clamp(math.floor(rs.hearts or 3), 1, 3)
		session.gold = math.max(0, math.floor(rs.gold or 8))
		session.rerollCount = math.max(0, math.floor(rs.rerollCount or 0))
		session.petEnergy = math.clamp(math.floor(rs.petEnergy or 5), 0, session.petEnergyMax)
		session.reviveUsed = rs.reviveUsed == true
		session.reviveGemsSpent = math.max(0, math.floor(rs.reviveGemsSpent or 0))
		if rs.tierId ~= nil then
			local restored = BackpackTiers.fromSave(rs.tierId)
			if HandoffSecurity.isTierAllowed(restored, session.unlockedTierId, RunService:IsStudio()) then
				session.tierId = restored
			end
		end
		if typeof(rs.rngState) == "number" then
			session.rng = DeterministicRng.new(rs.rngState)
		end
		if typeof(rs.items) == "table" and #rs.items > 0 then
			session.items = rs.items :: { ItemInstance }
			Deck.restore(session.items, session.tierId)
		end
		session.nextUidCounter = HandoffSecurity.restoreUidCounter(rs)
		if typeof(rs.discoveredIds) == "table" then
			for i = 1, #rs.discoveredIds do
				session.discoveredIds[Deck.id(rs.discoveredIds[i])] = true
			end
		end
		if typeof(rs.shopSlots) == "table" and #rs.shopSlots == 4 then
			session.shopSlots = rs.shopSlots :: { ShopSlot }
			for i, slot in session.shopSlots do
				local id = slot.configId
				if
					not id
					or not ItemCatalog.allowed(session.heroClass, id)
					or ItemCatalog.get(id).basePrice ~= slot.basePrice
				then
					local replacement = pickItemFromRarity(session, rollRarity(session))
					local price = ItemCatalog.get(replacement).basePrice
					slot.index = i
					slot.configId = replacement
					slot.basePrice = price
					slot.price = if slot.isSale then math.max(1, math.floor(price * 0.5)) else price
					slot.locked = false
				end
			end
		else
			rollShop(session, true)
		end
		session.lastMergeNotice = string.format("Resumed Round %d", session.round)
		sessions[player.UserId] = session
		return session
	end

	session.items = StagePrep.pack(session.loadout, session.tierId)
	session.nextUidCounter = #session.items
	for _, it in session.items do
		markDiscovered(session, it.configId)
	end
	rollShop(session, true)
	sessions[player.UserId] = session
	AnalyticsHelper.LogRunStart(player, session.chapterId)
	return session
end

function RunSessionService.GetSession(player: Player): RunSession?
	return sessions[player.UserId]
end

function RunSessionService.RemoveSession(player: Player)
	sessions[player.UserId] = nil
end

function RunSessionService.GetClientState(player: Player): any
	local session = sessions[player.UserId]
	if session == nil then
		return nil
	end
	local lockedPairs = MergeEngine.findLockedPairs(session.items, ItemCatalog.ById, session.lastPlacedUid)
	local roundCfg = Chapter1Config.getRound(session.round)
	local discoveredList: { string } = {}
	for i = 1, #ItemCatalog.Order do
		local id = ItemCatalog.Order[i]
		if session.discoveredIds[id] then
			table.insert(discoveredList, id)
		end
	end

	return {
		chapterId = session.chapterId,
		chapterName = Chapter1Config.ChapterName,
		pets = if session.loadout then session.loadout.pets else { "mimic" },
		phoenixArmed = session.phoenixArmed,
		round = session.round,
		totalRounds = Chapter1Config.TotalRounds,
		enemyName = roundCfg.enemyName,
		isMiniBoss = roundCfg.isMiniBoss,
		isBoss = roundCfg.isBoss,
		hearts = session.hearts,
		gold = session.gold,
		rerollCount = session.rerollCount,
		rerollCost = computeRerollCost(session.rerollCount),
		petEnergy = session.petEnergy,
		petEnergyMax = session.petEnergyMax,
		phase = session.phase,
		reviveUsed = session.reviveUsed,
		reviveGemsSpent = session.reviveGemsSpent,
		gemsAvailable = session.gemsAvailable,
		isPractice = session.isPractice,
		speed3xUnlocked = session.speed3xUnlocked,
		tierId = session.tierId,
		unlockedTierId = if RunService:IsStudio() then "Legendary" else session.unlockedTierId,
		items = session.items,
		shopSlots = session.shopSlots,
		shopWeights = Chapter1Config.getShopWeights(session.round),
		lockedPairs = lockedPairs,
		discoveredIds = discoveredList,
		lastMergeNotice = session.lastMergeNotice,
		lastMergedNames = session.lastMergedNames,
	}
end

function RunSessionService.SyncBoard(player: Player, rawItems: any): (boolean, string?)
	local session = sessions[player.UserId]
	if session == nil or session.phase ~= "Prep" then
		return false, "Not in Prep phase"
	end
	if typeof(rawItems) ~= "table" or #rawItems ~= #session.items then
		return false, "Board item count mismatch"
	end

	-- Strict ownership lookup: never let client invent items or alter actualPaidPrice.
	local ownedByUid: { [string]: ItemInstance } = {}
	for i = 1, #session.items do
		ownedByUid[session.items[i].uid] = session.items[i]
	end

	local occ: { [number]: string } = {}
	local seen: { [string]: boolean } = {}
	local updated: { ItemInstance } = {}

	for i = 1, #rawItems do
		local raw = rawItems[i]
		if typeof(raw) ~= "table" then
			return false, "Malformed item"
		end
		local uid = raw.uid
		if typeof(uid) ~= "string" or ownedByUid[uid] == nil or seen[uid] then
			return false, "Invalid or duplicate uid"
		end
		seen[uid] = true

		local owned = ownedByUid[uid]
		local col = raw.gridCol
		local row = raw.gridRow
		local rot = raw.rotation
		local inTray = raw.inHoldingTray

		if not isFiniteInt(col) or not isFiniteInt(row) or not isFiniteInt(rot) or typeof(inTray) ~= "boolean" then
			return false, "Invalid coordinate"
		end

		local normRot = GridMath.normalizeRotation(rot)
		local cfg = ItemCatalog.get(owned.configId)
		local sx: number? = nil
		local sy: number? = nil

		if inTray then
			local rawSx = raw.storageX
			local rawSy = raw.storageY
			sx = if typeof(rawSx) == "number" and rawSx == rawSx then math.clamp(math.round(rawSx), 0, 60) else 8
			sy = if typeof(rawSy) == "number" and rawSy == rawSy then math.clamp(math.round(rawSy), 0, 160) else 12
		else
			if not GridMath.canPlaceItem(occ, session.tierId, cfg.footprint, normRot, col, row, uid) then
				return false, "Illegal grid placement"
			end
			local cells = GridMath.getOccupiedCells(cfg.footprint, normRot, col, row)
			for c = 1, #cells do
				occ[GridMath.toRowMajorIndex(cells[c].col, cells[c].row)] = uid
			end
		end

		table.insert(updated, {
			uid = uid,
			configId = owned.configId,
			gridCol = if inTray then 0 else col,
			gridRow = if inTray then 0 else row,
			rotation = normRot,
			actualPaidPrice = owned.actualPaidPrice,
			isPermanentGear = owned.isPermanentGear,
			activeSkillTier = owned.activeSkillTier,
			inHoldingTray = inTray,
			storageX = sx,
			storageY = sy,
		})
	end

	session.items = updated
	session.lastMergeNotice = nil
	session.lastMergedNames = {}
	return true, nil
end

function RunSessionService.BuyShopSlot(player: Player, arg: any): (boolean, string?)
	local session = sessions[player.UserId]
	if session == nil or session.phase ~= "Prep" then
		return false, "Not in Prep phase"
	end

	local slotIndex: any = arg
	local targetCol: number? = nil
	local targetRow: number? = nil
	local targetRot: number = 0
	local targetInStorage = false
	local targetSx: number? = nil
	local targetSy: number? = nil

	if typeof(arg) == "table" then
		slotIndex = arg.slotIndex
		if arg.inHoldingTray == true then
			targetInStorage = true
			if typeof(arg.storageX) == "number" and arg.storageX == arg.storageX then
				targetSx = math.clamp(math.round(arg.storageX), 0, 60)
			end
			if typeof(arg.storageY) == "number" and arg.storageY == arg.storageY then
				targetSy = math.clamp(math.round(arg.storageY), 0, 160)
			end
		elseif isFiniteInt(arg.gridCol) and isFiniteInt(arg.gridRow) then
			targetCol = arg.gridCol
			targetRow = arg.gridRow
		end
		if isFiniteInt(arg.rotation) then
			targetRot = GridMath.normalizeRotation(arg.rotation)
		end
	end

	if not isFiniteInt(slotIndex) or slotIndex < 1 or slotIndex > 4 then
		return false, "Invalid slot index"
	end

	local slot = session.shopSlots[slotIndex]
	if slot == nil or slot.sold or slot.configId == nil then
		return false, "Slot unavailable"
	end
	if session.gold < slot.price then
		return false, "Not enough gold"
	end

	session.gold -= slot.price
	slot.sold = true
	slot.locked = false

	local cfg = ItemCatalog.get(slot.configId)
	local placedOk = false
	local col = 0
	local row = 0
	local rot = targetRot
	local inTray = false
	local sx: number? = nil
	local sy: number? = nil

	if targetInStorage then
		inTray = true
		sx = targetSx or 8
		sy = targetSy or (16 + ((#session.items * 20) % 100))
	elseif targetCol ~= nil and targetRow ~= nil then
		local occ = buildGridOccupancy(session)
		if GridMath.canPlaceItem(occ, session.tierId, cfg.footprint, targetRot, targetCol, targetRow, nil) then
			placedOk = true
			col = targetCol
			row = targetRow
			rot = targetRot
		end
	end

	if not inTray and not placedOk then
		placedOk, col, row, rot = findFirstFreePlacement(session, slot.configId)
		if not placedOk then
			inTray = true
			sx = 8
			sy = 16 + ((#session.items * 20) % 100)
		end
	end

	local newUid = allocUid(session)

	table.insert(session.items, {
		uid = newUid,
		configId = slot.configId,
		gridCol = if inTray then 0 else col,
		gridRow = if inTray then 0 else row,
		rotation = rot,
		actualPaidPrice = slot.price, -- Anti-arbitrage!
		isPermanentGear = false,
		inHoldingTray = inTray,
		storageX = sx,
		storageY = sy,
	})
	markDiscovered(session, slot.configId)
	session.lastPlacedUid = newUid
	session.lastMergeNotice = nil
	session.lastMergedNames = {}
	return true, nil
end

function RunSessionService.ToggleShopLock(player: Player, slotIndex: any): (boolean, string?)
	local session = sessions[player.UserId]
	if session == nil or session.phase ~= "Prep" then
		return false, "Not in Prep phase"
	end
	if not isFiniteInt(slotIndex) or slotIndex < 1 or slotIndex > 4 then
		return false, "Invalid slot index"
	end
	local slot = session.shopSlots[slotIndex]
	if slot == nil or slot.sold then
		return false, "Slot empty"
	end
	slot.locked = not slot.locked
	return true, nil
end

function RunSessionService.RerollShop(player: Player): (boolean, string?)
	local session = sessions[player.UserId]
	if session == nil or session.phase ~= "Prep" then
		return false, "Not in Prep phase"
	end
	local cost = computeRerollCost(session.rerollCount)
	if session.gold < cost then
		return false, "Not enough gold"
	end
	session.gold -= cost
	session.rerollCount += 1
	rollShop(session, false)
	session.lastMergeNotice = nil
	session.lastMergedNames = {}
	return true, nil
end

function RunSessionService.SellItem(player: Player, uid: any): (boolean, string?)
	local session = sessions[player.UserId]
	if session == nil or session.phase ~= "Prep" then
		return false, "Not in Prep phase"
	end
	if typeof(uid) ~= "string" then
		return false, "Invalid uid"
	end

	for i = 1, #session.items do
		local item = session.items[i]
		if item.uid == uid then
			local sellValue = if item.isPermanentGear then 1 else math.max(1, math.floor(item.actualPaidPrice * 0.5))
			table.remove(session.items, i)
			session.gold += sellValue
			session.lastMergeNotice = string.format("Sold +%dG", sellValue)
			session.lastMergedNames = {}
			return true, nil
		end
	end
	return false, "Item not found"
end

function RunSessionService.ArmPhoenix(player: Player): boolean
	local s = sessions[player.UserId]
	if
		not s
		or s.phase ~= "Prep"
		or not s.loadout
		or not s.loadout.powers.phoenix
		or s.phoenixArmed
		or s.petEnergy < 3
	then
		return false
	end
	s.petEnergy -= 3
	s.phoenixArmed = true
	return true
end

function RunSessionService.UsePetMimic(player: Player): (boolean, string?)
	local session = sessions[player.UserId]
	if session == nil or session.phase ~= "Prep" then
		return false, "Not in Prep phase"
	end
	if session.loadout and not session.loadout.powers.mimic then
		return false, "Mimic not equipped"
	end
	if session.petEnergy < 1 then
		return false, "Not enough Pet Energy"
	end

	local lockedPairs = MergeEngine.findLockedPairs(session.items, ItemCatalog.ById, session.lastPlacedUid)
	if #lockedPairs == 0 then
		session.lastMergeNotice = "No gold merge link"
		return false, "No merge pairs available"
	end

	session.petEnergy -= 1
	local mergeRes = MergeEngine.executeMerges(session.items, lockedPairs, ItemCatalog.ById, session.tierId, function()
		return allocUid(session)
	end)
	session.items = mergeRes.items
	for i = 1, #session.items do
		markDiscovered(session, session.items[i].configId)
	end
	session.lastMergeNotice = string.format("Mimic! Instant Merge x%d", mergeRes.mergedCount)
	if not session.firstMergeLogged and mergeRes.mergedCount > 0 then
		session.firstMergeLogged = true
		AnalyticsHelper.LogFirstMerge(player, session.round, mergeRes.mergedCount)
	end
	return true, nil
end

function RunSessionService.ReviveRun(player: Player): (boolean, string?)
	local session = sessions[player.UserId]
	if session == nil then
		return false, "No session"
	end
	if session.phase ~= "Defeat" then
		return false, "Revive unavailable"
	end
	local canAfford, err = HandoffSecurity.canAffordRevive(session.gemsAvailable, session.reviveUsed)
	if not canAfford then
		session.lastMergeNotice = err or "Revive unavailable"
		return false, err
	end
	session.gemsAvailable -= HandoffSecurity.REVIVE_GEM_COST
	session.reviveGemsSpent += HandoffSecurity.REVIVE_GEM_COST
	session.reviveUsed = true
	session.hearts = 1
	session.phase = "Prep"
	session.lastMergeNotice = string.format("Revived (-%d Gems, +1 Heart)!", HandoffSecurity.REVIVE_GEM_COST)
	return true, nil
end

function RunSessionService.AdminGiveItem(player: Player, configId: string): (boolean, string?)
	local session = sessions[player.UserId]
	if session == nil then
		return false, "No session"
	end
	local cfg = ItemCatalog.ById[configId]
	if cfg == nil then
		return false, "Unknown item id"
	end
	local ok, col, row, rot = findFirstFreePlacement(session, configId)
	table.insert(session.items, {
		uid = allocUid(session),
		configId = configId,
		gridCol = if ok then col else 0,
		gridRow = if ok then row else 0,
		rotation = if ok then rot else 0,
		actualPaidPrice = cfg.basePrice,
		isPermanentGear = false,
		inHoldingTray = not ok,
		storageX = if not ok then 8 else nil,
		storageY = if not ok then 16 else nil,
	})
	markDiscovered(session, configId)
	session.lastMergeNotice = "[QA] Gave " .. cfg.name
	return true, nil
end

function RunSessionService.AdminSetGold(player: Player, amount: number): (boolean, string?)
	local session = sessions[player.UserId]
	if session == nil then
		return false, "No session"
	end
	if not isFiniteInt(amount) or amount < 0 then
		return false, "Invalid amount"
	end
	session.gold = amount
	session.lastMergeNotice = "[QA] Gold = " .. tostring(amount)
	return true, nil
end

function RunSessionService.AdminSkipRound(player: Player, targetRound: number): (boolean, string?)
	local session = sessions[player.UserId]
	if session == nil then
		return false, "No session"
	end
	if not isFiniteInt(targetRound) or targetRound < 1 or targetRound > Chapter1Config.TotalRounds then
		return false, "Round must be 1..12"
	end
	session.round = targetRound
	session.rerollCount = 0
	session.phase = "Prep"
	rollShop(session, true)
	session.lastMergeNotice = "[QA] Skipped to Round " .. tostring(targetRound)
	session.lastMergedNames = {}
	return true, nil
end

function RunSessionService.AdminSetPetEnergy(player: Player, amount: number): (boolean, string?)
	local session = sessions[player.UserId]
	if session == nil then
		return false, "No session"
	end
	if not isFiniteInt(amount) then
		return false, "Invalid amount"
	end
	session.petEnergy = math.clamp(amount, 0, session.petEnergyMax)
	session.lastMergeNotice = string.format("[QA] Pet Energy = %d/%d", session.petEnergy, session.petEnergyMax)
	return true, nil
end

function RunSessionService.AdminSetHearts(player: Player, amount: number): (boolean, string?)
	local session = sessions[player.UserId]
	if session == nil then
		return false, "No session"
	end
	if not isFiniteInt(amount) then
		return false, "Invalid amount"
	end
	session.hearts = math.clamp(amount, 1, 3)
	session.lastMergeNotice = string.format("[QA] Hearts = %d", session.hearts)
	return true, nil
end

function RunSessionService.SetTier(player: Player, tierId: any): (boolean, string?)
	local session = sessions[player.UserId]
	if session == nil or session.phase ~= "Prep" then
		return false, "Not in Prep phase"
	end
	if not isValidTierId(tierId) then
		return false, "Invalid tierId"
	end
	if not HandoffSecurity.isTierAllowed(tierId, session.unlockedTierId, RunService:IsStudio()) then
		session.lastMergeNotice = "Backpack tier locked"
		return false, "Backpack tier not unlocked"
	end
	BackpackTiers.getTier(tierId)
	session.tierId = tierId :: BackpackTierId
	relocateLockedItems(session)
	return true, nil
end

function RunSessionService.ExportCheckpoint(player: Player): ProfileTypes.ActiveRunState?
	local session = sessions[player.UserId]
	if session == nil then
		return nil
	end
	local discList: { string } = {}
	for i = 1, #ItemCatalog.Order do
		local id = ItemCatalog.Order[i]
		if session.discoveredIds[id] then
			table.insert(discList, id)
		end
	end
	return {
		matchId = session.matchToken,
		loadout = session.loadout,
		phoenixArmed = session.phoenixArmed,
		userId = session.userId,
		chapterId = session.chapterId,
		round = session.round,
		hearts = session.hearts,
		gold = session.gold,
		rerollCount = session.rerollCount,
		tierId = session.tierId,
		petEnergy = session.petEnergy,
		reviveUsed = session.reviveUsed,
		reviveGemsSpent = session.reviveGemsSpent,
		isPractice = session.isPractice,
		nextUidCounter = session.nextUidCounter,
		rngState = session.rng:getState(),
		items = session.items,
		shopSlots = session.shopSlots,
		discoveredIds = discList,
		updatedAt = os.time(),
	}
end

function RunSessionService.RequestBattle(
	player: Player,
	onComplete: (replayPayload: any, nextState: any) -> ()
): (boolean, string?)
	local session = sessions[player.UserId]
	if session == nil or session.phase ~= "Prep" then
		return false, "Not in Prep phase"
	end

	session.phase = "Battle"
	local roundSnapshot = session.round
	local roundCfg = Chapter1Config.getRound(roundSnapshot)
	local serverSeed = session.rng:nextInt()

	-- Copy player items for replay display (pre-merge state!).
	local preMergeItems: { ItemInstance } = table.create(#session.items)
	for i = 1, #session.items do
		local src = session.items[i]
		preMergeItems[i] = {
			uid = src.uid,
			configId = src.configId,
			gridCol = src.gridCol,
			gridRow = src.gridRow,
			rotation = src.rotation,
			actualPaidPrice = src.actualPaidPrice,
			isPermanentGear = src.isPermanentGear,
			activeSkillTier = src.activeSkillTier,
			inHoldingTray = src.inHoldingTray,
			storageX = src.storageX,
			storageY = src.storageY,
		}
	end

	SimulationQueue.Enqueue(function()
		local playerStats: CombatantStats = {
			maxHp = session.baseMaxHp,
			totalAtk = session.baseTotalAtk,
			initialBlock = session.baseInitialBlock,
			bonusCritChance = session.bonusCritChance,
			bonusCritDmg = 0,
			dmgReduction = 0,
			additionalDmg = 0,
			finalDmgMult = 1,
		}

		local playerState = BoardCompiler.compile({
			id = player.Name,
			isPlayer = true,
			stats = playerStats,
			items = preMergeItems,
			configs = ItemCatalog.ById,
			tierId = session.tierId,
			isEnemyGrid = false,
			skillTierBonus = if session.loadout then session.loadout.skillTierBonus else nil,
			lethalEffects = if session.phoenixArmed
				then {
					{ source = "Pet", rowMajorIndex = 0, restoreHpPct = 0.18, grantInvincibleTicks = 0, used = false },
				}
				else nil,
		})
		if session.loadout then
			CombatLoadout.apply(playerState, session.loadout)
		end
		session.phoenixArmed = false

		local enemyStats = Chapter1Config.enemyStats(roundSnapshot, playerStats.totalAtk)
		local enemyState = BoardCompiler.compile({
			id = roundCfg.enemyName,
			isPlayer = false,
			stats = enemyStats,
			items = roundCfg.enemyItems,
			configs = ItemCatalog.ById,
			tierId = "Legendary",
			isEnemyGrid = true,
		})

		local simOut = CombatSimulator.simulate(playerState, enemyState, {
			seed = serverSeed,
			timeoutPolicy = roundCfg.timeoutPolicy,
			recordLog = true,
		})

		-- Post-battle Deferred Orthogonal Merge
		local lockedPairs = MergeEngine.findLockedPairs(session.items, ItemCatalog.ById, session.lastPlacedUid)
		local mergeRes = MergeEngine.executeMerges(
			session.items,
			lockedPairs,
			ItemCatalog.ById,
			session.tierId,
			function()
				return allocUid(session)
			end
		)
		session.items = mergeRes.items
		local createdLookup: { [string]: boolean } = {}
		for i = 1, #mergeRes.createdUids do
			createdLookup[mergeRes.createdUids[i]] = true
		end
		local mergedNames: { string } = {}
		for i = 1, #session.items do
			local it = session.items[i]
			markDiscovered(session, it.configId)
			if createdLookup[it.uid] then
				table.insert(mergedNames, ItemCatalog.get(it.configId).name)
			end
		end
		session.lastMergedNames = mergedNames

		local mergeNotice = if mergeRes.mergedCount > 0
			then string.format("Merged x%d after battle!", mergeRes.mergedCount)
			else nil

		if mergeRes.mergedCount > 0 and not session.firstMergeLogged then
			session.firstMergeLogged = true
			AnalyticsHelper.LogFirstMerge(player, roundSnapshot, mergeRes.mergedCount)
		end
		AnalyticsHelper.LogBattleComplete(player, roundSnapshot, simOut.result.winner == "Player")

		if simOut.result.winner == "Player" then
			if session.round >= Chapter1Config.TotalRounds then
				session.phase = "Victory"
				session.lastMergeNotice = "CHAPTER 1 CLEARED!"
				AnalyticsHelper.LogRunEnded(player, roundSnapshot, "Victory")
			else
				session.gold += Chapter1Config.getRoundGold(session.round) + (if session.loadout
						and session.loadout.powers.mini_mimic
					then 2
					else 0)
				if roundCfg.isMiniBoss then
					session.petEnergy = math.min(session.petEnergyMax, session.petEnergy + 2)
				end
				session.round += 1
				session.rerollCount = 0
				rollShop(session, false)
				session.phase = "Prep"
				session.lastMergeNotice = mergeNotice
			end
		else
			session.hearts = math.max(0, session.hearts - 1)
			if session.hearts <= 0 then
				session.phase = "Defeat"
				session.lastMergeNotice = "OUT OF HEARTS"
				AnalyticsHelper.LogRunEnded(player, roundSnapshot, "Defeat")
			else
				session.gold += Chapter1Config.getRoundGold(session.round) + (if session.loadout
						and session.loadout.powers.mini_mimic
					then 2
					else 0)
				session.rerollCount = 0
				rollShop(session, false)
				session.phase = "Prep"
				session.lastMergeNotice = mergeNotice or "Lost 1 Heart - Adjust build!"
			end
		end

		local replayPayload = {
			replayBuffer = simOut.replayBuffer,
			playerName = player.Name,
			enemyName = roundCfg.enemyName,
			playerStats = playerStats,
			enemyStats = enemyStats,
			playerCP = playerState.cp,
			enemyCP = enemyState.cp,
			enemyItems = roundCfg.enemyItems,
			playerItems = preMergeItems,
			maxTicks = Constants.ADVENTURE_TIMER_TICKS,
			round = roundSnapshot,
		}

		onComplete(replayPayload, RunSessionService.GetClientState(player))
	end)

	return true, nil
end

return RunSessionService
