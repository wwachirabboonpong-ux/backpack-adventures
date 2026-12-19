--!strict
-- Pure-Luau Meta RPG, Gacha (% Drop Rate), Robux & LiveOps Catalog (Phase 4).
-- Zero Roblox globals so headless Lune tests can validate all tables.

export type HeroDef = {
	id: string,
	name: string,
	heroClass: "Warrior" | "Ranger" | "Wizard",
	rarity: "Rare" | "Epic",
	baseHp: number,
	baseAtk: number,
	baseSupplyAbility: number,
	ownershipBonusPct: number,
	skillLinkDesc: string,
}

export type PetDef = {
	id: string,
	name: string,
	rarity: "Common" | "Rare" | "Epic" | "Legendary" | "Mythic",
	baseHp: number,
	baseAtk: number,
	activeDesc: string,
}

export type GachaRateEntry = {
	tier: string,
	ratePct: number, -- Explicit decimal % drop rate (table sums to 100.00)
}

export type GachaChestDef = {
	id: string,
	name: string,
	costGems: number?,
	keyType: string,
	pityEpic: number?,
	pitySEpic: number?,
	cumulativeTarget: number?,
	rates: { GachaRateEntry },
}

export type RobuxProductDef = {
	id: string,
	name: string,
	kind: "Gamepass" | "DevProduct",
	robuxPrice: number,
	desc: string,
	productId: number, -- Placeholder ID until published to Roblox Creator Dashboard
}

export type PromoCodeDef = {
	code: string,
	gems: number,
	coins: number,
	energy: number,
	keys: { [string]: number }?,
}

export type AttendanceRewardDef = {
	day: number,
	label: string,
	gems: number,
	coins: number,
	energy: number,
	keyType: string?,
	keyCount: number?,
}

export type QuestDef = {
	id: string,
	scope: "Daily" | "Weekly",
	title: string,
	pointsRequired: number,
	gems: number,
	coins: number,
	enhanceStones: number,
	holyFire: number?,
}

local GEAR_SLOTS = table.freeze({
	"Weapon",
	"Shield",
	"Ring1",
	"Ring2",
	"Glove1",
	"Glove2",
})

local GEAR_GRADES = table.freeze({
	"Common",
	"Uncommon",
	"Rare",
	"Epic",
	"Legendary",
	"Mythic",
})

local GEAR_GRADE_MULT = table.freeze({
	Common = 1.0,
	Uncommon = 1.35,
	Rare = 1.85,
	Epic = 2.6,
	Legendary = 3.8,
	Mythic = 5.4,
})

local HERO_SHARD_CURVE = table.freeze({ 50, 50, 100, 150, 200, 250, 300, 400, 500 })

