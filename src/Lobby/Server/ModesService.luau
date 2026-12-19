--!strict
-- Phase 5 Modes Service:
--   - Tower of Trials (120 floors, cycle 12, NO shop/Pet Active, Boss x-10 -> +10 overflow tickets)
--   - Daily Dungeons (3 dungeons, 2 attempts/day)
--   - Limited Rush Events & Milestones
--   - Dragon's Blessing (Lv.1-9, 5 slots, 3 presets/hero)
--   - Codex Set Rewards

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ItemCatalog = require(Shared.Configs.ItemCatalog)
local Phase5Catalog = require(Shared.Configs.Phase5Catalog)
local Phase6Catalog = require(Shared.Configs.Phase6Catalog)
local BoardCompiler = require(Shared.Engine.BoardCompiler)
local CombatSimulator = require(Shared.Engine.CombatSimulator)
local Phase5Engine = require(Shared.Engine.Phase5Engine)
local Phase6Engine = require(Shared.Engine.Phase6Engine)
local StaminaMath = require(Shared.Engine.StaminaMath)
local ProfileTypes = require(Shared.Types.ProfileTypes)
local ItemSchema = require(Shared.Types.ItemSchema)
local CombatTypes = require(Shared.Types.CombatTypes)

local ProfileManager = require(script.Parent.ProfileManager)

type PlayerProfile = ProfileTypes.PlayerProfile
type ItemInstance = ItemSchema.ItemInstance
type CombatantStats = CombatTypes.CombatantStats

export type ActionResult = {
	ok: boolean,
	message: string,
}

local ModesService = {}

