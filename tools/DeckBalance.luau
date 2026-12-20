--!strict
local Items = require("../src/Shared/Configs/ItemCatalog")
local Chapter = require("../src/Shared/Configs/Chapter1Config")
local Board = require("../src/Shared/Engine/BoardCompiler")
local Combat = require("../src/Shared/Engine/CombatSimulator")
local Grid = require("../src/Shared/Engine/GridMath")
-- One legal fixture per sample, favoring active spells and connected sockets.
-- These are diagnostic matchups, not production mode win rates.
local samples: any = {
	{
		name = "Hollow-O Juggernaut Spike",
		price = 42,
		layout = {
			{ "juggernaut_plate", 1, 3, 90 },
			{ "spiral_lance", 4, 3, 270 },
			{ "sovereign_seal", 4, 4, 180 },
			{ "spiked_targe", 4, 1, 90 },
			{ "purify_locket", 5, 2, 90 },
			{ "thorn_fang", 6, 4, 0 },
		},
		tier = "Rare",
	},
	{
		name = "Colossus Titan Wall",
		price = 48,
		layout = {
			{ "iron_colossus", 4, 4, 90 },
			{ "runic_excalibur", 5, 1, 0 },
			{ "phantom_rapier", 1, 1, 180 },
			{ "warlord_banner", 2, 2, 270 },
			{ "chrono_prism", 7, 1, 90 },
			{ "purify_locket", 5, 2, 0 },
		},
		tier = "Legendary",
	},
	{
		name = "Crimson Bloodforge Bruiser",
		price = 42,
		layout = {
			{ "molten_warhammer", 1, 3, 270 },
			{ "executioner_axe", 4, 2, 270 },
			{ "sunfire_core", 4, 4, 0 },
			{ "purify_locket", 6, 4, 0 },
			{ "crimson_dirk", 4, 6, 0 },
			{ "blood_chalice", 5, 1, 180 },
		},
		tier = "Rare",
	},
	{
		name = "Viper Sanctum Ambush",
		price = 39,
		layout = {
			{ "viper_sanctum", 6, 3, 270 },
			{ "plaguefrost_bow", 1, 2, 180 },
			{ "cobra_fangs", 3, 4, 270 },
			{ "purify_locket", 7, 2, 270 },
			{ "viper_stiletto", 7, 4, 180 },
		},
		tier = "Rare",
	},
	{
		name = "Gale Starshot Sniper",
		price = 41,
		layout = {
			{ "gale_longbow", 1, 2, 270 },
			{ "sovereign_seal", 3, 4, 0 },
			{ "starshot_bow", 5, 3, 90 },
			{ "chrono_prism", 4, 1, 90 },
			{ "frostbite_quiver", 1, 2, 0 },
		},
		tier = "Rare",
	},
	{
		name = "Solar Phantom Evasion",
		price = 52,
		layout = {
			{ "solar_arbalest", 5, 1, 0 },
			{ "arcane_ring_frame", 2, 3, 0 },
			{ "phantom_shroud", 5, 4, 180 },
			{ "blazing_quiver", 7, 2, 0 },
			{ "purify_locket", 7, 5, 0 },
			{ "viper_stiletto", 1, 1, 0 },
		},
		tier = "Legendary",
	},
	{
		name = "Singularity Cataclysm",
		price = 60,
		layout = {
			{ "archmage_staff", 3, 3, 180 },
			{ "cataclysm_orb", 5, 1, 90 },
			{ "inferno_codex", 6, 4, 270 },
			{ "chrono_prism", 1, 1, 90 },
			{ "purify_locket", 4, 6, 90 },
			{ "leyline_conduit", 5, 4, 90 },
		},
		tier = "Legendary",
	},
	{
		name = "Grand Arcane Sanctum",
		price = 45,
		layout = {
			{ "sanctum_sigil", 1, 3, 90 },
			{ "permafrost_rod", 3, 2, 90 },
			{ "astral_nova", 4, 3, 90 },
			{ "frost_orb", 4, 1, 0 },
			{ "leyline_conduit", 4, 3, 90 },
		},
		tier = "Rare",
	},
	{
		name = "Pyromancer Meteor Wall",
		price = 41,
		layout = {
			{ "pyromancer_rod", 4, 1, 0 },
			{ "meteor_spell", 5, 2, 90 },
			{ "blizzard_spell", 1, 2, 270 },
			{ "arch_vestments", 5, 4, 270 },
			{ "sunfire_core", 2, 4, 90 },
		},
		tier = "Rare",
	},
}
local stats = {
	maxHp = 4500,
	totalAtk = 225,
	initialBlock = 150,
	bonusCritChance = 0.08,
	bonusCritDmg = 0,
	dmgReduction = 0,
	additionalDmg = 0,
	finalDmgMult = 1,
}
for _, s in samples do
	s.items = {}
	local occ = {}
	for _, p in s.layout do
		local cfg = Items.get(p[1])
		assert(Grid.canPlaceItem(occ, s.tier, cfg.footprint, p[4], p[2], p[3], nil), cfg.id)
		for _, cell in Grid.getOccupiedCells(cfg.footprint, p[4], p[2], p[3]) do
			occ[Grid.toRowMajorIndex(cell.col, cell.row)] = cfg.id
		end
		table.insert(s.items, {
			uid = cfg.id,
			configId = cfg.id,
			gridCol = p[2],
			gridRow = p[3],
			rotation = p[4],
			actualPaidPrice = 0,
			isPermanentGear = false,
			inHoldingTray = false,
		})
	end
end
local function actor(s: any, player: boolean)
	return Board.compile({
		id = s.name,
		isPlayer = player,
		items = s.items,
		configs = Items.ById,
		tierId = s.tier,
		stats = stats,
	})
end
local boss = Chapter.getRound(12)
print("Build | base gold | wins | duels | boss wins | boss fights")
for _, a in samples do
	local wins, total, bossWins = 0, 0, 0
	for seed = 1, 50 do
		for _, b in samples do
			if a ~= b then
				local out = Combat.simulate(
					actor(a, true),
					actor(b, false),
					{ seed = seed, timeoutPolicy = "CompareHPPercent", recordLog = false }
				)
				if out.result.winner == "Player" then
					wins += 1
				end
				total += 1
			end
		end
		local target = Board.compile({
			id = "Boss",
			isPlayer = false,
			isEnemyGrid = true,
			items = boss.enemyItems,
			stats = boss.stats,
			tierId = "Legendary",
			configs = Items.ById,
		})
		local out = Combat.simulate(
			actor(a, true),
			target,
			{ seed = seed, timeoutPolicy = boss.timeoutPolicy, recordLog = false }
		)
		if out.result.winner == "Player" then
			bossWins += 1
		end
	end
	print(a.name, a.price, wins, total, bossWins, 50)
end
