--!strict
-- Pure-Luau Phase 5 Catalog: Async PvP Arena, Tower of Trials (120 floors, cycle 12),
-- Daily Dungeons, Limited Rush Events, Dragon's Blessing (Lv.1-9, 5 slots, 3 presets/hero),
-- Rankings, and Codex Set Rewards.
-- Zero Roblox globals so headless Lune tests can require this module.

export type ArenaShopItemDef = {
	id: string,
	name: string,
	costTokens: number,
	rewardKind: "enhanceStones" | "blueprints" | "petTreats" | "classGems" | "sealStones" | "legendaryKey",
	amount: number,
}

export type TowerFloorConfig = {
	floor: number,
	cycleStage: number, -- 1..12
	isBoss: boolean, -- every 10th floor (x-10) grants +10 overflow tickets
	enemyName: string,
	maxHp: number,
	totalAtk: number,
	initialBlock: number,
	rewardCoins: number,
	rewardGems: number,
	rewardClassGems: number,
	bonusTickets: number,
}

export type DailyDungeonDef = {
	id: string,
	name: string,
	desc: string,
	rewardKind: "enhanceStones" | "blueprints" | "petTreats",
	baseAmount: number,
	dailyAttempts: number,
}

export type RushMilestoneDef = {
	id: string,
	rushId: string,
	name: string,
	pointsRequired: number,
	gems: number,
	classGems: number,
	sealStones: number,
}

export type RushEventDef = {
	id: string,
	name: string,
	sourceAction: string,
}

export type BlessingStatDef = {
	stat: "atk" | "hp" | "block" | "pctAtk" | "pctHp" | "critChance",
	label: string,
	baseValue: number,
}

export type CodexSetDef = {
	id: string,
	name: string,
	itemIds: { string },
	rewardGems: number,
	bonusPctAtk: number,
	bonusPctHp: number,
}

local ARENA_SHOP: { ArenaShopItemDef } = table.freeze({
	{ id = "arena_stones", name = "15 Stones", costTokens = 60, rewardKind = "enhanceStones", amount = 15 },
	{ id = "arena_bp", name = "2 Blueprints", costTokens = 90, rewardKind = "blueprints", amount = 2 },
	{ id = "arena_class_gems", name = "20 Class Gems", costTokens = 100, rewardKind = "classGems", amount = 20 },
	{ id = "arena_seal", name = "3 Seal Stones", costTokens = 120, rewardKind = "sealStones", amount = 3 },
	{ id = "arena_key", name = "1 Leg. Key", costTokens = 250, rewardKind = "legendaryKey", amount = 1 },
}) :: any

local TOWER_RULES = table.freeze({
	disableShop = true,
	disablePetActive = true,
})

local TOWER_CYCLE_NAMES = table.freeze({
	"Trial Slime",
	"Trial Goblin",
	"Trial Archer",
	"Trial Wolf",
	"Trial Mage",
	"Trial Knight",
	"Trial Viper",
	"Trial Golem",
	"Trial Wraith",
	"Floor Warden",
	"Trial Guard",
	"Cycle Champion",
})

local DAILY_DUNGEONS: { DailyDungeonDef } = table.freeze({
	{
		id = "stones_crypt",
		name = "Stones Crypt",
		desc = "Drops Enhance Stones",
		rewardKind = "enhanceStones",
		baseAmount = 12,
		dailyAttempts = 2,
	},
	{
		id = "blueprint_vault",
		name = "Blueprint Vault",
		desc = "Drops Gear Blueprints",
		rewardKind = "blueprints",
		baseAmount = 2,
		dailyAttempts = 2,
	},
	{
		id = "treat_meadow",
		name = "Treat Meadow",
		desc = "Drops Pet Treats",
		rewardKind = "petTreats",
		baseAmount = 80,
		dailyAttempts = 2,
	},
}) :: any

