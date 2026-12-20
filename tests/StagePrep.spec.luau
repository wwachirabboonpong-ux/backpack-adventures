--!strict
local Prep = require("../src/Shared/Engine/StagePrep")
local Guard = require("../src/Shared/Engine/RemoteGuard")
local Loadout = require("../src/Shared/Engine/CombatLoadout")
local Grid = require("../src/Shared/Engine/GridMath")
local Bags = require("../src/Shared/Configs/BackpackTiers")
local Items = require("../src/Shared/Configs/ItemCatalog")
local p = require("../src/Shared/Engine/ProfileMigrations").createDefaultProfile(0)
local n = 0
local function check(result: any, message: string)
	assert(result, message)
	n += 1
end
local legacy: any = require("../src/Shared/Engine/ProfileMigrations").createDefaultProfile(0)
legacy.unlockedBackpackTiers.Warrior = "Epic"
legacy.presets[1].tier = "Epic"
legacy.unlockedBackpackTiers.Ranger = "Rare"
local restored = require("../src/Shared/Engine/ProfileMigrations").migrate(legacy, 1)
check(
	restored.unlockedBackpackTiers.Warrior == "Legendary" and restored.presets[1].tier == "Legendary",
	"legacy capacity"
)
check(
	restored.unlockedBackpackTiers.Ranger == "Rare" and restored.unlockedBackpackTiers.Wizard == "Base",
	"per-class ownership"
)
local d = Prep.draft(p, 2)
local invalid = table.clone(d)
invalid.tier = "Epic"
check(not Prep.validate(p, invalid), "no new legacy requests")
check(Guard.valid(true, "ConfirmStage", d) and not Guard.valid(false, "ConfirmStage", d), "lobby only")
check(not Guard.valid(true, "StartRun", 1), "no shortcut")
check(Prep.limit(p, d.heroId) == 5, "fighter allowance")
d.gearUids.Weapon = nil
table.clear(d.petUids)
check(p.presets[2].gearUids.Weapon and #p.presets[2].petUids == 1, "back is non-mutating")
for field, values in
	{
		heroId = { "berserker", "missing" },
		gearUids = { { Weapon = "g_starter_shd" }, { Weapon = "other" }, { Helmet = "hat" } },
		petUids = { { "other" }, { "p_starter_mimic", "p_starter_mimic" } },
		tier = { "Legendary", "unknown" },
		supplies = {
			{ "missing" },
			{ "red_flask", "red_flask" },
			{ "red_flask", "iron_dagger", "thorn_fang" },
			{ [2] = "thorn_fang" },
		},
		presetIndex = { 0, 3 },
	}
do
	for _, v in values do
		local bad = table.clone(d)
		bad[field] = v
		check(not Prep.validate(p, bad), "reject " .. field)
	end
end
for _, opt in Prep.options do
	d.supplies = { opt.id }
	if opt.stars > 0 then
		p.ownedHeroes.fighter.stars = opt.stars - 1
		check(not Prep.validate(p, d), "star lock " .. opt.id)
	end
	p.ownedHeroes.fighter.stars = opt.stars
	check(Prep.validate(p, d) and Prep.used(d.supplies) == opt.cost, "unlock " .. opt.id)
end
p.activePresetIndex = 2
p.ownedHeroes.fighter.stars = 9
p.unlockedBackpackTiers.Warrior = "Legendary"
for _, tier in Bags.getAllTierIds() do
	d.tier = tier
	d.supplies = { "red_flask", "quilted_jerkin", "fire_scroll", "iron_dagger", "venom_phial" }
	p.presets[2] = assert(Prep.validate(p, d))
	local kit = Loadout.build(p)
	check(
		kit.tier == tier
			and kit.unlockedTier == "Legendary"
			and #kit.pets == 0
			and #kit.gear == 1
			and kit.gear[1].slot == "Shield",
		"keep only equipped shield"
	)
	local occ = {}
	local preview = Prep.pack(kit, tier)
	check(#preview == 11, "all items")
	for i, item in preview do
		check(item.uid == "it_" .. i and (i <= 6 or item.actualPaidPrice == 0), "stable free extras")
		if not item.inHoldingTray then
			local shape = Items.get(item.configId).footprint
			check(Grid.canPlaceItem(occ, tier, shape, 0, item.gridCol, item.gridRow, nil), "layout")
			for _, cell in Grid.getOccupiedCells(shape, 0, item.gridCol, item.gridRow) do
				occ[Grid.toRowMajorIndex(cell.col, cell.row)] = item.uid
			end
		end
	end
end
print("[StagePrep.spec] ALL " .. n .. " CHECKS PASSED")
