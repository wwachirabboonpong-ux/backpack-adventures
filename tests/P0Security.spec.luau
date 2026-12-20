--!strict
-- Headless Lune regression suite for Wave 1 (all 6 P0 Audit Blockers from MASTER_PLAN_V3_5_AUDIT_TH.md).

local HandoffSecurity = require("../src/Shared/Engine/HandoffSecurity")
local AssetRegistry = require("../src/Shared/Configs/AssetRegistry")
local Phase5Catalog = require("../src/Shared/Configs/Phase5Catalog")
local ProfileMigrations = require("../src/Shared/Engine/ProfileMigrations")
local StaminaMath = require("../src/Shared/Engine/StaminaMath")
local BoardCompiler = require("../src/Shared/Engine/BoardCompiler")
local CombatSimulator = require("../src/Shared/Engine/CombatSimulator")
local ItemCatalog = require("../src/Shared/Configs/ItemCatalog")
local Chapter1Config = require("../src/Shared/Configs/Chapter1Config")

local passed = 0
local failed = 0

local function expect(cond: boolean, label: string)
	if cond then
		passed += 1
	else
		failed += 1
		warn("FAIL: " .. label)
	end
end

-- P0 #1: Bridge mode MUST never mock outside Studio when SUBPLACE_ID == 0
expect(HandoffSecurity.resolveBridgeMode(true, 0) == "Mock", "Studio with 0 placeId uses Mock")
expect(HandoffSecurity.resolveBridgeMode(true, 123456) == "Mock", "Studio with placeId still uses Mock")
expect(HandoffSecurity.resolveBridgeMode(false, 0) == "Blocked", "Live server with 0 placeId MUST be Blocked")
expect(HandoffSecurity.resolveBridgeMode(false, 987654) == "Live", "Live server with valid placeId uses Live")

-- P0 #1b: Practice run yields 0 currency rewards; Victory scales properly
local pracRew = HandoffSecurity.computeRunRewards("Victory", 12, true, 100)
expect(pracRew.coins == 0 and pracRew.gems == 0 and pracRew.enhanceStones == 0, "Practice run grants 0 currencies")
expect(pracRew.gemsSpent == 100 and pracRew.bestRound == 12, "Practice run still tracks gemsSpent & bestRound")

local vicRew = HandoffSecurity.computeRunRewards("Victory", 12, false, 0)
expect(vicRew.coins == 900 and vicRew.gems == 45 and vicRew.enhanceStones == 6, "Victory R12 computes expected rewards")

local defRew = HandoffSecurity.computeRunRewards("Defeat", 4, false, 100)
expect(defRew.coins == 240 and defRew.gems == 10 and defRew.gemsSpent == 100, "Defeat R4 scales by round & gemsSpent")

-- P0 #2: Match reward transactional rollback on save failure + idempotency
local p = ProfileMigrations.createDefaultProfile(1000)
local startCoins, startGems = p.coins, p.gems
local failedApply = HandoffSecurity.applyMatchRewardTransactional(p, "mt_fail_1", {
	coins = 500,
	gems = 50,
	gemsSpent = 100,
	bestRound = 9,
}, function()
	return false -- simulate lock-stolen / DataStore failure
end)
expect(not failedApply, "Match reward returns false on save failure")
expect(p.coins == startCoins and p.gems == startGems, "Match reward rolls back coins/gems on save failure")
expect(p.bestRound == 1, "Match reward rolls back bestRound on save failure")
expect(not ProfileMigrations.hasInRingBuffer(p.processedMatchIds, "mt_fail_1"), "Failed matchId NOT recorded")

local okApply = HandoffSecurity.applyMatchRewardTransactional(p, "mt_fail_1", {
	coins = 500,
	gems = 50,
	gemsSpent = 100,
	bestRound = 9,
}, function()
	return true
end)
expect(okApply, "Retry of failed matchId succeeds once save works")
expect(p.coins == startCoins + 500 and p.gems == startGems - 50, "Coins/gems applied accurately (incl. gemsSpent)")
expect(p.bestRound == 9, "bestRound updated on successful save")

local dupApply = HandoffSecurity.applyMatchRewardTransactional(p, "mt_fail_1", {
	coins = 999,
	gems = 999,
}, function()
	return true
end)
expect(not dupApply, "Duplicate matchId is rejected (idempotent)")
expect(p.coins == startCoins + 500, "Duplicate matchId does not double-grant coins")

-- P0 #3: Two differently upgraded Lobby profiles produce distinct combat stats & CP in CombatSimulator
local baseProf = ProfileMigrations.createDefaultProfile(1000)
local upgradedProf = ProfileMigrations.createDefaultProfile(1000)
upgradedProf.trainingLevels.hp = 20
upgradedProf.trainingLevels.atk = 20
upgradedProf.trainingLevels.block = 20
upgradedProf.gearSlotLevels.Weapon = 15
upgradedProf.gearSlotLevels.Shield = 15

local statsA = StaminaMath.computeMetaStats(baseProf)
local statsB = StaminaMath.computeMetaStats(upgradedProf)
expect(statsB.maxHp > statsA.maxHp and statsB.totalAtk > statsA.totalAtk, "Upgraded profile yields higher meta stats")
expect(statsB.initialBlock > statsA.initialBlock, "Upgraded profile yields higher initial block")

