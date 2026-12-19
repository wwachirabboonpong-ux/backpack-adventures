--!strict
-- Pure-Luau Phase 6 Catalog (Endgame & LiveOps):
--   - Artifact & Pray (NO Showcase, Pity 50, Restore 50 Shards, ★1-10, S-Weapon Synergy)
--   - Gear Disassembly & Crafting (Ch.50+, 12 Epic -> 1 Legendary Prototype)
--   - Auras (LV.1-80)
--   - Skins (0★-5★) + Skin Skills (Quest -> Reward) + [Bleed] theme
--   - Endless Tower infinite scaling
-- Zero Roblox globals so headless Lune tests can require this module.

export type ArtifactDef = {
	id: string,
	name: string,
	rarity: "Epic" | "Legendary" | "Mythic",
	linkedSWeapon: string,
	baseAtkPct: number,
	baseHpPct: number,
	synergyDesc: string,
}

export type PrayRateEntry = {
	kind: string, -- "Shards" | "ArtifactFull" | "Enhancement" | "HolyEmber"
	ratePct: number,
}

export type AuraDef = {
	id: string,
	name: string,
	stat: "pctAtk" | "pctHp" | "critChance",
	perLevelValue: number, -- % per level
}

export type SkinDef = {
	id: string,
	name: string,
	bonusPctAtk: number,
	bonusPctHp: number,
	questTitle: string,
	questTarget: number,
	skillDesc: string,
	grantsBleedTheme: boolean,
}

export type EndlessFloorConfig = {
	floor: number,
	isBoss: boolean,
	enemyName: string,
	maxHp: number,
	totalAtk: number,
	initialBlock: number,
	rewardCoins: number,
	rewardGems: number,
	rewardHolyFire: number,
}

local ARTIFACT_STAR_CURVE = table.freeze({ 20, 30, 40, 50, 60, 80, 100, 120, 150, 200 })

local PRAY_RATES: { PrayRateEntry } = table.freeze({
	table.freeze({ kind = "Shards", ratePct = 70.00 }),
	table.freeze({ kind = "Enhancement", ratePct = 20.00 }),
	table.freeze({ kind = "HolyEmber", ratePct = 8.00 }),
	table.freeze({ kind = "ArtifactFull", ratePct = 2.00 }),
}) :: any

local ARTIFACTS: { ArtifactDef } = table.freeze({
	{
		id = "solar_aegis",
		name = "Solar Aegis",
		rarity = "Mythic",
		linkedSWeapon = "S-Relic Weapon",
		baseAtkPct = 6,
		baseHpPct = 10,
		synergyDesc = "+8% Block w/ S-Weapon",
	},
	{
		id = "crimson_edge",
		name = "Crimson Edge",
		rarity = "Mythic",
		linkedSWeapon = "S-Relic Weapon",
		baseAtkPct = 12,
		baseHpPct = 4,
		synergyDesc = "+12% Bleed DMG w/ S-Weapon",
	},
	{
		id = "astral_hourglass",
		name = "Astral Hourglass",
		rarity = "Legendary",
		linkedSWeapon = "S-Relic Ring1",
		baseAtkPct = 8,
		baseHpPct = 6,
		synergyDesc = "+10% Haste w/ S-Gear",
	},
	{
		id = "venom_chalice",
		name = "Venom Chalice",
		rarity = "Legendary",
		linkedSWeapon = "S-Relic Glove1",
		baseAtkPct = 9,
		baseHpPct = 5,
		synergyDesc = "+3 Poison Stacks w/ S-Gear",
	},
	{
		id = "frost_sigil",
		name = "Frost Sigil",
		rarity = "Epic",
		linkedSWeapon = "S-Relic Shield",
		baseAtkPct = 5,
		baseHpPct = 8,
		synergyDesc = "+6% DR w/ S-Shield",
	},
	{
		id = "ember_crown",
		name = "Ember Crown",
		rarity = "Epic",
		linkedSWeapon = "S-Relic Weapon",
		baseAtkPct = 7,
		baseHpPct = 5,
		synergyDesc = "+4 Burn Stacks w/ S-Weapon",
	},
}) :: any

local ARTIFACT_BY_ID: { [string]: ArtifactDef } = {}
for i = 1, #ARTIFACTS do
	ARTIFACT_BY_ID[ARTIFACTS[i].id] = ARTIFACTS[i]
end

local AURAS: { AuraDef } = table.freeze({
	{ id = "aura_fury", name = "Fury Aura", stat = "pctAtk", perLevelValue = 0.25 },
	{ id = "aura_bastion", name = "Bastion Aura", stat = "pctHp", perLevelValue = 0.30 },
	{ id = "aura_precision", name = "Precision Aura", stat = "critChance", perLevelValue = 0.15 },
}) :: any

