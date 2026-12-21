--!strict
-- Headless unit test for CombatSimulator, BoardCompiler, and EventLogCodec (v3.5).
-- Run via: lune run tests/CombatSimulator.spec.luau

local function loadShared()
	if typeof(game) == "Instance" then
		local ReplicatedStorage = game:GetService("ReplicatedStorage")
		local Shared = ReplicatedStorage:WaitForChild("Shared")
		return {
			Constants = require(Shared.Constants),
			StarterItems = require(Shared.Configs.StarterItems),
			BoardCompiler = require(Shared.Engine.BoardCompiler),
			CombatSimulator = require(Shared.Engine.CombatSimulator),
			EventLogCodec = require(Shared.Engine.EventLogCodec),
		}
	end
	return {
		Constants = require("../src/Shared/Constants"),
		StarterItems = require("../src/Shared/Configs/StarterItems"),
		BoardCompiler = require("../src/Shared/Engine/BoardCompiler"),
		CombatSimulator = require("../src/Shared/Engine/CombatSimulator"),
		EventLogCodec = require("../src/Shared/Engine/EventLogCodec"),
	}
end

local Shared = loadShared()
local Constants = Shared.Constants
local StarterItems = Shared.StarterItems
local BoardCompiler = Shared.BoardCompiler
local CombatSimulator = Shared.CombatSimulator
local EventLogCodec = Shared.EventLogCodec

local passed = 0
local function check(condition: boolean, message: string)
	assert(condition, "FAIL: " .. message)
	passed += 1
end

local function makeBaseStats(maxHp: number, totalAtk: number, initialBlock: number)
	return {
		maxHp = maxHp,
		totalAtk = totalAtk,
		initialBlock = initialBlock,
		bonusCritChance = 0,
		bonusCritDmg = 0,
		dmgReduction = 0,
		additionalDmg = 0,
		finalDmgMult = 1,
	}
end

local function makeStandardItems()
	return {
		{
			uid = "p1",
			configId = "training_blade",
			gridCol = 3,
			gridRow = 2,
			rotation = 0,
			actualPaidPrice = 3,
			isPermanentGear = false,
			inHoldingTray = false,
		},
		{
			uid = "p2",
			configId = "oak_buckler",
			gridCol = 2,
			gridRow = 2,
			rotation = 0,
			actualPaidPrice = 3,
			isPermanentGear = false,
			inHoldingTray = false,
		},
		{
			uid = "p3",
			configId = "iron_whetstone",
			gridCol = 3,
			gridRow = 4,
			rotation = 0,
			actualPaidPrice = 2,
			isPermanentGear = false,
			inHoldingTray = false,
		},
		{
			uid = "p4",
			configId = "spiked_hauberk",
			gridCol = 4,
			gridRow = 4,
			rotation = 0,
			actualPaidPrice = 5,
			isPermanentGear = false,
			inHoldingTray = false,
		},
		{
			uid = "p5",
			configId = "quick_crystal",
			gridCol = 5,
			gridRow = 3,
			rotation = 0,
			actualPaidPrice = 5,
			isPermanentGear = false,
			inHoldingTray = false,
		},
	}
end

-- 1. Determinism: same seed must produce byte-for-byte identical replay buffers
local pA = BoardCompiler.compile({
	id = "P",
	isPlayer = true,
	stats = makeBaseStats(2000, 140, 150),
	items = makeStandardItems(),
	configs = StarterItems.ById,
	tierId = "Base",
})
local eA = BoardCompiler.compile({
	id = "E",
	isPlayer = false,
	stats = makeBaseStats(2000, 130, 120),
	items = makeStandardItems(),
	configs = StarterItems.ById,
	tierId = "Legendary",
	isEnemyGrid = true,
})
local outA = CombatSimulator.simulate(pA, eA, { seed = 123456, timeoutPolicy = "SuddenDeathTo60s", recordLog = true })

