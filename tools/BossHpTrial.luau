--!strict
local Items = require("../src/Shared/Configs/ItemCatalog")
local Chapter = require("../src/Shared/Configs/Chapter1Config")
local Board = require("../src/Shared/Engine/BoardCompiler")
local Combat = require("../src/Shared/Engine/CombatSimulator")
local samples = require("./BuildTargets")
local Trial = require("../simulator/Trial")
local fs = require("@lune/fs")
local boss = Chapter.getRound(12)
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
local P = require("../src/Shared/Engine/ProfileMigrations")
local L = require("../src/Shared/Engine/CombatLoadout")
local profile = P.createDefaultProfile(0)
local kit = L.build(profile)

local rows = { "profile,hp,atk,build,wins_per_100,average_seconds,win_seconds,loss_seconds,in_25_30,under_25,over_30" }
local function counter()
	return { ticks = 0, wins = 0, count = 0, winTicks = 0, early = 0, late = 0 }
end
local function summary(c: any)
	local loss = c.count - c.wins
	return string.format(
		"%d,%.3f,%s,%s,%d,%d,%d",
		c.wins,
		c.ticks / (20 * c.count),
		if c.wins > 0 then string.format("%.2f", c.winTicks / (20 * c.wins)) else "",
		if loss > 0 then string.format("%.2f", (c.ticks - c.winTicks) / (20 * loss)) else "",
		c.count - c.early - c.late,
		c.early,
		c.late
	)
end
local seeds = {}
for i = 1, 100 do
	seeds[i] = Trial.seed(12344 + i, 12, 1, 0, 0, 3)
end
local function run(profileName: string, st: any, hp: number, atk: number)
	local bs = table.clone(boss.stats)
	bs.maxHp = hp
	bs.totalAtk = atk
	local total = counter()
	for _, s in samples do
		local items = {}
		for _, p in s.layout do
			table.insert(items, {
				uid = p[1],
				configId = p[1],
				gridCol = p[2],
				gridRow = p[3],
				rotation = p[4],
				actualPaidPrice = 0,
				isPermanentGear = false,
				inHoldingTray = false,
			})
		end

		local unit = counter()
		for i = 1, 100 do
			local a = Board.compile({
				id = s.name,
				isPlayer = true,
				items = items,
				configs = Items.ById,
				tierId = s.tier,
				stats = st,
			})
			local b = Board.compile({
				id = "Boss",
				isPlayer = false,
				isEnemyGrid = true,
				items = boss.enemyItems,
				stats = bs,
				tierId = "Legendary",
				configs = Items.ById,
			})

			local out =
				Combat.simulate(a, b, { seed = seeds[i], timeoutPolicy = boss.timeoutPolicy, recordLog = false }).result
			for _, c in { unit, total } do
				c.count += 1
				c.ticks += out.endTick
				if out.winner == "Player" then
					c.wins += 1
					c.winTicks += out.endTick
				end
				if out.endTick < 500 then
					c.early += 1
				elseif out.endTick > 600 then
					c.late += 1
				end
			end
		end
		table.insert(rows, table.concat({ profileName, hp, atk, s.name, summary(unit) }, ","))
	end
	print(profileName, hp, atk, summary(total))
end
local starter = table.clone(stats)
starter.maxHp = kit.maxHp
starter.totalAtk = kit.totalAtk
starter.initialBlock = kit.initialBlock
starter.bonusCritChance = kit.crit
for _, hp in { 6864, 10000, 15000, 20000, 25000, 30000, 40000, 60000 } do
	run("TestE", stats, hp, 216)
end
for _, atk in { 150, 135, 120, 90, 70, 55 } do
	for _, hp in { 20000, 25000, 30000 } do
		run("TestE", stats, hp, atk)
	end
end
run("StarterStats", starter, 6864, 216)
for _, atk in { 216, 135, 120 } do
	for _, hp in { 20000, 25000, 30000 } do
		run("StarterStats", starter, hp, atk)
	end
end
fs.writeFile("reports/BossHpTrial.csv", table.concat(rows, "\n") .. "\n")