local HEROES: { HeroDef } = table.freeze({
	-- 3 Warriors
	{
		id = "fighter",
		name = "Fighter",
		heroClass = "Warrior",
		rarity = "Rare",
		baseHp = 1200,
		baseAtk = 85,
		baseSupplyAbility = 5,
		ownershipBonusPct = 4,
		skillLinkDesc = "+6% Block on Start",
	},
	{
		id = "berserker",
		name = "Berserker",
		heroClass = "Warrior",
		rarity = "Epic",
		baseHp = 1350,
		baseAtk = 112,
		baseSupplyAbility = 8,
		ownershipBonusPct = 6,
		skillLinkDesc = "+10% DMG under 50% HP",
	},
	{
		id = "paladin",
		name = "Paladin",
		heroClass = "Warrior",
		rarity = "Epic",
		baseHp = 1600,
		baseAtk = 92,
		baseSupplyAbility = 8,
		ownershipBonusPct = 6,
		skillLinkDesc = "12% HP Shield at Tick 400",
	},
	-- 3 Rangers
	{
		id = "scout",
		name = "Scout",
		heroClass = "Ranger",
		rarity = "Rare",
		baseHp = 1050,
		baseAtk = 98,
		baseSupplyAbility = 5,
		ownershipBonusPct = 4,
		skillLinkDesc = "+5% Crit Chance",
	},
	{
		id = "venom_archer",
		name = "Venom Archer",
		heroClass = "Ranger",
		rarity = "Epic",
		baseHp = 1120,
		baseAtk = 118,
		baseSupplyAbility = 8,
		ownershipBonusPct = 6,
		skillLinkDesc = "+2 Poison on Weapon Crit",
	},
	{
		id = "windrunner",
		name = "Windrunner",
		heroClass = "Ranger",
		rarity = "Epic",
		baseHp = 1180,
		baseAtk = 114,
		baseSupplyAbility = 8,
		ownershipBonusPct = 6,
		skillLinkDesc = "+6 Swift at Start",
	},
	-- 3 Wizards
	{
		id = "apprentice",
		name = "Apprentice",
		heroClass = "Wizard",
		rarity = "Rare",
		baseHp = 1000,
		baseAtk = 104,
		baseSupplyAbility = 5,
		ownershipBonusPct = 4,
		skillLinkDesc = "+8% Spell Haste",
	},
	{
		id = "pyromancer",
		name = "Pyromancer",
		heroClass = "Wizard",
		rarity = "Epic",
		baseHp = 1060,
		baseAtk = 128,
		baseSupplyAbility = 8,
		ownershipBonusPct = 6,
		skillLinkDesc = "+2 Burn every 40 Ticks",
	},
	{
		id = "frost_mage",
		name = "Frost Mage",
		heroClass = "Wizard",
		rarity = "Epic",
		baseHp = 1150,
		baseAtk = 116,
		baseSupplyAbility = 8,
		ownershipBonusPct = 6,
		skillLinkDesc = "+3 Freeze on Start",
	},
	-- Phase 6 Expansion: +17 Heroes (total 26: 9 Warrior, 9 Ranger, 8 Wizard)
	-- +6 Warriors
	{
		id = "ironclad",
		name = "Ironclad",
		heroClass = "Warrior",
		rarity = "Rare",
		baseHp = 1420,
		baseAtk = 82,
		baseSupplyAbility = 5,
		ownershipBonusPct = 4,
		skillLinkDesc = "+8% Block Efficiency",
	},
	{
		id = "warlord",
		name = "Warlord",
		heroClass = "Warrior",
		rarity = "Epic",
		baseHp = 1520,
		baseAtk = 118,
		baseSupplyAbility = 8,
		ownershipBonusPct = 6,
		skillLinkDesc = "+3 Spike on Hit",
	},
	{
		id = "crimson_knight",
		name = "Crimson Knight",
		heroClass = "Warrior",
		rarity = "Epic",
		baseHp = 1480,
		baseAtk = 122,
		baseSupplyAbility = 8,
		ownershipBonusPct = 6,
		skillLinkDesc = "+2 Bleed on Crit",
	},
	{
		id = "bastion",
		name = "Bastion",
		heroClass = "Warrior",
		rarity = "Epic",
		baseHp = 1720,
		baseAtk = 88,
		baseSupplyAbility = 8,
		ownershipBonusPct = 6,
		skillLinkDesc = "15% HP Cushion on Start",
	},
	{
		id = "dreadnought",
		name = "Dreadnought",
		heroClass = "Warrior",
		rarity = "Epic",
		baseHp = 1660,
		baseAtk = 110,
		baseSupplyAbility = 8,
		ownershipBonusPct = 6,
		skillLinkDesc = "+6% DMG Reduction",
	},
	{
		id = "blade_master",
		name = "Blade Master",
		heroClass = "Warrior",
		rarity = "Epic",
		baseHp = 1380,
		baseAtk = 132,
		baseSupplyAbility = 8,
		ownershipBonusPct = 6,
		skillLinkDesc = "+10% Weapon Haste",
	},
	-- +6 Rangers
	{
		id = "tracker",
		name = "Tracker",
		heroClass = "Ranger",
		rarity = "Rare",
		baseHp = 1080,
		baseAtk = 102,
		baseSupplyAbility = 5,
		ownershipBonusPct = 4,
		skillLinkDesc = "+6% Accuracy",
	},
	{
		id = "shadow_blade",
		name = "Shadow Blade",
		heroClass = "Ranger",
		rarity = "Epic",
		baseHp = 1100,
		baseAtk = 128,
		baseSupplyAbility = 8,
		ownershipBonusPct = 6,
		skillLinkDesc = "+12% Crit DMG",
	},
	{
		id = "plague_hunter",
		name = "Plague Hunter",
		heroClass = "Ranger",
		rarity = "Epic",
		baseHp = 1160,
		baseAtk = 116,
		baseSupplyAbility = 8,
		ownershipBonusPct = 6,
		skillLinkDesc = "+3 Poison on Start",
	},
	{
		id = "storm_archer",
		name = "Storm Archer",
		heroClass = "Ranger",
		rarity = "Epic",
		baseHp = 1140,
		baseAtk = 124,
		baseSupplyAbility = 8,
		ownershipBonusPct = 6,
		skillLinkDesc = "+5% Bow Crit Chance",
	},
	{
		id = "beast_tamer",
		name = "Beast Tamer",
		heroClass = "Ranger",
		rarity = "Epic",
		baseHp = 1240,
		baseAtk = 112,
		baseSupplyAbility = 8,
		ownershipBonusPct = 6,
		skillLinkDesc = "+10% Pet Stats",
	},
	{
		id = "night_stalker",
		name = "Night Stalker",
		heroClass = "Ranger",
		rarity = "Epic",
		baseHp = 1110,
		baseAtk = 130,
		baseSupplyAbility = 8,
		ownershipBonusPct = 6,
		skillLinkDesc = "+2 Bleed on First Hit",
	},
	-- +5 Wizards
	{
		id = "acolyte",
		name = "Acolyte",
		heroClass = "Wizard",
		rarity = "Rare",
		baseHp = 1090,
		baseAtk = 96,
		baseSupplyAbility = 5,
		ownershipBonusPct = 4,
		skillLinkDesc = "+2 Regen on Start",
	},
	{
		id = "void_caller",
		name = "Void Caller",
		heroClass = "Wizard",
		rarity = "Epic",
		baseHp = 1080,
		baseAtk = 134,
		baseSupplyAbility = 8,
		ownershipBonusPct = 6,
		skillLinkDesc = "+8% Final Spell DMG",
	},
	{
		id = "chrono_sage",
		name = "Chrono Sage",
		heroClass = "Wizard",
		rarity = "Epic",
		baseHp = 1160,
		baseAtk = 120,
		baseSupplyAbility = 8,
		ownershipBonusPct = 6,
		skillLinkDesc = "+8 Swift on Start",
	},
	{
		id = "storm_weaver",
		name = "Storm Weaver",
		heroClass = "Wizard",
		rarity = "Epic",
		baseHp = 1100,
		baseAtk = 128,
		baseSupplyAbility = 8,
		ownershipBonusPct = 6,
		skillLinkDesc = "+2 Burn on Spell Crit",
	},
	{
		id = "blood_mage",
		name = "Blood Mage",
		heroClass = "Wizard",
		rarity = "Epic",
		baseHp = 1200,
		baseAtk = 126,
		baseSupplyAbility = 8,
		ownershipBonusPct = 6,
		skillLinkDesc = "+2 Vamp & +1 Bleed",
	},
}) :: any

