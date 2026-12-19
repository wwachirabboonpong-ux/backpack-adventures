--!strict
-- Full MVP Item Catalog (30 English-only items: 10 Starter + 8 Base Shop + 12 Merged Results).
-- Pure Luau, Require-by-String, Lune & Studio compatible. All footprints normalized to (0,0).

local ItemSchema = require("../Types/ItemSchema")
local StarterItems = require("./StarterItems")

type ItemConfig = ItemSchema.ItemConfig

local ById: { [string]: ItemConfig } = {}

-- Copy all 10 StarterItems unchanged so Phase 1/2 specs stay 100% compatible.
for i = 1, #StarterItems.Order do
	local id = StarterItems.Order[i]
	ById[id] = StarterItems.ById[id]
end

-- 8 Additional Base Shop Items
local extraBase: { ItemConfig } = {
	{
		id = "club",
		name = "Club",
		heroClass = "Warrior",
		rarity = "Common",
		basePrice = 3,
		tags = { "Weapon", "Blunt" },
		mode = "Cooldown",
		baseCooldownTicks = 34, -- 1.7s
		baseAccuracy = 0.80,
		damageCoeff = 1.05,
		footprint = {
			{ col = 0, row = 0 },
			{ col = 0, row = 1 },
		},
	},
	{
		id = "iron_fang",
		name = "Iron Fang",
		heroClass = "Neutral",
		rarity = "Common",
		basePrice = 2,
		tags = { "Accessory" },
		mode = "StartOfBattle",
		baseCooldownTicks = 0,
		baseAccuracy = 1.0,
		statusOnHit = { status = "Spike", stacks = 2, target = "Self" },
		footprint = {
			{ col = 0, row = 0 },
		},
		sockets = {
			{
				offset = { col = 0, row = -1 },
				requiredTags = { "Weapon", "Shield" },
				role = "BuffTarget",
				bonusDmgPct = 0.10,
			},
		},
	},
	{
		id = "fire_scroll",
		name = "Fire Scroll",
		heroClass = "Wizard",
		rarity = "Uncommon",
		basePrice = 3,
		tags = { "Spell", "Accessory" },
		mode = "Cooldown",
		baseCooldownTicks = 48,
		baseAccuracy = 0.90,
		damageCoeff = 0.75,
		statusOnHit = { status = "Burn", stacks = 2, target = "Enemy" },
		footprint = {
			{ col = 0, row = 0 },
			{ col = 0, row = 1 },
		},
	},
	{
		id = "venom_vial",
		name = "Venom Vial",
		heroClass = "Ranger",
		rarity = "Uncommon",
		basePrice = 3,
		tags = { "Potion", "Accessory" },
		mode = "StartOfBattle",
		baseCooldownTicks = 0,
		baseAccuracy = 1.0,
		statusOnHit = { status = "Poison", stacks = 3, target = "Enemy" },
		footprint = {
			{ col = 0, row = 0 },
		},
	},
	{
		id = "leather_vest",
		name = "Leather Vest",
		heroClass = "Neutral",
		rarity = "Common",
		basePrice = 3,
		tags = { "Armor" },
		mode = "StartOfBattle",
		baseCooldownTicks = 0,
		baseAccuracy = 1.0,
		blockCoeff = 1.8,
		footprint = {
			{ col = 0, row = 0 },
			{ col = 1, row = 0 },
			{ col = 0, row = 1 },
			{ col = 1, row = 1 },
		},
	},
	{
		id = "health_potion",
		name = "Health Potion",
		heroClass = "Neutral",
		rarity = "Common",
		basePrice = 2,
		tags = { "Potion", "Accessory" },
		mode = "Cooldown",
		baseCooldownTicks = 60,
		baseAccuracy = 1.0,
		healCoeff = 0.08,
		footprint = {
			{ col = 0, row = 0 },
		},
	},
	{
		id = "frost_shard",
		name = "Frost Shard",
		heroClass = "Wizard",
		rarity = "Rare",
		basePrice = 4,
		tags = { "Gem", "Accessory" },
		mode = "StartOfBattle",
		baseCooldownTicks = 0,
		baseAccuracy = 1.0,
		statusOnHit = { status = "Freeze", stacks = 6, target = "Enemy" },
		footprint = {
			{ col = 0, row = 0 },
		},
		sockets = {
			{
				offset = { col = 0, row = 1 },
				requiredTags = { "Weapon", "Gem" },
				role = "BuffTarget",
				bonusHastePct = 0.12,
			},
		},
	},
	{
		id = "steel_dagger",
		name = "Steel Dagger",
		heroClass = "Ranger",
		rarity = "Uncommon",
		basePrice = 3,
		tags = { "Weapon" },
		mode = "Cooldown",
		baseCooldownTicks = 24, -- 1.2s fast hit
		baseAccuracy = 0.92,
		damageCoeff = 0.70,
		footprint = {
			{ col = 0, row = 0 },
			{ col = 0, row = 1 },
		},
	},
}