local function isFiniteInt(n: any): boolean
	return typeof(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge and math.floor(n) == n
end

local function ensureDailyResets(profile: PlayerProfile, nowSec: number)
	local today = math.floor(nowSec / 86400)
	if profile.towerDayKey ~= today then
		profile.towerDayKey = today
		-- Preserve overflow tickets > 10 granted by Boss x-10 milestones
		profile.towerTickets = math.max(profile.towerTickets, Phase5Catalog.TOWER_DAILY_TICKET_CAP)
	end
	if profile.dungeonDayKey ~= today then
		profile.dungeonDayKey = today
		for i = 1, #Phase5Catalog.DailyDungeons do
			local d = Phase5Catalog.DailyDungeons[i]
			profile.dungeonEntries[d.id] = d.dailyAttempts
		end
	end
end

local function makeFixedTowerLoadout(prefix: string): { ItemInstance }
	-- Strictly fixed non-shop loadout (Tower disables Shop & Pet Active).
	return {
		{
			uid = prefix .. "_sw",
			configId = "wooden_sword",
			gridCol = 2,
			gridRow = 2,
			rotation = 0,
			actualPaidPrice = 0,
			isPermanentGear = false,
			inHoldingTray = false,
		},
		{
			uid = prefix .. "_bk",
			configId = "buckler",
			gridCol = 3,
			gridRow = 2,
			rotation = 0,
			actualPaidPrice = 0,
			isPermanentGear = false,
			inHoldingTray = false,
		},
		{
			uid = prefix .. "_wh",
			configId = "whetstone",
			gridCol = 2,
			gridRow = 4,
			rotation = 0,
			actualPaidPrice = 0,
			isPermanentGear = false,
			inHoldingTray = false,
		},
	}
end

local function getActiveHeroId(profile: PlayerProfile): string
	local preset = profile.presets[profile.activePresetIndex] or profile.presets[1]
	return if preset ~= nil then preset.heroId else "fighter"
end

function ModesService.ChallengeTowerFloor(player: Player): ActionResult
	local profile = ProfileManager.GetProfile(player)
	if profile == nil or ProfileManager.IsReadOnly(player) then
		return { ok = false, message = "Profile unavailable" }
	end

	ensureDailyResets(profile, os.time())
	if profile.towerFloor > Phase5Catalog.TOWER_TOTAL_FLOORS then
		return { ok = false, message = "Tower 120/120 cleared!" }
	end
	if profile.towerTickets <= 0 then
		return { ok = false, message = "No Tower tickets left" }
	end

	local floor = profile.towerFloor
	local floorCfg = Phase5Catalog.getFloorConfig(floor)
	profile.towerTickets -= 1

	-- Strictly enforce Tower rules: disableShop = true, disablePetActive = true
	local _rules = Phase5Catalog.TowerRules
	local pMeta = StaminaMath.computeMetaStats(profile)
	local bBonus = Phase5Engine.computeBlessingBonuses(profile)
	local pStats: CombatantStats = {
		maxHp = pMeta.maxHp,
		totalAtk = pMeta.totalAtk,
		initialBlock = pMeta.initialBlock,
		bonusCritChance = 0.05 + bBonus.critChance,
		bonusCritDmg = 0,
		dmgReduction = 0,
		additionalDmg = 0,
		finalDmgMult = 1,
	}
	local eStats: CombatantStats = {
		maxHp = floorCfg.maxHp,
		totalAtk = floorCfg.totalAtk,
		initialBlock = floorCfg.initialBlock,
		bonusCritChance = 0.05,
		bonusCritDmg = 0,
		dmgReduction = 0,
		additionalDmg = 0,
		finalDmgMult = 1,
	}

	local pState = BoardCompiler.compile({
		id = player.Name,
		isPlayer = true,
		stats = pStats,
		items = makeFixedTowerLoadout("tp"),
		configs = ItemCatalog.ById,
		tierId = "Base",
		isEnemyGrid = false,
	})
	local eState = BoardCompiler.compile({
		id = floorCfg.enemyName,
		isPlayer = false,
		stats = eStats,
		items = makeFixedTowerLoadout("te"),
		configs = ItemCatalog.ById,
		tierId = "Base",
		isEnemyGrid = true,
	})

	local out = CombatSimulator.simulate(pState, eState, {
		seed = bit32.bxor(player.UserId, floor * 7919),
		timeoutPolicy = "CompareHPPercent",
		recordLog = false,
	})

	if out.result.winner ~= "Player" then
		ProfileManager.SaveImmediate(player, false)
		return { ok = true, message = string.format("Defeated at F%d (No Shop/Pet)", floor) }
	end

	local reward = Phase5Engine.computeTowerReward(floor)
	profile.towerFloor = floor + 1
	profile.coins += reward.coins
	profile.gems += reward.gems
	profile.classGems += reward.classGems
	-- Boss x-10 milestone grants +10 Tickets ABOVE the daily 10 cap + 1 Holy Fire
	if reward.bonusTickets > 0 then
		profile.towerTickets += reward.bonusTickets
		profile.holyFire += 1
	end
	profile.rushPoints.tower_rush = (profile.rushPoints.tower_rush or 0) + 1
	Phase6Engine.advanceSkinQuest(profile, "skin_blood_knight", 1)

	ProfileManager.SaveImmediate(player, false)
	if reward.bonusTickets > 0 then
		return {
			ok = true,
			message = string.format(
				"BOSS F%d CLEAR! +%d Gems, +%d Tix, +1 Holy Fire!",
				floor,
				reward.gems,
				reward.bonusTickets
			),
		}
	end
	return {
		ok = true,
		message = string.format(
			"F%d CLEAR! +%d Coins, +%d Gems, +%d Class Gems",
			floor,
			reward.coins,
			reward.gems,
			reward.classGems
		),
	}
end

function ModesService.ChallengeEndlessTower(player: Player): ActionResult
	local profile = ProfileManager.GetProfile(player)
	if profile == nil or ProfileManager.IsReadOnly(player) then
		return { ok = false, message = "Profile unavailable" }
	end

	local floor = math.max(1, profile.endlessFloor or 1)
	local cfg = Phase6Catalog.getEndlessFloorConfig(floor)

	local pMeta = StaminaMath.computeMetaStats(profile)
	local bBonus = Phase5Engine.computeBlessingBonuses(profile)
	local p6Bonus = Phase6Engine.computePhase6Bonuses(profile)
	local pStats: CombatantStats = {
		maxHp = pMeta.maxHp,
		totalAtk = pMeta.totalAtk,
		initialBlock = pMeta.initialBlock,
		bonusCritChance = 0.05 + bBonus.critChance + p6Bonus.critChance,
		bonusCritDmg = 0,
		dmgReduction = 0,
		additionalDmg = 0,
		finalDmgMult = 1,
	}
	local eStats: CombatantStats = {
		maxHp = cfg.maxHp,
		totalAtk = cfg.totalAtk,
		initialBlock = cfg.initialBlock,
		bonusCritChance = 0.05,
		bonusCritDmg = 0,
		dmgReduction = 0,
		additionalDmg = 0,
		finalDmgMult = 1,
	}

	local pState = BoardCompiler.compile({
		id = player.Name,
		isPlayer = true,
		stats = pStats,
		items = makeFixedTowerLoadout("ep"),
		configs = ItemCatalog.ById,
		tierId = "Base",
		isEnemyGrid = false,
	})
	local eState = BoardCompiler.compile({
		id = cfg.enemyName,
		isPlayer = false,
		stats = eStats,
		items = makeFixedTowerLoadout("ee"),
		configs = ItemCatalog.ById,
		tierId = "Base",
		isEnemyGrid = true,
	})

	local out = CombatSimulator.simulate(pState, eState, {
		seed = bit32.bxor(player.UserId, floor * 104729),
		timeoutPolicy = "CompareHPPercent",
		recordLog = false,
	})

	if out.result.winner ~= "Player" then
		return { ok = true, message = string.format("Endless F%d Defeat", floor) }
	end

	profile.endlessFloor = floor + 1
	profile.coins += cfg.rewardCoins
	profile.gems += cfg.rewardGems
	if cfg.rewardHolyFire > 0 then
		profile.holyFire += cfg.rewardHolyFire
	end
	Phase6Engine.advanceSkinQuest(profile, "skin_blood_knight", 1)
	ProfileManager.SaveImmediate(player, false)

	local fireNote = if cfg.rewardHolyFire > 0 then string.format(", +%d Holy Fire!", cfg.rewardHolyFire) else ""
	return { ok = true, message = string.format("Endless F%d CLEAR! +%d Coins%s", floor, cfg.rewardCoins, fireNote) }
end

function ModesService.RunDungeon(player: Player, dungeonId: any): ActionResult
	local profile = ProfileManager.GetProfile(player)
	if profile == nil or ProfileManager.IsReadOnly(player) then
		return { ok = false, message = "Profile unavailable" }
	end
	if typeof(dungeonId) ~= "string" then
		return { ok = false, message = "Invalid dungeon" }
	end
	ensureDailyResets(profile, os.time())
	local def = Phase5Catalog.getDungeon(dungeonId)
	if def == nil then
		return { ok = false, message = "Unknown dungeon" }
	end
	local left = profile.dungeonEntries[dungeonId] or 0
	if left <= 0 then
		return { ok = false, message = "No attempts left today" }
	end

	profile.dungeonEntries[dungeonId] = left - 1
	local stage = (profile.dungeonCleared[dungeonId] or 0) + 1
	profile.dungeonCleared[dungeonId] = stage
	local amount = math.round(def.baseAmount * (1 + (stage - 1) * 0.12))

	if def.rewardKind == "enhanceStones" then
		profile.enhanceStones += amount
	elseif def.rewardKind == "blueprints" then
		profile.blueprints += amount
	elseif def.rewardKind == "petTreats" then
		profile.petTreats += amount
	end

	ProfileManager.SaveImmediate(player, false)
	return { ok = true, message = string.format("%s S%d: +%d %s", def.name, stage, amount, def.rewardKind) }
end

function ModesService.ClaimRushMilestone(player: Player, milestoneId: any): ActionResult
	local profile = ProfileManager.GetProfile(player)
	if profile == nil or ProfileManager.IsReadOnly(player) then
		return { ok = false, message = "Profile unavailable" }
	end
	if typeof(milestoneId) ~= "string" then
		return { ok = false, message = "Invalid milestone" }
	end
	if profile.claimedRushMilestones[milestoneId] then
		return { ok = false, message = "Already claimed" }
	end
	local ms = Phase5Catalog.getRushMilestone(milestoneId)
	if ms == nil then
		return { ok = false, message = "Unknown milestone" }
	end
	local pts = profile.rushPoints[ms.rushId] or 0
	if pts < ms.pointsRequired then
		return { ok = false, message = string.format("Need %d pts (%d/%d)", ms.pointsRequired, pts, ms.pointsRequired) }
	end
	profile.claimedRushMilestones[milestoneId] = true
	profile.gems += ms.gems
	profile.classGems += ms.classGems
	profile.sealStones += ms.sealStones
	ProfileManager.SaveImmediate(player, false)
	return { ok = true, message = string.format("Rush Claimed: +%d Gems, +%d Seal", ms.gems, ms.sealStones) }
end

function ModesService.AddRushPoints(player: Player, rushId: string, delta: number)
	local profile = ProfileManager.GetProfile(player)
	if profile == nil or delta <= 0 then
		return
	end
	profile.rushPoints[rushId] = (profile.rushPoints[rushId] or 0) + math.floor(delta)
end

function ModesService.SelectBlessingPreset(player: Player, presetIdx: any): ActionResult
	local profile = ProfileManager.GetProfile(player)
	if profile == nil or ProfileManager.IsReadOnly(player) then
		return { ok = false, message = "Profile unavailable" }
	end
	if not isFiniteInt(presetIdx) or presetIdx < 1 or presetIdx > Phase5Catalog.BLESSING_PRESETS_PER_HERO then
		return { ok = false, message = "Invalid preset (1..3)" }
	end
	local heroId = getActiveHeroId(profile)
	local state = Phase5Engine.getOrCreateHeroBlessing(profile, heroId)
	state.activePreset = presetIdx
	ProfileManager.MarkDirty(player)
	return { ok = true, message = string.format("%s Blessing P%d", heroId, presetIdx) }
end

function ModesService.ToggleBlessingLock(player: Player, slotIdx: any): ActionResult
	local profile = ProfileManager.GetProfile(player)
	if profile == nil or ProfileManager.IsReadOnly(player) then
		return { ok = false, message = "Profile unavailable" }
	end
	if not isFiniteInt(slotIdx) or slotIdx < 1 or slotIdx > Phase5Catalog.BLESSING_SLOT_COUNT then
		return { ok = false, message = "Invalid slot (1..5)" }
	end
	local heroId = getActiveHeroId(profile)
	local state = Phase5Engine.getOrCreateHeroBlessing(profile, heroId)
	local slot = state.presets[state.activePreset].slots[slotIdx]
	slot.locked = not slot.locked
	ProfileManager.MarkDirty(player)
	return { ok = true, message = string.format("Slot %d %s", slotIdx, if slot.locked then "LOCKED" else "OPEN") }
end

function ModesService.RollBlessing(player: Player): ActionResult
	local profile = ProfileManager.GetProfile(player)
	if profile == nil or ProfileManager.IsReadOnly(player) then
		return { ok = false, message = "Profile unavailable" }
	end
	local heroId = getActiveHeroId(profile)
	local ok, msg = Phase5Engine.rollBlessingPreset(profile, heroId, function()
		return math.random()
	end)
	if ok then
		profile.rushPoints.blessing_rush = (profile.rushPoints.blessing_rush or 0) + 1
		ProfileManager.SaveImmediate(player, false)
	end
	return { ok = ok, message = msg }
end

function ModesService.ClaimCodexSet(player: Player, setId: any): ActionResult
	local profile = ProfileManager.GetProfile(player)
	if profile == nil or ProfileManager.IsReadOnly(player) then
		return { ok = false, message = "Profile unavailable" }
	end
	if typeof(setId) ~= "string" then
		return { ok = false, message = "Invalid Codex set" }
	end
	if profile.claimedCodexSets[setId] then
		return { ok = false, message = "Set already claimed" }
	end
	local def = Phase5Catalog.getCodexSet(setId)
	if def == nil then
		return { ok = false, message = "Unknown Codex set" }
	end
	if not Phase5Engine.isCodexSetComplete(profile, setId) then
		return { ok = false, message = "Discover all 3 items first" }
	end
	profile.claimedCodexSets[setId] = true
	profile.gems += def.rewardGems
	ProfileManager.SaveImmediate(player, false)
	return {
		ok = true,
		message = string.format("%s: +%d Gems, +%d%% ATK/HP!", def.name, def.rewardGems, def.bonusPctAtk),
	}
end

return ModesService