local RUSH_EVENTS: { RushEventDef } = table.freeze({
	{ id = "arena_rush", name = "Arena Rush", sourceAction = "Win Arena fights" },
	{ id = "tower_rush", name = "Tower Rush", sourceAction = "Clear Tower floors" },
	{ id = "blessing_rush", name = "Blessing Rush", sourceAction = "Roll Dragon's Blessing" },
	{ id = "chapter_rush", name = "Chapter Rush", sourceAction = "Play Chapter runs" },
	{ id = "pet_rush", name = "Pet / Egg Rush", sourceAction = "Pull Pet Nest eggs" },
}) :: any

local RUSH_MILESTONES: { RushMilestoneDef } = table.freeze({
	{
		id = "arena_rush_3",
		rushId = "arena_rush",
		name = "Arena Rush: 3 pts",
		pointsRequired = 3,
		gems = 60,
		classGems = 10,
		sealStones = 1,
	},
	{
		id = "tower_rush_5",
		rushId = "tower_rush",
		name = "Tower Rush: 5 pts",
		pointsRequired = 5,
		gems = 80,
		classGems = 15,
		sealStones = 2,
	},
	{
		id = "blessing_rush_3",
		rushId = "blessing_rush",
		name = "Blessing Rush: 3 pts",
		pointsRequired = 3,
		gems = 60,
		classGems = 10,
		sealStones = 2,
	},
	{
		id = "chapter_rush_3",
		rushId = "chapter_rush",
		name = "Chapter Rush: 3 pts",
		pointsRequired = 3,
		gems = 70,
		classGems = 10,
		sealStones = 1,
	},
	{
		id = "pet_rush_3",
		rushId = "pet_rush",
		name = "Pet Rush: 3 pts",
		pointsRequired = 3,
		gems = 60,
		classGems = 10,
		sealStones = 2,
	},
}) :: any

local BLESSING_STAT_POOL: { BlessingStatDef } = table.freeze({
	{ stat = "atk", label = "ATK", baseValue = 18 },
	{ stat = "hp", label = "HP", baseValue = 140 },
	{ stat = "block", label = "BLK", baseValue = 36 },
	{ stat = "pctAtk", label = "%ATK", baseValue = 2 },
	{ stat = "pctHp", label = "%HP", baseValue = 2 },
	{ stat = "critChance", label = "%CRIT", baseValue = 1 },
}) :: any

local BLESSING_RARITIES = table.freeze({
	table.freeze({ name = "Common", weight = 55, mult = 1.0 }),
	table.freeze({ name = "Rare", weight = 28, mult = 1.5 }),
	table.freeze({ name = "Epic", weight = 13, mult = 2.2 }),
	table.freeze({ name = "Legendary", weight = 4, mult = 3.2 }),
})

-- All item IDs verified against src/Shared/Configs/ItemCatalog.luau + StarterItems.luau
local CODEX_SETS: { CodexSetDef } = table.freeze({
	{
		id = "set_starter_blade",
		name = "Warrior Basics",
		itemIds = table.freeze({ "training_blade", "oak_buckler", "iron_whetstone" }) :: any,
		rewardGems = 80,
		bonusPctAtk = 2,
		bonusPctHp = 2,
	},
	{
		id = "set_forge_basics",
		name = "Frontline Trio",
		itemIds = table.freeze({ "heavy_club", "thorn_fang", "short_bow" }) :: any,
		rewardGems = 80,
		bonusPctAtk = 2,
		bonusPctHp = 1,
	},
	{
		id = "set_arcane_core",
		name = "Arcane Core",
		itemIds = table.freeze({ "training_staff", "arcane_bolt", "fire_scroll" }) :: any,
		rewardGems = 120,
		bonusPctAtk = 3,
		bonusPctHp = 2,
	},
	{
		id = "set_venom_hunt",
		name = "Venom Hunt",
		itemIds = table.freeze({ "venom_phial", "venom_quiver", "viper_stiletto" }) :: any,
		rewardGems = 160,
		bonusPctAtk = 4,
		bonusPctHp = 3,
	},
	{
		id = "set_merged_legends",
		name = "Masterwork Arsenal",
		itemIds = table.freeze({ "tempered_longsword", "flame_scepter", "juggernaut_plate" }) :: any,
		rewardGems = 240,
		bonusPctAtk = 5,
		bonusPctHp = 5,
	},
}) :: any