local pB = BoardCompiler.compile({
	id = "P",
	isPlayer = true,
	stats = makeBaseStats(2000, 140, 150),
	items = makeStandardItems(),
	configs = StarterItems.ById,
	tierId = "Base",
})
local eB = BoardCompiler.compile({
	id = "E",
	isPlayer = false,
	stats = makeBaseStats(2000, 130, 120),
	items = makeStandardItems(),
	configs = StarterItems.ById,
	tierId = "Legendary",
	isEnemyGrid = true,
})
local outB = CombatSimulator.simulate(pB, eB, { seed = 123456, timeoutPolicy = "SuddenDeathTo60s", recordLog = true })

check(outA.result.winner == outB.result.winner, "Determinism: winner must match")
check(outA.result.endTick == outB.result.endTick, "Determinism: endTick must match")
check(outA.replayBuffer ~= nil and outB.replayBuffer ~= nil, "Replay buffers must exist")
check(
	buffer.len(outA.replayBuffer :: buffer) == buffer.len(outB.replayBuffer :: buffer),
	"Determinism: buffer byte length must match"
)
check(
	buffer.tostring(outA.replayBuffer :: buffer) == buffer.tostring(outB.replayBuffer :: buffer),
	"Determinism: buffer bytes must be identical"
)

-- 2. Patch 1.34.0 Damage Order: (Base * Mod * Crit + AdditionalDMG) * FinalDmgMult
local dmg134 = CombatSimulator.computePatch134Damage(100, 1.0, 0.2, 2.0, 50, 1.5, 1.0, 0)
-- Expected: (100 * 1.0 * 1.2 * 2.0 + 50) * 1.5 = (240 + 50) * 1.5 = 435
check(dmg134 == 435, "Patch 1.34.0 damage order must yield 435, got " .. tostring(dmg134))

-- DR floor at 25% (even if dmgReduction is 0.95)
local dmgDrFloor = CombatSimulator.computePatch134Damage(100, 1.0, 0, 1.0, 0, 1.0, 1.0, 0.95)
check(dmgDrFloor == 25, "DR floor must clamp damage at 25% (25), got " .. tostring(dmgDrFloor))

-- 3. Berserk multiplier at Tick 400 (immediate 1.15x) & Tick 440 (1.30x)
check(math.abs(CombatSimulator.getBerserkMultiplier(399) - 1.0) < 0.0001, "Tick 399 must not be Berserk")
check(math.abs(CombatSimulator.getBerserkMultiplier(400) - 1.15) < 0.0001, "Tick 400 must be 1.15x Berserk")
check(math.abs(CombatSimulator.getBerserkMultiplier(440) - 1.30) < 0.0001, "Tick 440 must be 1.30x Berserk")

-- 4. Long fight enters Berserk at Tick 400 and triggers Poison x2 & dynamic buffer growth (>1024 bytes)
local pTank = BoardCompiler.compile({
	id = "TankP",
	isPlayer = true,
	stats = makeBaseStats(50000, 80, 10000),
	items = {
		{
			uid = "st1",
			configId = "training_staff",
			gridCol = 3,
			gridRow = 2,
			rotation = 0,
			actualPaidPrice = 4,
			isPermanentGear = false,
			inHoldingTray = false,
		},
	},
	configs = StarterItems.ById,
	tierId = "Base",
})
local eTank = BoardCompiler.compile({
	id = "TankE",
	isPlayer = false,
	stats = makeBaseStats(50000, 80, 10000),
	items = {
		{
			uid = "st2",
			configId = "training_blade",
			gridCol = 3,
			gridRow = 2,
			rotation = 0,
			actualPaidPrice = 3,
			isPermanentGear = false,
			inHoldingTray = false,
		},
	},
	configs = StarterItems.ById,
	tierId = "Legendary",
	isEnemyGrid = true,
})
local tankOut =
	CombatSimulator.simulate(pTank, eTank, { seed = 999, timeoutPolicy = "SuddenDeathTo60s", recordLog = true })
check(tankOut.result.berserkEntered == true, "Long fight must enter Berserk at Tick 400")
check(
	tankOut.replayBuffer ~= nil and buffer.len(tankOut.replayBuffer :: buffer) > 1024,
	"Dynamic buffer must grow beyond 1024 bytes"
)