local r1Cfg = Chapter1Config.getRound(1)
local starterItems = {
	{
		uid = "it_1",
		configId = "training_blade",
		gridCol = 3,
		gridRow = 2,
		rotation = 0,
		actualPaidPrice = 3,
		isPermanentGear = false,
		inHoldingTray = false,
	},
}
local stateA = BoardCompiler.compile({
	id = "Base",
	isPlayer = true,
	stats = {
		maxHp = statsA.maxHp,
		totalAtk = statsA.totalAtk,
		initialBlock = statsA.initialBlock,
		bonusCritChance = 0.08,
		bonusCritDmg = 0,
		dmgReduction = 0,
		additionalDmg = 0,
		finalDmgMult = 1,
	},
	items = starterItems,
	configs = ItemCatalog.ById,
	tierId = "Base",
	isEnemyGrid = false,
})
local stateB = BoardCompiler.compile({
	id = "Upgraded",
	isPlayer = true,
	stats = {
		maxHp = statsB.maxHp,
		totalAtk = statsB.totalAtk,
		initialBlock = statsB.initialBlock,
		bonusCritChance = 0.08,
		bonusCritDmg = 0,
		dmgReduction = 0,
		additionalDmg = 0,
		finalDmgMult = 1,
	},
	items = starterItems,
	configs = ItemCatalog.ById,
	tierId = "Base",
	isEnemyGrid = false,
})
expect(stateB.cp > stateA.cp, "Upgraded snapshot produces strictly higher compiled CP")

local enemyA = BoardCompiler.compile({
	id = r1Cfg.enemyName,
	isPlayer = false,
	stats = r1Cfg.stats,
	items = r1Cfg.enemyItems,
	configs = ItemCatalog.ById,
	tierId = "Legendary",
	isEnemyGrid = true,
})
local simA =
	CombatSimulator.simulate(stateA, enemyA, { seed = 42, timeoutPolicy = "CompareHPPercent", recordLog = false })
expect(simA.result.endTick > 0, "Compiled snapshot simulates cleanly")

-- P0 #4: PendingMatch refund rule (expired 120s TTL must NOT refund if ActiveRun or processedMatch exists)
expect(HandoffSecurity.shouldRefundPendingMatch(false, false, false), "Refund OK when unconsumed, no active, no reward")
expect(not HandoffSecurity.shouldRefundPendingMatch(true, false, false), "No refund if token consumed")
expect(not HandoffSecurity.shouldRefundPendingMatch(false, true, false), "No refund if ActiveRun matches (TTL expired)")
expect(not HandoffSecurity.shouldRefundPendingMatch(false, false, true), "No refund if already rewarded")

-- P0 #5: Backpack tier entitlement & 100-Gem revive cost
expect(HandoffSecurity.isTierAllowed("Base", "Base", false), "Base allowed when Base unlocked")
expect(not HandoffSecurity.isTierAllowed("Legendary", "Base", false), "Legendary BLOCKED live when Base unlocked")
expect(HandoffSecurity.isTierAllowed("Rare", "Epic", false), "Lower tier allowed when higher unlocked")
expect(HandoffSecurity.isTierAllowed("Legendary", "Base", true), "Studio QA bypasses tier lock")
expect(not HandoffSecurity.isTierAllowed("InvalidTier", "Legendary", true), "Unknown tier always rejected")

local canRevLow, _ = HandoffSecurity.canAffordRevive(99, false)
expect(not canRevLow, "Revive rejected with 99 Gems")
local canRevOk, _ = HandoffSecurity.canAffordRevive(100, false)
expect(canRevOk, "Revive allowed with 100 Gems")
local canRevUsed, _ = HandoffSecurity.canAffordRevive(500, true)
expect(not canRevUsed, "Revive rejected if already used")

-- P0 #6: ProcessReceipt transactional rollback + same-session retry + prod_chapter_fund + idempotency
local fakeCatalog = {
	{ id = "prod_gems_small", productId = 1001 },
	{ id = "prod_chapter_fund", productId = 1002 },
}
local rp = ProfileMigrations.createDefaultProfile(2000)
expect(rp.chapterFundOwned == false, "Default profile has chapterFundOwned = false")

-- Unconfigured productId 0 rejected
expect(HandoffSecurity.applyReceiptTransactional(rp, "rc_zero", 0, 2000, function()
	return true
end) == "NotProcessedYet", "Zero productId rejected")

-- Save failure rolls back gems AND purchaseId so retry works cleanly (no false PurchaseGranted!)
local gBefore = rp.gems
local decFail = HandoffSecurity.applyReceiptTransactional(rp, "rc_100", 1001, 2000, function()
	return false
end, fakeCatalog)
expect(decFail == "NotProcessedYet", "Save failure returns NotProcessedYet")
expect(rp.gems == gBefore, "Save failure rolls back granted gems")
expect(not ProfileMigrations.hasInRingBuffer(rp.processedPurchaseIds, "rc_100"), "Save failure rolls back purchaseId")