local Phase5Catalog = {
	-- Arena
	ARENA_BASE_RATING = 1000,
	ARENA_DAILY_TICKETS = 5,
	ARENA_PACK_BUCKET_MIN = 15,
	ARENA_PACK_BUCKET_MAX = 20,
	ARENA_CACHE_TTL_SEC = 60,
	ArenaShop = ARENA_SHOP,

	-- Tower of Trials (120 floors, cycle of 12, Boss x-10 = +10 overflow tickets)
	TOWER_TOTAL_FLOORS = 120,
	TOWER_CYCLE_LEN = 12,
	TOWER_DAILY_TICKET_CAP = 10,
	TOWER_BOSS_BONUS_TICKETS = 10,
	TowerRules = TOWER_RULES,

	-- Daily Dungeons & Rush Events
	DailyDungeons = DAILY_DUNGEONS,
	RushEvents = RUSH_EVENTS,
	RushMilestones = RUSH_MILESTONES,

	-- Dragon's Blessing (Lv.1-9, 5 slots, 3 presets/hero)
	BLESSING_MAX_LEVEL = 9,
	BLESSING_SLOT_COUNT = 5,
	BLESSING_PRESETS_PER_HERO = 3,
	BLESSING_ROLL_CLASS_GEMS = 10,
	BLESSING_SEAL_STONE_PER_LOCK = 1,
	BLESSING_XP_PER_LEVEL = 30,
	BlessingStatPool = BLESSING_STAT_POOL,
	BlessingRarities = BLESSING_RARITIES,

	-- Rankings & Codex
	RANKING_MAX_VISIBLE = 100,
	CodexSets = CODEX_SETS,
}

function Phase5Catalog.getFloorConfig(floor: number): TowerFloorConfig
	local clamped = math.clamp(math.floor(floor), 1, Phase5Catalog.TOWER_TOTAL_FLOORS)
	local cycleStage = ((clamped - 1) % Phase5Catalog.TOWER_CYCLE_LEN) + 1
	local isBoss = (clamped % 10) == 0
	local tierMult = 1 + (clamped - 1) * 0.11
	local bossMult = if isBoss then 1.45 else 1.0

	return {
		floor = clamped,
		cycleStage = cycleStage,
		isBoss = isBoss,
		enemyName = string.format("F%d %s", clamped, TOWER_CYCLE_NAMES[cycleStage]),
		maxHp = math.round(900 * tierMult * bossMult),
		totalAtk = math.round(70 * tierMult * bossMult),
		initialBlock = math.round(80 * tierMult * (if isBoss then 1.25 else 1.0)),
		rewardCoins = math.round(120 + clamped * 15 + (if isBoss then 200 else 0)),
		rewardGems = if isBoss then 40 else 10,
		rewardClassGems = if isBoss then 12 else 3,
		bonusTickets = if isBoss then Phase5Catalog.TOWER_BOSS_BONUS_TICKETS else 0,
	}
end

function Phase5Catalog.getArenaShopItem(id: string): ArenaShopItemDef?
	for i = 1, #ARENA_SHOP do
		if ARENA_SHOP[i].id == id then
			return ARENA_SHOP[i]
		end
	end
	return nil
end

function Phase5Catalog.getDungeon(id: string): DailyDungeonDef?
	for i = 1, #DAILY_DUNGEONS do
		if DAILY_DUNGEONS[i].id == id then
			return DAILY_DUNGEONS[i]
		end
	end
	return nil
end

function Phase5Catalog.getRushMilestone(id: string): RushMilestoneDef?
	for i = 1, #RUSH_MILESTONES do
		if RUSH_MILESTONES[i].id == id then
			return RUSH_MILESTONES[i]
		end
	end
	return nil
end

function Phase5Catalog.getCodexSet(id: string): CodexSetDef?
	for i = 1, #CODEX_SETS do
		if CODEX_SETS[i].id == id then
			return CODEX_SETS[i]
		end
	end
	return nil
end

return table.freeze(Phase5Catalog)