local SKINS: { SkinDef } = table.freeze({
	{
		id = "skin_blood_knight",
		name = "Crimson Vanguard",
		bonusPctAtk = 4,
		bonusPctHp = 4,
		questTitle = "Win 3 Endless/Tower runs",
		questTarget = 3,
		skillDesc = "Inflicts [Bleed] HP Cap on Crit",
		grantsBleedTheme = true,
	},
	{
		id = "skin_arcane_weave",
		name = "Astral Weaver",
		bonusPctAtk = 3,
		bonusPctHp = 5,
		questTitle = "Pray 5 times",
		questTarget = 5,
		skillDesc = "+5% Spell Haste",
		grantsBleedTheme = false,
	},
	{
		id = "skin_emerald_stalker",
		name = "Mire Stalker",
		bonusPctAtk = 5,
		bonusPctHp = 2,
		questTitle = "Upgrade Aura 3 times",
		questTarget = 3,
		skillDesc = "+2 Poison on First Hit",
		grantsBleedTheme = false,
	},
	{
		id = "skin_frost_sovereign",
		name = "Frost Sovereign",
		bonusPctAtk = 3,
		bonusPctHp = 6,
		questTitle = "Craft 1 Prototype",
		questTarget = 1,
		skillDesc = "+10% Start Block",
		grantsBleedTheme = false,
	},
}) :: any

local SKIN_BY_ID: { [string]: SkinDef } = {}
for i = 1, #SKINS do
	SKIN_BY_ID[SKINS[i].id] = SKINS[i]
end

local Phase6Catalog = {
	-- Artifact & Pray (NO Showcase)
	PRAY_HOLY_FIRE_COST = 1,
	PRAY_GEMS_COST = 1500,
	PRAY_PITY = 50,
	ARTIFACT_RESTORE_SHARDS = 50,
	ARTIFACT_MAX_STARS = 10,
	ARTIFACT_STAR_CURVE = ARTIFACT_STAR_CURVE,
	PrayRates = PRAY_RATES,
	Artifacts = ARTIFACTS,
	ArtifactById = ARTIFACT_BY_ID,

	-- Gear Disassembly & Crafting (Ch.50+, 12 Epic -> 1 Legendary Prototype)
	CRAFT_UNLOCK_CHAPTER = 50,
	EPIC_PER_LEGENDARY_PROTO = 12,

	-- Auras (LV.1-80)
	AURA_MAX_LEVEL = 80,
	Auras = AURAS,

	-- Skins (0★-5★) + Skin Skills
	SKIN_MAX_STARS = 5,
	SKIN_UPGRADE_TOKEN_BASE = 15,
	Skins = SKINS,
	SkinById = SKIN_BY_ID,

	-- Artifact Rush Milestone (+2 Holy Fire)
	ARTIFACT_RUSH_TARGET = 10,
	ARTIFACT_RUSH_HOLY_FIRE = 2,
}

function Phase6Catalog.getArtifactStarCost(currentStars: number): number?
	return ARTIFACT_STAR_CURVE[currentStars + 1]
end

function Phase6Catalog.getAuraUpgradeCost(level: number): (number, number)
	local coins = math.floor(150 * (level ^ 1.22))
	local stones = math.floor(2 + level * 0.5)
	return coins, stones
end

function Phase6Catalog.getSkinStarCost(currentStars: number): number
	return Phase6Catalog.SKIN_UPGRADE_TOKEN_BASE * (currentStars + 1)
end

function Phase6Catalog.getEndlessFloorConfig(floor: number): EndlessFloorConfig
	local f = math.max(1, math.floor(floor))
	local isBoss = (f % 10) == 0
	local scale = 1 + (f - 1) * 0.16 + (math.max(0, f - 20) * 0.08)
	local bossMult = if isBoss then 1.5 else 1.0
	return {
		floor = f,
		isBoss = isBoss,
		enemyName = if isBoss then string.format("Endless Boss %d", f) else string.format("Endless F%d", f),
		maxHp = math.round(1100 * scale * bossMult),
		totalAtk = math.round(85 * scale * bossMult),
		initialBlock = math.round(95 * scale * (if isBoss then 1.25 else 1.0)),
		rewardCoins = math.round(140 + f * 25 + (if isBoss then 250 else 0)),
		rewardGems = if isBoss then 50 else 8,
		rewardHolyFire = if isBoss then 1 else 0,
	}
end

return table.freeze(Phase6Catalog)