local HERO_BY_ID: { [string]: HeroDef } = {}
for i = 1, #HEROES do
	HERO_BY_ID[HEROES[i].id] = HEROES[i]
end

local PETS: { PetDef } = table.freeze({
	{
		id = "mimic",
		name = "Mimic",
		rarity = "Rare",
		baseHp = 180,
		baseAtk = 18,
		activeDesc = "Instant Merge (1 EN)",
	},
	{
		id = "mini_mimic",
		name = "Mini Mimic",
		rarity = "Common",
		baseHp = 120,
		baseAtk = 12,
		activeDesc = "+2 Shop Gold / Round",
	},
	{
		id = "wolf",
		name = "Timber Wolf",
		rarity = "Rare",
		baseHp = 210,
		baseAtk = 26,
		activeDesc = "+4 Spike at Start",
	},
	{
		id = "butterfly",
		name = "Mana Moth",
		rarity = "Epic",
		baseHp = 240,
		baseAtk = 22,
		activeDesc = "+3 Regen every 40 Ticks",
	},
	{
		id = "firefox",
		name = "Ember Fox",
		rarity = "Legendary",
		baseHp = 320,
		baseAtk = 44,
		activeDesc = "+4 Burn at Start",
	},
	{
		id = "phoenix",
		name = "Ash Phoenix",
		rarity = "Mythic",
		baseHp = 480,
		baseAtk = 68,
		activeDesc = "Lethal Save: Revive 18% HP",
	},
}) :: any

local PET_BY_ID: { [string]: PetDef } = {}
for i = 1, #PETS do
	PET_BY_ID[PETS[i].id] = PETS[i]
end