local decodedTank = EventLogCodec.decode(tankOut.replayBuffer :: buffer)
check(decodedTank.berserkEntered == true, "Decoded replay must preserve berserkEntered")
check(decodedTank.endTick == tankOut.result.endTick, "Decoded endTick must match result")
check(decodedTank.winner == tankOut.result.winner, "Decoded winner must match result")
check(#decodedTank.events > 40, "Decoded replay must contain recorded events")

-- 5. Patch 1.39.0 Lethal DMG Priority Order (Hero -> Pet -> Row-Major 1..48), fires once per lethal event
local pLethal = BoardCompiler.compile({
	id = "LethalP",
	isPlayer = true,
	stats = makeBaseStats(100, 50, 0),
	items = {
		{
			uid = "s1",
			configId = "training_blade",
			gridCol = 3,
			gridRow = 2,
			rotation = 0,
			actualPaidPrice = 3,
			isPermanentGear = false,
			inHoldingTray = false,
		},
	},
	configs = StarterItems.ById,
	tierId = "Base",
	lethalEffects = {
		{ source = "Item", rowMajorIndex = 10, restoreHpPct = 0.5, grantInvincibleTicks = 20, used = false },
		{ source = "Hero", rowMajorIndex = 0, restoreHpPct = 0.4, grantInvincibleTicks = 40, used = false },
		{ source = "Pet", rowMajorIndex = 0, restoreHpPct = 0.3, grantInvincibleTicks = 20, used = false },
	},
})
check(pLethal.lethalEffects[1].source == "Hero", "Lethal priority #1 must be Hero")
check(pLethal.lethalEffects[2].source == "Pet", "Lethal priority #2 must be Pet")
check(pLethal.lethalEffects[3].source == "Item", "Lethal priority #3 must be Item")

local eBurst = BoardCompiler.compile({
	id = "BurstE",
	isPlayer = false,
	stats = makeBaseStats(5000, 900, 0),
	items = {
		{
			uid = "ax1",
			configId = "war_cleaver",
			gridCol = 1,
			gridRow = 1,
			rotation = 0,
			actualPaidPrice = 6,
			isPermanentGear = false,
			inHoldingTray = false,
		},
	},
	configs = StarterItems.ById,
	tierId = "Legendary",
	isEnemyGrid = true,
})
local lethalOut =
	CombatSimulator.simulate(pLethal, eBurst, { seed = 42, timeoutPolicy = "CompareHPPercent", recordLog = true })
check(pLethal.lethalTriggered == true, "Lethal save must trigger before KO")
local decodedLethal = EventLogCodec.decode(lethalOut.replayBuffer :: buffer)
local firstSaveSlot: number? = nil
for i = 1, #decodedLethal.events do
	if decodedLethal.events[i].eventType == EventLogCodec.EventType.LethalSave then
		firstSaveSlot = decodedLethal.events[i].sourceSlot
		break
	end
end
check(firstSaveSlot == 0, "First lethal save must be Hero (rowMajorIndex 0), got " .. tostring(firstSaveSlot))

-- 6. Spike cap: <= 5 procs per 40-tick bucket (no infinite reflect)
local pFast = BoardCompiler.compile({
	id = "FastP",
	isPlayer = true,
	stats = makeBaseStats(10000, 50, 0),
	items = {
		{
			uid = "f1",
			configId = "training_blade",
			gridCol = 2,
			gridRow = 2,
			rotation = 0,
			actualPaidPrice = 3,
			isPermanentGear = false,
			inHoldingTray = false,
		},
		{
			uid = "f2",
			configId = "short_bow",
			gridCol = 4,
			gridRow = 2,
			rotation = 0,
			actualPaidPrice = 5,
			isPermanentGear = false,
			inHoldingTray = false,
		},
		{
			uid = "f3",
			configId = "war_cleaver",
			gridCol = 1,
			gridRow = 1,
			rotation = 0,
			actualPaidPrice = 6,
			isPermanentGear = false,
			inHoldingTray = false,
		},
	},
	configs = StarterItems.ById,
	tierId = "Legendary",
})
pFast.statuses.Swift = 400
local eSpike = BoardCompiler.compile({
	id = "SpikeE",
	isPlayer = false,
	stats = makeBaseStats(10000, 50, 0),
	items = {},
	configs = StarterItems.ById,
	tierId = "Legendary",
	isEnemyGrid = true,
})
eSpike.statuses.Spike = 10
local spikeOut =
	CombatSimulator.simulate(pFast, eSpike, { seed = 777, timeoutPolicy = "CompareHPPercent", recordLog = true })
check(spikeOut.result.endTick <= Constants.ROUND_TIMER_TICKS, "CompareHPPercent must cap at 600 ticks")
local decSpike = EventLogCodec.decode(spikeOut.replayBuffer :: buffer)
local spikeCountsByBucket: { [number]: number } = {}
for i = 1, #decSpike.events do
	local ev = decSpike.events[i]
	if ev.eventType == EventLogCodec.EventType.Damage and ev.actorSide == 2 and bit32.band(ev.flags, 4) ~= 0 then
		local bucket = math.floor(ev.tick / Constants.PERIODIC_BUCKET_TICKS)
		spikeCountsByBucket[bucket] = (spikeCountsByBucket[bucket] or 0) + 1
	end
end
for bucket, count in spikeCountsByBucket do
	check(
		count <= Constants.SPIKE_MAX_PROCS_PER_BUCKET,
		"Spike bucket " .. tostring(bucket) .. " exceeded 5 procs: " .. tostring(count)
	)
end

-- 7. TimeoutPolicy: SurviveToWin
local pSurv = BoardCompiler.compile({
	id = "S",
	isPlayer = true,
	stats = makeBaseStats(50000, 10, 5000),
	items = {},
	configs = StarterItems.ById,
	tierId = "Base",
})
local eSurv = BoardCompiler.compile({
	id = "SE",
	isPlayer = false,
	stats = makeBaseStats(50000, 10, 5000),
	items = {},
	configs = StarterItems.ById,
	tierId = "Legendary",
	isEnemyGrid = true,
})
local survOut = CombatSimulator.simulate(pSurv, eSurv, { seed = 1, timeoutPolicy = "SurviveToWin", recordLog = false })
check(
	survOut.result.winner == "Player" and survOut.result.endReason == "SurviveToWin" and survOut.result.endTick == 600,
	"SurviveToWin must win at tick 600"
)

-- Adventure counts a KO on tick 700, but a surviving enemy always wins.
local function deadline(trigger: number?, enemyHp: number)
	local player = BoardCompiler.compile({
		id = "P",
		isPlayer = true,
		stats = makeBaseStats(2000, 140, 0),
		items = if trigger then { makeStandardItems()[1] } else {},
		configs = StarterItems.ById,
		tierId = "Base",
	})
	if trigger then
		local attack = player.items[1]
		attack.mode = "TimedOnce"
		attack.triggerTick = trigger
		attack.damageCoeff = 10
		attack.alwaysHits = true
	end
	local enemy = BoardCompiler.compile({
		id = "E",
		isPlayer = false,
		stats = makeBaseStats(2000, 10, 0),
		items = {},
		configs = StarterItems.ById,
		tierId = "Legendary",
		isEnemyGrid = true,
	})
	enemy.hp = enemyHp
	local out = CombatSimulator.simulate(player, enemy, { seed = 42, timeoutPolicy = "DefeatAt35s", recordLog = true })
	local replay = EventLogCodec.decode(out.replayBuffer :: buffer)
	check(
		replay.endTick == 700 and replay.endReason == out.result.endReason and replay.winner == out.result.winner,
		"35s replay roundtrip"
	)
	return out.result
end
local idle = deadline(nil, 2000)
check(idle.winner == "Enemy" and idle.endReason == "TimeoutLoss", "Idle player loses at 35s")
check(deadline(701, 1).winner == "Enemy", "No overtime or HP comparison at 35s")
check(deadline(700, 1).winner == "Player", "A last-tick KO still wins")

print(string.format("[CombatSimulator.spec] ALL %d CHECKS PASSED", passed))