-- Same-session retry after transient save failure now succeeds and grants once
local decRetry = HandoffSecurity.applyReceiptTransactional(rp, "rc_100", 1001, 2000, function()
	return true
end, fakeCatalog)
expect(decRetry == "PurchaseGranted", "Same-session retry returns PurchaseGranted")
expect(rp.gems == gBefore + 100, "Retry grants +100 Gems exactly once")

-- Duplicate receipt after successful save returns PurchaseGranted without double-granting
local decDup = HandoffSecurity.applyReceiptTransactional(rp, "rc_100", 1001, 2000, function()
	return true
end, fakeCatalog)
expect(decDup == "PurchaseGranted", "Duplicate receipt returns PurchaseGranted")
expect(rp.gems == gBefore + 100, "Duplicate receipt does NOT double-grant gems")

-- Chapter Fund fulfillment + rollback safety
local decFundFail = HandoffSecurity.applyReceiptTransactional(rp, "rc_fund", 1002, 2000, function()
	return false
end, fakeCatalog)
expect(decFundFail == "NotProcessedYet" and rp.chapterFundOwned == false, "Chapter Fund rolled back on save fail")
local decFundOk = HandoffSecurity.applyReceiptTransactional(rp, "rc_fund", 1002, 2000, function()
	return true
end, fakeCatalog)
expect(decFundOk == "PurchaseGranted" and rp.chapterFundOwned == true, "Chapter Fund granted on save success")

-- Migration backfill check for legacy profile lacking chapterFundOwned
local legacyRaw = { schemaVersion = 4, gems = 10, coins = 20, energy = 30 }
local migrated = ProfileMigrations.migrate(legacyRaw, 3000)
expect(migrated.chapterFundOwned == false, "Migration backfills chapterFundOwned = false")

-- Wave 2 (P1) checks: 9-Slice center, Abandon R1 +3 EN refund + rollback, class-real Arena loadouts, Rush events
local psc = AssetRegistry.NineSlice.PanelSliceCenter
local bsc = AssetRegistry.NineSlice.ButtonSliceCenter
expect(psc[1] == 6 and psc[2] == 6 and psc[3] == 18 and psc[4] == 18, "PanelSliceCenter matches v3.5 spec {6,6,18,18}")
expect(bsc[1] == 6 and bsc[2] == 6 and bsc[3] == 18 and bsc[4] == 18, "ButtonSliceCenter matches v3.5 spec {6,6,18,18}")

local abR1 = HandoffSecurity.computeRunRewards("Abandon", 1, false, 0)
expect(abR1.energyRefund == 3, "Abandon Round 1 refunds +3 Energy")
local abR2 = HandoffSecurity.computeRunRewards("Abandon", 2, false, 0)
expect(abR2.energyRefund == 0, "Abandon Round 2 grants 0 Energy refund")
local abPrac = HandoffSecurity.computeRunRewards("Abandon", 1, true, 0)
expect(abPrac.energyRefund == 0, "Abandon Practice Round 1 grants 0 Energy refund")

local enBefore = p.energy
local abFail = HandoffSecurity.applyMatchRewardTransactional(p, "mt_ab_fail", abR1, function()
	return false
end)
expect(not abFail and p.energy == enBefore, "Energy refund rolled back on save failure")
local abOk = HandoffSecurity.applyMatchRewardTransactional(p, "mt_ab_fail", abR1, function()
	return true
end)
expect(abOk and p.energy == enBefore + 3, "Energy refund applied on retry save success")

local warProf = ProfileMigrations.createDefaultProfile(4000)
local warItems, warTier = HandoffSecurity.buildArenaLoadoutForProfile(warProf, "w")
expect(warTier == "Base" and warItems[1].configId == "training_blade", "Starter Warrior gets training_blade in Base")
warProf.gearSlotLevels.Weapon = 8
local warUpItems, _ = HandoffSecurity.buildArenaLoadoutForProfile(warProf, "wu")
expect(warUpItems[1].configId == "tempered_longsword", "Upgraded Warrior gets tempered_longsword")

local ranProf = ProfileMigrations.createDefaultProfile(4000)
ranProf.presets[1].heroId = "scout"
ranProf.unlockedBackpackTiers.Ranger = "Rare"
local ranItems, ranTier = HandoffSecurity.buildArenaLoadoutForProfile(ranProf, "r")
expect(ranTier == "Rare" and ranItems[1].configId == "short_bow", "Ranger gets short_bow in Rare tier")

local wizProf = ProfileMigrations.createDefaultProfile(4000)
wizProf.presets[1].heroId = "apprentice"
local wizItems, _ = HandoffSecurity.buildArenaLoadoutForProfile(wizProf, "z")
expect(wizItems[1].configId == "training_staff", "Wizard gets training_staff")

expect(#Phase5Catalog.RushEvents == 5, "5 Rush events (arena, tower, blessing, chapter, pet)")

print(string.format("[P0Security.spec] Passed=%d Failed=%d", passed, failed))
if failed > 0 then
	error("P0Security.spec failed: " .. tostring(failed))
end
print("ALL " .. tostring(passed) .. " CHECKS PASSED")