local GACHA_CHESTS: { GachaChestDef } = table.freeze({
	{
		id = "adventurer_chest",
		name = "Adventurer's Chest",
		costGems = 80,
		keyType = "silver",
		pityEpic = nil,
		pitySEpic = nil,
		cumulativeTarget = nil,
		rates = table.freeze({
			table.freeze({ tier = "Common", ratePct = 70.00 }),
			table.freeze({ tier = "Uncommon", ratePct = 22.00 }),
			table.freeze({ tier = "Rare", ratePct = 7.00 }),
			table.freeze({ tier = "Epic", ratePct = 1.00 }),
		}) :: any,
	},
	{
		id = "epic_supply_chest",
		name = "Epic Supply Chest",
		costGems = nil, -- Gold Key only
		keyType = "gold",
		pityEpic = nil,
		pitySEpic = nil,
		cumulativeTarget = nil,
		rates = table.freeze({
			table.freeze({ tier = "Uncommon", ratePct = 55.00 }),
			table.freeze({ tier = "Rare", ratePct = 34.60 }),
			table.freeze({ tier = "Epic", ratePct = 10.00 }),
			table.freeze({ tier = "S-Epic", ratePct = 0.40 }),
		}) :: any,
	},
	{
		id = "legendary_chest",
		name = "Legendary Treasure",
		costGems = 300,
		keyType = "legendary",
		pityEpic = 10,
		pitySEpic = 40,
		cumulativeTarget = nil,
		rates = table.freeze({
			table.freeze({ tier = "Rare", ratePct = 60.00 }),
			table.freeze({ tier = "Epic", ratePct = 39.35 }),
			table.freeze({ tier = "S-Epic", ratePct = 0.65 }),
		}) :: any,
	},
	{
		id = "special_chest",
		name = "Special Treasure",
		costGems = 300,
		keyType = "special",
		pityEpic = 10,
		pitySEpic = 40,
		cumulativeTarget = 180,
		rates = table.freeze({
			table.freeze({ tier = "Rare", ratePct = 55.00 }),
			table.freeze({ tier = "Epic", ratePct = 43.80 }),
			table.freeze({ tier = "S-Epic", ratePct = 1.20 }),
		}) :: any,
	},
	{
		id = "pet_nest",
		name = "Pet Nest",
		costGems = 150,
		keyType = "pet_egg",
		pityEpic = nil,
		pitySEpic = nil,
		cumulativeTarget = nil,
		rates = table.freeze({
			table.freeze({ tier = "Common", ratePct = 60.00 }),
			table.freeze({ tier = "Rare", ratePct = 30.00 }),
			table.freeze({ tier = "Epic", ratePct = 9.00 }),
			table.freeze({ tier = "Legendary", ratePct = 0.95 }),
			table.freeze({ tier = "Mythic", ratePct = 0.05 }),
		}) :: any,
	},
}) :: any

local GACHA_BY_ID: { [string]: GachaChestDef } = {}
for i = 1, #GACHA_CHESTS do
	GACHA_BY_ID[GACHA_CHESTS[i].id] = GACHA_CHESTS[i]
end

local ROBUX_CATALOG: { RobuxProductDef } = table.freeze({
	{
		id = "pass_speed_3x",
		name = "Battle Speed 3x",
		kind = "Gamepass",
		robuxPrice = 199,
		desc = "Unlocks 3x speed button in Battle",
		productId = 0,
	},
	{
		id = "pass_legendary_bag",
		name = "Legendary Backpack",
		kind = "Gamepass",
		robuxPrice = 399,
		desc = "Unlocks full 8x6 (48 cells) per class",
		productId = 0,
	},
	{
		id = "pass_lifetime_vip",
		name = "Lifetime VIP Card",
		kind = "Gamepass",
		robuxPrice = 999,
		desc = "Daily 800 Gems + 10 EN forever",
		productId = 0,
	},
	{
		id = "prod_gems_small",
		name = "Gems Pouch (100)",
		kind = "DevProduct",
		robuxPrice = 80,
		desc = "100 Gems (x2 first purchase)",
		productId = 0,
	},
	{
		id = "prod_gems_large",
		name = "Gems Chest (6500)",
		kind = "DevProduct",
		robuxPrice = 4500,
		desc = "6,500 Gems (x2 first purchase)",
		productId = 0,
	},
	{
		id = "prod_monthly_card",
		name = "Monthly Card (30d)",
		kind = "DevProduct",
		robuxPrice = 299,
		desc = "+20 Max EN, +20% Exp, Unlimited Quick",
		productId = 0,
	},
	{
		id = "prod_energy_refill",
		name = "Energy Refill +30",
		kind = "DevProduct",
		robuxPrice = 49,
		desc = "Adds +30 Energy immediately",
		productId = 0,
	},
	{
		id = "prod_chapter_fund",
		name = "Chapter Fund",
		kind = "DevProduct",
		robuxPrice = 399,
		desc = "Unlocks premium chapter milestones",
		productId = 0,
	},
}) :: any

