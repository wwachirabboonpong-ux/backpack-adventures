--!strict
-- Phase 1 prototype catalog: 10 English-only items covering 1x1, 1x2, 2x1, 1x3, 2x2, L, T
-- footprints and all 4 socket roles (ActivateTarget, BuffSelf, BuffTarget, ListenHit).

local ItemSchema = require("../Types/ItemSchema")

type ItemConfig = ItemSchema.ItemConfig

local ById: { [string]: ItemConfig } = {
	wooden_sword = {
		id = "wooden_sword",
		name = "Wooden Sword",
		heroClass = "Warrior",
		rarity = "Common",
		basePrice = 3,
		tags = { "Weapon" },
		mode = "Cooldown",
		baseCooldownTicks = 40, -- 2.0s
		baseAccuracy = 0.90,
		damageCoeff = 1.0,
		statusOnHit = { status = "Burn", stacks = 1, target = "Enemy" },
		footprint = {
			{ col = 0, row = 0 },
			{ col = 0, row = 1 },
		},
	},

	whetstone = {
		id = "whetstone",
		name = "Whetstone",
		heroClass = "Neutral",
		rarity = "Common",
		basePrice = 2,
		tags = { "Accessory" },
		mode = "TriggeredOnly",
		baseCooldownTicks = 0,
		baseAccuracy = 1.0,
		footprint = {
			{ col = 0, row = 0 },
		},
		sockets = {
			{
				offset = { col = 0, row = -1 },
				requiredTags = { "Weapon" },
				role = "BuffTarget",
				bonusDmgPct = 0.20,
			},
			{
				offset = { col = 0, row = 1 },
				requiredTags = { "Weapon" },
				role = "BuffTarget",
				bonusDmgPct = 0.20,
			},
		},
	},

	apprentice_staff = {
		id = "apprentice_staff",
		name = "Apprentice Staff",
		heroClass = "Wizard",
		rarity = "Uncommon",
		basePrice = 4,
		tags = { "Weapon", "Staff" },
		mode = "Cooldown",
		baseCooldownTicks = 44, -- 2.2s
		baseAccuracy = 0.90,
		damageCoeff = 1.1,
		statusOnHit = { status = "Poison", stacks = 2, target = "Enemy" },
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
				bonusHastePct = 0.10,
			},
			{
				offset = { col = 1, row = 0 },
				requiredTags = { "Spell" },
				role = "ActivateTarget",
				bonusHastePct = 0.10,
			},
		},
	},

	energy_bolt = {
		id = "energy_bolt",
		name = "Energy Bolt",
		heroClass = "Wizard",
		rarity = "Common",
		basePrice = 3,
		tags = { "Weapon", "Spell" },
		mode = "TriggeredOnly",
		baseCooldownTicks = 0,
		baseAccuracy = 0.85,
		damageCoeff = 1.35,
		footprint = {
			{ col = 0, row = 0 },
			{ col = 1, row = 0 },
		},
	},

	buckler = {
		id = "buckler",
		name = "Buckler",
		heroClass = "Warrior",
		rarity = "Common",
		basePrice = 3,
		tags = { "Armor", "Shield" },
		mode = "Cooldown",
		baseCooldownTicks = 50, -- 2.5s
		baseAccuracy = 1.0,
		damageCoeff = 0,
		blockCoeff = 1.2,
		footprint = {
			{ col = 0, row = 0 },
		},
		sockets = {
			{
				offset = { col = 1, row = 0 },
				requiredTags = { "Weapon" },
				role = "BuffSelf",
				bonusHastePct = 0.15,
			},
		},
	},

	hunter_bow = {
		id = "hunter_bow",
		name = "Hunter Bow",
		heroClass = "Ranger",
		rarity = "Rare",
		basePrice = 5,
		tags = { "Weapon", "Bow" },
		mode = "Cooldown",
		baseCooldownTicks = 36, -- 1.8s
		baseAccuracy = 0.90,
		damageCoeff = 1.25,
		statusOnHit = { status = "Vamp", stacks = 2, target = "Self" },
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
				bonusCritPct = 0.15,
			},
		},
	},

	quiver = {
		id = "quiver",
		name = "Quiver",
		heroClass = "Ranger",
		rarity = "Uncommon",
		basePrice = 4,
		tags = { "Arrow", "Accessory" },
		mode = "TriggeredOnly",
		baseCooldownTicks = 0,
		baseAccuracy = 1.0,
		footprint = {
			{ col = 0, row = 0 },
			{ col = 0, row = 1 },
		},
		sockets = {
			{
				offset = { col = -1, row = 0 },
				requiredTags = { "Bow" },
				role = "BuffTarget",
				bonusHastePct = 0.25,
			},
		},
	},

	swift_gem = {
		id = "swift_gem",
		name = "Swift Gem",
		heroClass = "Neutral",
		rarity = "Rare",
		basePrice = 5,
		tags = { "Gem", "Accessory" },
		mode = "StartOfBattle",
		baseCooldownTicks = 0,
		baseAccuracy = 1.0,
		statusOnHit = { status = "Swift", stacks = 5, target = "Self" },
		footprint = {
			{ col = 0, row = 0 },
		},
		sockets = {
			{
				offset = { col = 0, row = -1 },
				requiredTags = { "Weapon" },
				role = "BuffTarget",
				bonusHastePct = 0.15,
			},
			{
				offset = { col = 1, row = 0 },
				requiredTags = { "Weapon" },
				role = "BuffTarget",
				bonusHastePct = 0.15,
			},
			{
				offset = { col = 0, row = 1 },
				requiredTags = { "Weapon" },
				role = "BuffTarget",
				bonusHastePct = 0.15,
			},
			{
				offset = { col = -1, row = 0 },
				requiredTags = { "Weapon" },
				role = "BuffTarget",
				bonusHastePct = 0.15,
			},
		},
	},

	battle_axe = {
		id = "battle_axe",
		name = "Battle Axe",
		heroClass = "Warrior",
		rarity = "Epic",
		basePrice = 6,
		tags = { "Weapon" },
		mode = "Cooldown",
		baseCooldownTicks = 56, -- 2.8s
		baseAccuracy = 0.85,
		damageCoeff = 1.8,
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
				bonusDmgPct = 0.25,
			},
			{
				offset = { col = 2, row = 1 },
				requiredTags = { "Accessory" },
				role = "BuffSelf",
				bonusDmgPct = 0.25,
			},
		},
	},

	thorns_armor = {
		id = "thorns_armor",
		name = "Thorns Armor",
		heroClass = "Warrior",
		rarity = "Rare",
		basePrice = 5,
		tags = { "Armor" },
		mode = "StartOfBattle",
		baseCooldownTicks = 0,
		baseAccuracy = 1.0,
		statusOnHit = { status = "Spike", stacks = 4, target = "Self" },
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
				bonusDmgPct = 0.15,
			},
		},
	},
}

local Order: { string } = {
	"wooden_sword",
	"whetstone",
	"apprentice_staff",
	"energy_bolt",
	"buckler",
	"hunter_bow",
	"quiver",
	"swift_gem",
	"battle_axe",
	"thorns_armor",
}

local StarterItems = {
	ById = ById,
	Order = table.freeze(Order),
}

function StarterItems.get(id: string): ItemConfig
	local cfg = ById[id]
	assert(cfg ~= nil, "Unknown StarterItem id: " .. tostring(id))
	return cfg
end

return table.freeze(StarterItems)
