--!strict
-- Chapter 1: Overgrown Forest (12 rounds, v3.5 shop weights, independent monster scaling).

local Balance = require("./MonsterBalance")
local ItemSchema = require("../Types/ItemSchema")
local CombatTypes = require("../Types/CombatTypes")

type ItemInstance = ItemSchema.ItemInstance
type CombatantStats = CombatTypes.CombatantStats
type TimeoutPolicy = CombatTypes.TimeoutPolicy

export type ShopWeights = {
	Common: number,
	Uncommon: number,
	Rare: number,
	Epic: number,
}

export type RoundConfig = {
	round: number,
	enemyName: string,
	isMiniBoss: boolean,
	isBoss: boolean,
	timeoutPolicy: TimeoutPolicy,
	stats: CombatantStats,
	enemyItems: { ItemInstance },
}

local function makeEnemyItem(uid: string, configId: string, col: number, row: number, rot: number?): ItemInstance
	return {
		uid = uid,
		configId = configId,
		gridCol = col,
		gridRow = row,
		rotation = rot or 0,
		actualPaidPrice = 3,
		isPermanentGear = false,
		inHoldingTray = false,
	}
end

local function scaleStats(round: number, isMiniBoss: boolean, isBoss: boolean): CombatantStats
	local stage = Balance.stages[round]
	return {
		maxHp = stage.hp,
		totalAtk = stage.atk,
		initialBlock = stage.block,
		bonusCritChance = if isBoss then 0.15 elseif isMiniBoss then 0.08 else 0.03,
		bonusCritDmg = 0,
		dmgReduction = stage.dr,
		additionalDmg = 0,
		finalDmgMult = 1,
	}
end

