--!strict
local Items = require("../src/Shared/Configs/ItemCatalog")
local Chapter = require("../src/Shared/Configs/Chapter1Config")
local Board = require("../src/Shared/Engine/BoardCompiler")
local Combat = require("../src/Shared/Engine/CombatSimulator")
local Log = require("../src/Shared/Engine/EventLogCodec")
local Grid = require("../src/Shared/Engine/GridMath")
local samples = require("./BuildTargets")
local serde = require("@lune/serde")
local fs = require("@lune/fs")
local stats = {
	maxHp = 1800,
	totalAtk = 120,
	initialBlock = 150,
	bonusCritChance = 0.08,
	bonusCritDmg = 0,
	dmgReduction = 0,
	additionalDmg = 0,
	finalDmgMult = 1,
}
local boss = Chapter.getRound(12)
local Trial = require("../simulator/Trial")
for _, s in samples do
	local items, occ = {}, {}
	s.cells = 0
	s.details = {}
	for _, p in s.layout do
		local c = Items.get(p[1])
		assert(Grid.canPlaceItem(occ, s.tier, c.footprint, p[4], p[2], p[3], nil), c.id)
		for _, pt in Grid.getOccupiedCells(c.footprint, p[4], p[2], p[3]) do
			occ[Grid.toRowMajorIndex(pt.col, pt.row)] = c.id
			s.cells += 1
		end
		table.insert(items, {
			uid = c.id,
			configId = c.id,
			gridCol = p[2],
			gridRow = p[3],
			rotation = p[4],
			actualPaidPrice = 0,
			isPermanentGear = false,
			inHoldingTray = false,
		})
		table.insert(s.details, c)
	end
	s.grid = {}
	for index, unlocked in require("../src/Shared/Configs/BackpackTiers").getTier(s.tier).mask do
		s.grid[index] = occ[index] or (if unlocked then "." else "-")
	end
	local function player()
		return Board.compile({
			id = s.name,
			isPlayer = true,
			items = items,
			configs = Items.ById,
			tierId = s.tier,
			stats = stats,
		})
	end
	local function enemy()
		return Board.compile({
			id = "Boss",
			isPlayer = false,
			isEnemyGrid = true,
			items = boss.enemyItems,
			stats = boss.stats,
			tierId = "Legendary",
			configs = Items.ById,
		})
	end
	local r = { direct = 0, proc = 0, poison = 0, ticks = 0, wins = 0, lost = 0, dummy = 0, early = 0 }
	for i = 1, 100 do
		local seed = Trial.seed(12344 + i, 12, 1, 0, 0, 3)
		local dummyStats = table.clone(stats)
		dummyStats.maxHp = 1000000
		dummyStats.initialBlock = 0
		local dummy = Board.compile({
			id = "Dummy",
			isPlayer = false,
			isEnemyGrid = true,
			items = {},
			stats = dummyStats,
			tierId = "Legendary",
			configs = Items.ById,
		})
		local probe =
			Combat.simulate(player(), dummy, { seed = seed, timeoutPolicy = "CompareHPPercent", recordLog = true })
		for _, e in Log.decode(assert(probe.replayBuffer, "missing probe")).events do
			if e.tick <= 200 and e.actorSide == 1 and e.eventType == Log.EventType.Damage then
				r.dummy += e.value
				if e.tick <= 100 then
					r.early += e.value
				end
			end
		end
		local out =
			Combat.simulate(player(), enemy(), { seed = seed, timeoutPolicy = boss.timeoutPolicy, recordLog = true })
		local events = Log.decode(assert(out.replayBuffer, "missing log")).events
		assert(events[#events].eventType == Log.EventType.BattleEnd, "incomplete log")
		for _, e in events do
			if e.actorSide == 1 and e.eventType == Log.EventType.Damage then
				if bit32.band(e.flags, 4) == 0 then
					r.direct += e.value
				elseif e.sourceSlot == 0 then
					r.poison += e.value
				else
					r.proc += e.value
				end
			end
		end
		r.ticks += out.result.endTick
		r.lost += boss.stats.maxHp - out.result.enemyHpRemaining
		if out.result.winner == "Player" then
			r.wins += 1
		end
	end
	s.results = r
	print(
		s.name,
		s.cells,
		r.wins,
		math.round((r.direct + r.proc + r.poison) * 20 / r.ticks),
		r.dummy / 1000,
		r.early / 100,
		r.ticks / 2000,
		r.lost / 100
	)
end
fs.writeFile(
	"reports/FullBuild.json",
	serde.encode("json", { boss = boss.stats, stats = stats, builds = samples }, true)
)