local PROMO_CODES: { [string]: PromoCodeDef } = table.freeze({
	OVERGEARED = table.freeze({
		code = "OVERGEARED",
		gems = 300,
		coins = 1000,
		energy = 15,
		keys = table.freeze({ silver = 2 }),
	}) :: any,
	HERO2026 = table.freeze({
		code = "HERO2026",
		gems = 500,
		coins = 2000,
		energy = 0,
		keys = table.freeze({ legendary = 1 }),
	}) :: any,
	BAGMASTER = table.freeze({
		code = "BAGMASTER",
		gems = 200,
		coins = 500,
		energy = 20,
		keys = table.freeze({ pet_egg = 1 }),
	}) :: any,
}) :: any

local ATTENDANCE_7DAY: { AttendanceRewardDef } = table.freeze({
	{ day = 1, label = "200 Gems", gems = 200, coins = 0, energy = 0, keyType = nil, keyCount = nil },
	{ day = 2, label = "1000 Coins", gems = 0, coins = 1000, energy = 0, keyType = nil, keyCount = nil },
	{ day = 3, label = "1 Gold Key", gems = 0, coins = 0, energy = 0, keyType = "gold", keyCount = 1 },
	{ day = 4, label = "20 Energy", gems = 0, coins = 0, energy = 20, keyType = nil, keyCount = nil },
	{ day = 5, label = "1 Pet Egg", gems = 0, coins = 0, energy = 0, keyType = "pet_egg", keyCount = 1 },
	{ day = 6, label = "300 Gems", gems = 300, coins = 500, energy = 0, keyType = nil, keyCount = nil },
	{ day = 7, label = "1 Leg. Key", gems = 250, coins = 0, energy = 0, keyType = "legendary", keyCount = 1 },
}) :: any

local QUESTS: { QuestDef } = table.freeze({
	{
		id = "daily_20",
		scope = "Daily",
		title = "Daily 20 pts",
		pointsRequired = 20,
		gems = 40,
		coins = 300,
		enhanceStones = 3,
	},
	{
		id = "daily_60",
		scope = "Daily",
		title = "Daily 60 pts",
		pointsRequired = 60,
		gems = 80,
		coins = 600,
		enhanceStones = 6,
	},
	{
		id = "weekly_100",
		scope = "Weekly",
		title = "Weekly 100 pts",
		pointsRequired = 100,
		gems = 250,
		coins = 2000,
		enhanceStones = 15,
		holyFire = 1,
	},
}) :: any

local BACKPACK_TIER_COSTS = table.freeze({
	Base = 0,
	Rare = 1500, -- Coins
	Epic = 4000, -- Coins
	Legendary = 900, -- Gems (or Gamepass)
})

local MetaCatalog = {
	GearSlots = GEAR_SLOTS,
	GearGrades = GEAR_GRADES,
	GearGradeMult = GEAR_GRADE_MULT,
	HeroShardCurve = HERO_SHARD_CURVE,
	Heroes = HEROES,
	HeroById = HERO_BY_ID,
	Pets = PETS,
	PetById = PET_BY_ID,
	GachaChests = GACHA_CHESTS,
	GachaById = GACHA_BY_ID,
	RobuxCatalog = ROBUX_CATALOG,
	PromoCodes = PROMO_CODES,
	Attendance7Day = ATTENDANCE_7DAY,
	Quests = QUESTS,
	BackpackTierCosts = BACKPACK_TIER_COSTS,
	MAX_GEAR_SLOT_LEVEL = 100,
	MAX_PET_LEVEL = 100,
	MAX_TRAINING_LEVEL = 1500,
	MAX_HERO_STARS = 9,
}

function MetaCatalog.getGearSlotStoneCost(level: number): number
	return math.floor(2 + 0.6 * (level ^ 1.2))
end

function MetaCatalog.getGearSlotBlueprintCost(level: number): number
	if level % 10 == 0 then
		return 1 + math.floor(level / 10)
	end
	return 0
end

function MetaCatalog.getPetTreatCost(level: number): number
	return math.floor(15 * (level ^ 1.15))
end

function MetaCatalog.getTrainingCoinCost(level: number): number
	return math.floor(100 * (level ^ 1.28))
end

function MetaCatalog.getHeroShardCost(currentStars: number): number?
	return HERO_SHARD_CURVE[currentStars + 1]
end

function MetaCatalog.getNextGearGrade(grade: string): string?
	for i = 1, #GEAR_GRADES - 1 do
		if GEAR_GRADES[i] == grade then
			return GEAR_GRADES[i + 1]
		end
	end
	return nil
end

return table.freeze(MetaCatalog)
