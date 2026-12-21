--!strict
local Items = require("../src/Shared/Configs/ItemCatalog")
local Chapter = require("../src/Shared/Configs/Chapter1Config")
local Board = require("../src/Shared/Engine/BoardCompiler")
local Combat = require("../src/Shared/Engine/CombatSimulator")
local Grid = require("../src/Shared/Engine/GridMath")
local samples = require("./BuildTargets")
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