-- 12 Merged Result Items
local mergedItems: { ItemConfig } = {
	{
		id = "spiked_club",
		name = "Spiked Club",
		heroClass = "Warrior",
		rarity = "Rare",
		basePrice = 6,
		tags = { "Weapon", "Blunt" },
		mode = "Cooldown",
		baseCooldownTicks = 38, -- 1.9s
		baseAccuracy = 0.85,
		damageCoeff = 1.45,
		statusOnHit = { status = "Spike", stacks = 3, target = "Self" },
		footprint = {
			{ col = 0, row = 0 },
			{ col = 0, row = 1 },
		},
	},
	{
		id = "tempered_blade",
		name = "Tempered Blade",
		heroClass = "Warrior",
		rarity = "Uncommon",
		basePrice = 5,
		tags = { "Weapon" },
		mode = "Cooldown",
		baseCooldownTicks = 36,
		baseAccuracy = 0.92,
		damageCoeff = 1.55,
		statusOnHit = { status = "Burn", stacks = 2, target = "Enemy" },
		footprint = {
			{ col = 0, row = 0 },
			{ col = 0, row = 1 },
		},
	},
	{
		id = "flame_staff",
		name = "Flame Staff",
		heroClass = "Wizard",
		rarity = "Rare",
		basePrice = 7,
		tags = { "Weapon", "Staff" },
		mode = "Cooldown",
		baseCooldownTicks = 40,
		baseAccuracy = 0.92,
		damageCoeff = 1.65,
		statusOnHit = { status = "Burn", stacks = 3, target = "Enemy" },
		footprint = {
			{ col = 0, row = 0 },
			{ col = 0, row = 1 },
			{ col = 0, row = 2 },
		},
		sockets = {
			{
				offset = { col = -1, row = 0 },
				requiredTags = { "Spell" },
				role = "ActivateTarget",
				bonusHastePct = 0.18,
			},
			{
				offset = { col = 1, row = 0 },
				requiredTags = { "Spell" },
				role = "ActivateTarget",
				bonusHastePct = 0.18,
			},
		},
	},
	{
		id = "arcane_barrage",
		name = "Arcane Barrage",
		heroClass = "Wizard",
		rarity = "Rare",
		basePrice = 6,
		tags = { "Weapon", "Spell" },
		mode = "TriggeredOnly",
		baseCooldownTicks = 0,
		baseAccuracy = 0.95,
		alwaysHits = true,
		damageCoeff = 2.35,
		footprint = {
			{ col = 0, row = 0 },
			{ col = 1, row = 0 },
		},
	},
	{
		id = "spiked_buckler",
		name = "Spiked Buckler",
		heroClass = "Warrior",
		rarity = "Uncommon",
		basePrice = 5,
		tags = { "Armor", "Shield" },
		mode = "Cooldown",
		baseCooldownTicks = 46,
		baseAccuracy = 1.0,
		blockCoeff = 1.8,
		statusOnHit = { status = "Spike", stacks = 2, target = "Self" },
		footprint = {
			{ col = 0, row = 0 },
		},
		sockets = {
			{
				offset = { col = 1, row = 0 },
				requiredTags = { "Weapon" },
				role = "BuffSelf",
				bonusHastePct = 0.22,
			},
		},
	},
	{
		id = "frost_bow",
		name = "Frost Bow",
		heroClass = "Ranger",
		rarity = "Epic",
		basePrice = 9,
		tags = { "Weapon", "Bow" },
		mode = "Cooldown",
		baseCooldownTicks = 32,
		baseAccuracy = 0.95,
		damageCoeff = 1.85,
		statusOnHit = { status = "Freeze", stacks = 4, target = "Enemy" },
		footprint = {
			{ col = 0, row = 0 },
			{ col = 0, row = 1 },
			{ col = 0, row = 2 },
			{ col = 1, row = 2 },
		},
		sockets = {
			{
				offset = { col = 1, row = 0 },
				requiredTags = { "Arrow" },
				role = "BuffSelf",
				bonusCritPct = 0.25,
			},
		},
	},
	{
		id = "venom_quiver",
		name = "Venom Quiver",
		heroClass = "Ranger",
		rarity = "Rare",
		basePrice = 7,
		tags = { "Arrow", "Accessory" },
		mode = "StartOfBattle",
		baseCooldownTicks = 0,
		baseAccuracy = 1.0,
		statusOnHit = { status = "Poison", stacks = 4, target = "Enemy" },
		footprint = {
			{ col = 0, row = 0 },
			{ col = 0, row = 1 },
		},
		sockets = {
			{
				offset = { col = -1, row = 0 },
				requiredTags = { "Bow" },
				role = "BuffTarget",
				bonusHastePct = 0.35,
			},
		},
	},
	{
		id = "venom_dagger",
		name = "Venom Dagger",
		heroClass = "Ranger",
		rarity = "Rare",
		basePrice = 6,
		tags = { "Weapon" },
		mode = "Cooldown",
		baseCooldownTicks = 22,
		baseAccuracy = 0.95,
		damageCoeff = 0.95,
		statusOnHit = { status = "Poison", stacks = 3, target = "Enemy" },
		footprint = {
			{ col = 0, row = 0 },
			{ col = 0, row = 1 },
		},
	},
	{
		id = "vampiric_axe",
		name = "Vampiric Axe",
		heroClass = "Warrior",
		rarity = "Legendary",
		basePrice = 9,
		tags = { "Weapon" },
		mode = "Cooldown",
		baseCooldownTicks = 48,
		baseAccuracy = 0.90,
		damageCoeff = 2.45,
		statusOnHit = { status = "Vamp", stacks = 4, target = "Self" },
		footprint = {
			{ col = 0, row = 0 },
			{ col = 1, row = 0 },
			{ col = 2, row = 0 },
			{ col = 1, row = 1 },
		},
		sockets = {
			{
				offset = { col = 0, row = 1 },
				requiredTags = { "Accessory" },
				role = "BuffSelf",
				bonusDmgPct = 0.35,
			},
			{
				offset = { col = 2, row = 1 },
				requiredTags = { "Accessory" },
				role = "BuffSelf",
				bonusDmgPct = 0.35,
			},
		},
	},
	{
		id = "plated_vest",
		name = "Plated Vest",
		heroClass = "Neutral",
		rarity = "Uncommon",
		basePrice = 6,
		tags = { "Armor" },
		mode = "StartOfBattle",
		baseCooldownTicks = 0,
		baseAccuracy = 1.0,
		blockCoeff = 3.2,
		footprint = {
			{ col = 0, row = 0 },
			{ col = 1, row = 0 },
			{ col = 0, row = 1 },
			{ col = 1, row = 1 },
		},
	},
	{
		id = "chrono_gem",
		name = "Chrono Gem",
		heroClass = "Neutral",
		rarity = "Epic",
		basePrice = 9,
		tags = { "Gem", "Accessory" },
		mode = "StartOfBattle",
		baseCooldownTicks = 0,
		baseAccuracy = 1.0,
		statusOnHit = { status = "Swift", stacks = 10, target = "Self" },
		footprint = {
			{ col = 0, row = 0 },
		},
		sockets = {
			{
				offset = { col = 0, row = -1 },
				requiredTags = { "Weapon" },
				role = "BuffTarget",
				bonusHastePct = 0.25,
			},
			{
				offset = { col = 1, row = 0 },
				requiredTags = { "Weapon" },
				role = "BuffTarget",
				bonusHastePct = 0.25,
			},
			{
				offset = { col = 0, row = 1 },
				requiredTags = { "Weapon" },
				role = "BuffTarget",
				bonusHastePct = 0.25,
			},
			{
				offset = { col = -1, row = 0 },
				requiredTags = { "Weapon" },
				role = "BuffTarget",
				bonusHastePct = 0.25,
			},
		},
	},
	{
		id = "runed_thorns",
		name = "Runed Thorns",
		heroClass = "Warrior",
		rarity = "Epic",
		basePrice = 8,
		tags = { "Armor" },
		mode = "StartOfBattle",
		baseCooldownTicks = 0,
		baseAccuracy = 1.0,
		piercing = true,
		statusOnHit = { status = "Spike", stacks = 8, target = "Self" },
		footprint = {
			{ col = 0, row = 0 },
			{ col = 1, row = 0 },
			{ col = 0, row = 1 },
			{ col = 1, row = 1 },
		},
		sockets = {
			{
				offset = { col = 0, row = -1 },
				requiredTags = { "Armor" },
				role = "ListenHit",
				bonusDmgPct = 0.25,
			},
		},
	},
}

local Order: { string } = {}
for i = 1, #StarterItems.Order do
	table.insert(Order, StarterItems.Order[i])
end
for i = 1, #extraBase do
	ById[extraBase[i].id] = extraBase[i]
	table.insert(Order, extraBase[i].id)
end

-- Base 18 items form the Shop pool by rarity.
local ShopPoolByRarity: { [string]: { string } } = {
	Common = {},
	Uncommon = {},
	Rare = {},
	Epic = {},
}
for i = 1, #Order do
	local cfg = ById[Order[i]]
	local pool = ShopPoolByRarity[cfg.rarity]
	if pool ~= nil then
		table.insert(pool, cfg.id)
	end
end

for i = 1, #mergedItems do
	ById[mergedItems[i].id] = mergedItems[i]
	table.insert(Order, mergedItems[i].id)
end

local ItemCatalog = {
	ById = ById,
	Order = table.freeze(Order),
	ShopPoolByRarity = table.freeze(ShopPoolByRarity),
}

function ItemCatalog.get(id: string): ItemConfig
	local cfg = ById[id]
	assert(cfg ~= nil, "Unknown ItemCatalog id: " .. tostring(id))
	return cfg
end

return table.freeze(ItemCatalog)