local Rounds: { RoundConfig } = {
	{
		round = 1,
		enemyName = "Goblin Scout",
		isMiniBoss = false,
		isBoss = false,
		timeoutPolicy = "DefeatAt35s",
		stats = scaleStats(1, false, false),
		enemyItems = {
			makeEnemyItem("e1_1", "training_blade", 2, 2),
			makeEnemyItem("e1_2", "oak_buckler", 4, 2),
		},
	},
	{
		round = 2,
		enemyName = "Slime Marauder",
		isMiniBoss = false,
		isBoss = false,
		timeoutPolicy = "DefeatAt35s",
		stats = scaleStats(2, false, false),
		enemyItems = {
			makeEnemyItem("e2_1", "heavy_club", 2, 2),
			makeEnemyItem("e2_2", "thorn_fang", 2, 4),
		},
	},
	{
		round = 3,
		enemyName = "Forest Bandit",
		isMiniBoss = false,
		isBoss = false,
		timeoutPolicy = "DefeatAt35s",
		stats = scaleStats(3, false, false),
		enemyItems = {
			makeEnemyItem("e3_1", "iron_dagger", 2, 2),
			makeEnemyItem("e3_2", "quilted_jerkin", 4, 2),
		},
	},
	{
		round = 4,
		enemyName = "Mossy Skeleton",
		isMiniBoss = false,
		isBoss = false,
		timeoutPolicy = "DefeatAt35s",
		stats = scaleStats(4, false, false),
		enemyItems = {
			makeEnemyItem("e4_1", "training_blade", 1, 2),
			makeEnemyItem("e4_2", "heavy_club", 3, 2),
			makeEnemyItem("e4_3", "oak_buckler", 5, 2),
		},
	},
	{
		round = 5,
		enemyName = "Thorn Imp",
		isMiniBoss = false,
		isBoss = false,
		timeoutPolicy = "DefeatAt35s",
		stats = scaleStats(5, false, false),
		enemyItems = {
			makeEnemyItem("e5_1", "spiked_hauberk", 2, 2),
			makeEnemyItem("e5_2", "venom_phial", 5, 2),
			makeEnemyItem("e5_3", "iron_dagger", 4, 3),
		},
	},
	{
		round = 6,
		enemyName = "Forest Troll",
		isMiniBoss = true,
		isBoss = false,
		timeoutPolicy = "DefeatAt35s",
		stats = scaleStats(6, true, false),
		enemyItems = {
			makeEnemyItem("e6_1", "spiked_maul", 1, 2),
			makeEnemyItem("e6_2", "plated_cuirass", 3, 2),
			makeEnemyItem("e6_3", "red_flask", 5, 1),
		},
	},
	{
		round = 7,
		enemyName = "Briar Archer",
		isMiniBoss = false,
		isBoss = false,
		timeoutPolicy = "DefeatAt35s",
		stats = scaleStats(7, false, false),
		enemyItems = {
			makeEnemyItem("e7_1", "short_bow", 2, 1),
			makeEnemyItem("e7_2", "leather_quiver", 4, 2),
			makeEnemyItem("e7_3", "venom_phial", 5, 3),
		},
	},
	{
		round = 8,
		enemyName = "Cinder Shaman",
		isMiniBoss = false,
		isBoss = false,
		timeoutPolicy = "DefeatAt35s",
		stats = scaleStats(8, false, false),
		enemyItems = {
			makeEnemyItem("e8_1", "training_staff", 2, 1),
			makeEnemyItem("e8_2", "fire_scroll", 3, 1),
			makeEnemyItem("e8_3", "quick_crystal", 2, 3),
		},
	},
	{
		round = 9,
		enemyName = "Ironback Guardian",
		isMiniBoss = false,
		isBoss = false,
		timeoutPolicy = "DefeatAt35s",
		stats = scaleStats(9, false, false),
		enemyItems = {
			makeEnemyItem("e9_1", "plated_cuirass", 1, 2),
			makeEnemyItem("e9_2", "spiked_targe", 4, 2),
			makeEnemyItem("e9_3", "spiked_hauberk", 4, 4),
		},
	},
	{
		round = 10,
		enemyName = "Frost Stalker",
		isMiniBoss = false,
		isBoss = false,
		timeoutPolicy = "DefeatAt35s",
		stats = scaleStats(10, false, false),
		enemyItems = {
			makeEnemyItem("e10_1", "viper_stiletto", 1, 2),
			makeEnemyItem("e10_2", "frost_arrow", 3, 2),
			makeEnemyItem("e10_3", "war_cleaver", 4, 3),
		},
	},
	{
		round = 11,
		enemyName = "Elder Warlord",
		isMiniBoss = false,
		isBoss = false,
		timeoutPolicy = "DefeatAt35s",
		stats = scaleStats(11, false, false),
		enemyItems = {
			makeEnemyItem("e11_1", "tempered_longsword", 1, 2),
			makeEnemyItem("e11_2", "flame_scepter", 5, 1),
			makeEnemyItem("e11_3", "chrono_prism", 2, 3),
		},
	},
	{
		round = 12,
		enemyName = "Ancient Treant Lord",
		isMiniBoss = false,
		isBoss = true,
		timeoutPolicy = "DefeatAt35s",
		stats = scaleStats(12, false, true),
		enemyItems = {
			makeEnemyItem("e12_1", "blood_cleaver", 1, 1),
			makeEnemyItem("e12_2", "juggernaut_plate", 4, 1),
			makeEnemyItem("e12_3", "chrono_prism", 1, 4),
			makeEnemyItem("e12_4", "frost_longbow", 4, 4, 90),
		},
	},
}

local Chapter1Config = {
	ChapterId = 1,
	ChapterName = "OVERGROWN FOREST",
	TotalRounds = 12,
	Rounds = table.freeze(Rounds),
}

function Chapter1Config.getRound(round: number): RoundConfig
	local clamped = math.clamp(math.floor(round), 1, 12)
	return Rounds[clamped]
end

function Chapter1Config.enemyStats(round: number, playerAtk: number): CombatantStats
	local cfg = Chapter1Config.getRound(round)
	local stats = table.clone(cfg.stats)
	stats.dmgReduction = Balance.reduction(cfg.round, playerAtk)
	return stats
end

-- Official v3.5 Shop Rarity Weights (sum always 100).
function Chapter1Config.getShopWeights(round: number): ShopWeights
	if round <= 2 then
		return { Common = 80, Uncommon = 20, Rare = 0, Epic = 0 }
	elseif round <= 4 then
		return { Common = 60, Uncommon = 30, Rare = 10, Epic = 0 }
	elseif round <= 7 then
		return { Common = 40, Uncommon = 35, Rare = 20, Epic = 5 }
	elseif round <= 10 then
		return { Common = 25, Uncommon = 35, Rare = 28, Epic = 12 }
	end
	return { Common = 15, Uncommon = 30, Rare = 35, Epic = 20 }
end

function Chapter1Config.getRoundGold(round: number): number
	local cfg = Chapter1Config.getRound(round)
	local base = 6 + math.floor(round / 2)
	if cfg.isMiniBoss or cfg.isBoss then
		base += 2
	end
	return base
end

return table.freeze(Chapter1Config)
