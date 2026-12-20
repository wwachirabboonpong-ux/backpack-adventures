--!strict
local Items = require("../Configs/ItemCatalog")
local Grid = require("./GridMath")
local Schema = require("../Types/ItemSchema")
local migration = {}
local legacy: { [string]: string } = {
	wooden_sword = "training_blade",
	whetstone = "iron_whetstone",
	apprentice_staff = "training_staff",
	energy_bolt = "arcane_bolt",
	buckler = "oak_buckler",
	hunter_bow = "short_bow",
	quiver = "leather_quiver",
	swift_gem = "quick_crystal",
	battle_axe = "war_cleaver",
	thorns_armor = "spiked_hauberk",
	club = "heavy_club",
	iron_fang = "thorn_fang",
	venom_vial = "venom_phial",
	leather_vest = "quilted_jerkin",
	health_potion = "red_flask",
	frost_shard = "frost_arrow",
	steel_dagger = "iron_dagger",
	spiked_club = "spiked_maul",
	tempered_blade = "tempered_longsword",
	flame_staff = "flame_scepter",
	spiked_buckler = "spiked_targe",
	frost_bow = "frost_longbow",
	venom_dagger = "viper_stiletto",
	vampiric_axe = "blood_cleaver",
	plated_vest = "plated_cuirass",
	chrono_gem = "chrono_prism",
	runed_thorns = "juggernaut_plate",
}
function migration.id(id: string): string
	return legacy[id] or id
end
-- Preserve UIDs, prices and rotations. Larger shapes that no longer fit go to storage.
function migration.restore(items: { Schema.ItemInstance }, tier: Schema.BackpackTierId)
	local occ: { [number]: string } = {}
	local stored = 0
	for _, item in items do
		item.configId = migration.id(item.configId)
		local cfg = Items.get(item.configId)
		if item.inHoldingTray then
			stored += 1
		elseif Grid.canPlaceItem(occ, tier, cfg.footprint, item.rotation, item.gridCol, item.gridRow, nil) then
			for _, cell in Grid.getOccupiedCells(cfg.footprint, item.rotation, item.gridCol, item.gridRow) do
				occ[Grid.toRowMajorIndex(cell.col, cell.row)] = item.uid
			end
		else
			item.gridCol = 0
			item.gridRow = 0
			item.inHoldingTray = true
			item.storageX = 4 + (stored % 2) * 25
			item.storageY = 6 + (stored % 4) * 35
			stored += 1
		end
	end
end
return table.freeze(migration)
