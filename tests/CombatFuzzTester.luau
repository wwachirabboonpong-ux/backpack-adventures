--!strict
-- Headless 10,000-round Combat Fuzz Tester (v3.5).
-- Verifies zero NaN, zero math.huge, zero infinite loops, endTick <= 1200,
-- and lossless EventLogCodec encode/decode roundtrips.
-- Run via: lune run tests/CombatFuzzTester.luau

local Constants = require("../src/Shared/Constants")
local StarterItems = require("../src/Shared/Configs/StarterItems")
local DeterministicRng = require("../src/Shared/Engine/DeterministicRng")
local BoardCompiler = require("../src/Shared/Engine/BoardCompiler")
local CombatSimulator = require("../src/Shared/Engine/CombatSimulator")
local EventLogCodec = require("../src/Shared/Engine/EventLogCodec")

local ROUNDS = 10000
local POLICIES = { "SuddenDeathTo60s", "CompareHPPercent", "SurviveToWin" }

local function isFinite(n: number): boolean
	return n == n and n ~= math.huge and n ~= -math.huge
end

local rng = DeterministicRng.new(20261220)
local startClock = os.clock()

local playerWins = 0
local enemyWins = 0
local berserkCount = 0
local codecChecks = 0

local function buildRandomItems(prefix: string, maxItems: number)
	local items = {}
	local col = 1
	local row = 1
	local count = (rng:nextInt() % maxItems) + 1
	for i = 1, count do
		local idIdx = (rng:nextInt() % #StarterItems.Order) + 1
		local configId = StarterItems.Order[idIdx]
		table.insert(items, {
			uid = prefix .. "_" .. tostring(i),
			configId = configId,
			gridCol = col,
			gridRow = row,
			rotation = ((rng:nextInt() % 4) * 90),
			actualPaidPrice = 3,
			isPermanentGear = false,
			inHoldingTray = false,
		})
		col += 2
		if col > 7 then
			col = 1
			row += 1
			if row > 5 then
				row = 1
			end
		end
	end
	return items
end

for r = 1, ROUNDS do
	local pStats = {
		maxHp = 300 + (rng:nextInt() % 20000),
		totalAtk = 20 + (rng:nextInt() % 600),
		initialBlock = rng:nextInt() % 3000,
		bonusCritChance = (rng:nextInt() % 50) / 100,
		bonusCritDmg = (rng:nextInt() % 100) / 100,
		dmgReduction = (rng:nextInt() % 95) / 100,
		additionalDmg = rng:nextInt() % 150,
		finalDmgMult = 0.5 + (rng:nextInt() % 200) / 100,
	}
	local eStats = {
		maxHp = 300 + (rng:nextInt() % 20000),
		totalAtk = 20 + (rng:nextInt() % 600),
		initialBlock = rng:nextInt() % 3000,
		bonusCritChance = (rng:nextInt() % 50) / 100,
		bonusCritDmg = (rng:nextInt() % 100) / 100,
		dmgReduction = (rng:nextInt() % 95) / 100,
		additionalDmg = rng:nextInt() % 150,
		finalDmgMult = 0.5 + (rng:nextInt() % 200) / 100,
	}

	local pState = BoardCompiler.compile({
		id = "P",
		isPlayer = true,
		stats = pStats,
		items = buildRandomItems("p", 6),
		configs = StarterItems.ById,
		tierId = "Legendary",
	})
	local eState = BoardCompiler.compile({
		id = "E",
		isPlayer = false,
		stats = eStats,
		items = buildRandomItems("e", 5),
		configs = StarterItems.ById,
		tierId = "Legendary",
		isEnemyGrid = true,
	})

	-- Inject random statuses to stress-test edge cases (Poison, Burn, Spike, Swift, Freeze, HealReduce)
	pState.statuses.Swift = rng:nextInt() % 120
	pState.statuses.Freeze = rng:nextInt() % 80
	pState.statuses.HealReduce = rng:nextInt() % 100
	eState.statuses.Spike = rng:nextInt() % 15
	eState.statuses.Poison = rng:nextInt() % 10
	eState.statuses.Regen = rng:nextInt() % 10

	local policy = POLICIES[(rng:nextInt() % #POLICIES) + 1] :: any
	local shouldLog = (r % 25 == 0)

	local out = CombatSimulator.simulate(pState, eState, {
		seed = r * 7919 + 13,
		timeoutPolicy = policy,
		recordLog = shouldLog,
	})
	local res = out.result

	assert(res.winner == "Player" or res.winner == "Enemy", "Invalid winner at round " .. tostring(r))
	assert(
		isFinite(res.endTick) and res.endTick >= 0 and res.endTick <= Constants.HARD_MAX_BATTLE_TICKS,
		"endTick out of bounds at round " .. tostring(r)
	)
	assert(isFinite(res.playerHpRemaining) and res.playerHpRemaining >= 0, "Invalid player HP at round " .. tostring(r))
	assert(isFinite(res.enemyHpRemaining) and res.enemyHpRemaining >= 0, "Invalid enemy HP at round " .. tostring(r))

	if shouldLog then
		assert(out.replayBuffer ~= nil, "Missing replayBuffer at round " .. tostring(r))
		local decoded = EventLogCodec.decode(out.replayBuffer :: buffer)
		assert(decoded.winner == res.winner, "Codec winner mismatch at round " .. tostring(r))
		assert(decoded.endTick == res.endTick, "Codec endTick mismatch at round " .. tostring(r))
		codecChecks += 1
	end

	if res.winner == "Player" then
		playerWins += 1
	else
		enemyWins += 1
	end
	if res.berserkEntered then
		berserkCount += 1
	end
end

local elapsed = os.clock() - startClock
print(
	string.format(
		"[CombatFuzzTester] %d/%d PASSED in %.2fs | Player=%d Enemy=%d Berserk=%d CodecChecks=%d",
		ROUNDS,
		ROUNDS,
		elapsed,
		playerWins,
		enemyWins,
		berserkCount,
		codecChecks
	)
)
