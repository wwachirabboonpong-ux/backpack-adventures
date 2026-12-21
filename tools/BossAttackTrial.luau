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

local rows = { "profile,atk,build,wins_per_100,average_seconds,ended_by_3s,over_10s" }
local seeds = {}
for i = 1, 100 do
	seeds[i] = Trial.seed(12344 + i, 12, 1, 0, 0, 3)
end
for _, profileName in { "TestE", "StarterStats" } do
	local st = table.clone(stats)
	if profileName == "StarterStats" then
		st.maxHp = kit.maxHp
		st.totalAtk = kit.totalAtk
		st.initialBlock = kit.initialBlock
		st.bonusCritChance = kit.crit
	end
	for _, mult in { 2.35, 1.18, 1.1, 1, 0.9, 0.8 } do
		local bs = table.clone(boss.stats)
		-- Preserve the historical HP baseline when replaying this isolated attack trial.
		bs.maxHp = 6864
		bs.totalAtk = math.round(85 * (1 + 0.14 * 11) * mult)
		local sum, won, fast, long = 0, 0, 0, 0
		local scores = {}
		for j, s in samples do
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

			local ticks, wins, short, over = 0, 0, 0, 0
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

				local out = Combat.simulate(
					a,
					b,
					{ seed = seeds[i], timeoutPolicy = boss.timeoutPolicy, recordLog = false }
				).result
				ticks += out.endTick
				if out.winner == "Player" then
					wins += 1
				end
				if out.endTick <= 60 then
					short += 1
				end
				if out.endTick > 200 then
					over += 1
				end
			end
			sum += ticks
			won += wins
			fast += short
			long += over
			scores[j] = tostring(wins)
			table.insert(
				rows,
				string.format(
					"%s,%d,%s,%d,%.3f,%d,%d",
					profileName,
					bs.totalAtk,
					s.name,
					wins,
					ticks / 2000,
					short,
					over
				)
			)
		end
		print(profileName, bs.totalAtk, won, math.round(sum / 180) / 100, fast, long, table.concat(scores, "/"))
	end
end
fs.writeFile("reports/BossAttackTrial.csv", table.concat(rows, "\n") .. "\n")
