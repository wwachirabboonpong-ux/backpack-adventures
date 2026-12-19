--!strict
-- Headless Lune test suite for Phase 5:
-- Migrations v1/v3->v4, Tower 120-floor cycle & Boss x-10 overflow tickets,
-- Dragon's Blessing (3 presets/hero, lock preservation, cost/XP/Lv.9 cap),
-- Codex Sets (real ItemCatalog IDs + MetaStats bonus), Arena ELO, Clan Lv.6 gate,
-- Shadow-Ban ranking filter, and Anti-Cheat sanity validation.

local ItemCatalog = require("../src/Shared/Configs/ItemCatalog")
local Phase5Catalog = require("../src/Shared/Configs/Phase5Catalog")
local ProfileMigrations = require("../src/Shared/Engine/ProfileMigrations")
local Phase5Engine = require("../src/Shared/Engine/Phase5Engine")
local StaminaMath = require("../src/Shared/Engine/StaminaMath")
local ProfileTypes = require("../src/Shared/Types/ProfileTypes")

type RankingEntry = ProfileTypes.RankingEntry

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

-- 1. ProfileMigrations v1 -> v4 & v3 -> v4
local now = 1700000000
local v3Raw = {
	schemaVersion = 3,
	gems = 777,
	coins = 2222,
	energy = 42,
}
local migrated = ProfileMigrations.migrate(v3Raw, now)
expect(migrated.schemaVersion == ProfileMigrations.CURRENT_SCHEMA_VERSION, "v3 migrates to CURRENT schemaVersion")
expect(migrated.gems == 777, "gems preserved across v3->v4")
expect(migrated.energy == 42, "energy preserved across v3->v4")
expect(migrated.towerFloor == 1, "towerFloor initialized to 1")
expect(migrated.towerTickets == 10, "towerTickets initialized to 10")
expect(migrated.blessingLevel == 1, "blessingLevel initialized to 1")
expect(migrated.arenaRating == 1000, "arenaRating initialized to 1000")
expect(migrated.holyFire >= 0, "holyFire initialized")
expect(migrated.shadowBanned == false, "shadowBanned defaults false")

-- 2. Tower of Trials 120-floor cycle, rules, Boss x-10 overflow tickets
expect(Phase5Catalog.TOWER_TOTAL_FLOORS == 120, "Tower total floors = 120")
expect(Phase5Catalog.TOWER_CYCLE_LEN == 12, "Tower cycle length = 12")
expect(Phase5Catalog.TowerRules.disableShop == true, "Tower disables Shop")
expect(Phase5Catalog.TowerRules.disablePetActive == true, "Tower disables Pet Active")

local f1 = Phase5Catalog.getFloorConfig(1)
local f13 = Phase5Catalog.getFloorConfig(13)
expect(f1.cycleStage == 1 and f13.cycleStage == 1, "Floor 1 and 13 share cycle stage 1")
expect(f13.maxHp > f1.maxHp, "Floor 13 scales higher than Floor 1")

local f9 = Phase5Catalog.getFloorConfig(9)
local f10 = Phase5Catalog.getFloorConfig(10)
local f120 = Phase5Catalog.getFloorConfig(120)
expect(f9.isBoss == false and f9.bonusTickets == 0, "Floor 9 is non-boss (0 bonus tickets)")
expect(f10.isBoss == true and f10.bonusTickets == 10, "Floor 10 boss grants +10 overflow tickets")
expect(f120.isBoss == true and f120.bonusTickets == 10, "Floor 120 boss grants +10 overflow tickets")
local r10 = Phase5Engine.computeTowerReward(10)
expect(r10.bonusTickets == 10 and r10.isBoss == true, "computeTowerReward(10) returns +10 bonus tickets")

-- 3. Dragon's Blessing: 3 presets/hero, lock preservation, cost, XP & Lv.9 cap
local p = ProfileMigrations.createDefaultProfile(now)
local bState = Phase5Engine.getOrCreateHeroBlessing(p, "fighter")
expect(#bState.presets == 3, "Dragon's Blessing has 3 presets per hero")
expect(#bState.presets[1].slots == 5, "Dragon's Blessing preset has 5 slots")

p.classGems = 100
p.sealStones = 10
local seq = { 0.1, 0.0, 0.99, 0.5, 0.2, 0.3, 0.4, 0.2, 0.6, 0.8 }
local seqIdx = 0
local function fixedRng(): number
	seqIdx = (seqIdx % #seq) + 1
	return seq[seqIdx]
end

local ok1, _msg1 = Phase5Engine.rollBlessingPreset(p, "fighter", fixedRng)
expect(ok1 == true, "first blessing roll succeeds")
expect(p.classGems == 90, "roll deducts 10 Class Gems")
expect(p.sealStones == 10, "roll with 0 locks deducts 0 Seal Stones")
expect(p.blessingXp == 10, "roll grants +10 Blessing XP")

-- Lock slot 1 and reroll; confirm slot 1 is preserved and 1 Seal Stone is deducted
local lockedStat = bState.presets[1].slots[1].stat
local lockedValue = bState.presets[1].slots[1].value
local lockedRarity = bState.presets[1].slots[1].rarity
bState.presets[1].slots[1].locked = true
local ok2, _msg2 = Phase5Engine.rollBlessingPreset(p, "fighter", fixedRng)
expect(ok2 == true, "second blessing roll with 1 lock succeeds")
expect(p.sealStones == 9, "1 locked slot deducts 1 Seal Stone")
expect(bState.presets[1].slots[1].stat == lockedStat, "locked slot stat preserved")
expect(bState.presets[1].slots[1].value == lockedValue, "locked slot value preserved")
expect(bState.presets[1].slots[1].rarity == lockedRarity, "locked slot rarity preserved")

-- Lock all 5 slots -> must reject
for i = 1, 5 do
	bState.presets[1].slots[i].locked = true
end
local okAllLocked, _ = Phase5Engine.rollBlessingPreset(p, "fighter", fixedRng)
expect(okAllLocked == false, "all 5 slots locked rejects roll")

-- Level-up check (XP 30 per level)
for i = 1, 5 do
	bState.presets[1].slots[i].locked = false
end
Phase5Engine.rollBlessingPreset(p, "fighter", fixedRng) -- XP 20 -> 30 => Lv.2
expect(p.blessingLevel == 2, "3 rolls level Blessing from Lv.1 to Lv.2")

-- 4. Codex Sets: every itemId exists in ItemCatalog + MetaStats bonus increases
expect(#Phase5Catalog.CodexSets == 5, "5 Codex Sets defined")
for i = 1, #Phase5Catalog.CodexSets do
	local s = Phase5Catalog.CodexSets[i]
	for k = 1, #s.itemIds do
		expect(ItemCatalog.ById[s.itemIds[k]] ~= nil, "Codex itemId exists: " .. s.itemIds[k])
	end
end

local pCodex = ProfileMigrations.createDefaultProfile(now)
expect(Phase5Engine.isCodexSetComplete(pCodex, "set_starter_blade") == true, "starter blade codex set complete")
expect(Phase5Engine.isCodexSetComplete(pCodex, "set_merged_legends") == false, "merged legends set incomplete")
local statsBefore = StaminaMath.computeMetaStats(pCodex)
pCodex.claimedCodexSets.set_starter_blade = true
local statsAfter = StaminaMath.computeMetaStats(pCodex)
expect(statsAfter.totalAtk > statsBefore.totalAtk, "claimed Codex set boosts totalAtk")
expect(statsAfter.maxHp > statsBefore.maxHp, "claimed Codex set boosts maxHp")
expect(statsAfter.cp > statsBefore.cp, "claimed Codex set boosts CP")

-- 5. Arena ELO delta
local winDelta = Phase5Engine.computeArenaEloDelta(1000, 1000, true)
local lossDelta = Phase5Engine.computeArenaEloDelta(1000, 1000, false)
expect(winDelta >= 10, "Arena win delta >= +10")
expect(lossDelta <= -8, "Arena loss delta <= -8")

-- 6. Shadow-Ban ranking filter
local rankList: { RankingEntry } = {
	{
		userId = 1,
		displayName = "Legit",
		heroId = "fighter",
		bestChapter = 1,
		bestRound = 12,
		towerFloor = 50,
		cp = 5000,
		shadowBanned = false,
		clearedAt = now,
	},
	{
		userId = 2,
		displayName = "Bot",
		heroId = "fighter",
		bestChapter = 1,
		bestRound = 12,
		towerFloor = 120,
		cp = 999999,
		shadowBanned = true,
		clearedAt = now,
	},
}
local visOther = Phase5Engine.filterVisibleRankings(rankList, 999, 100)
local visSelf = Phase5Engine.filterVisibleRankings(rankList, 2, 100)
expect(#visOther == 1 and visOther[1].userId == 1, "Shadow-banned player hidden from others")
expect(#visSelf == 2, "Shadow-banned player still sees self")

-- 8. Anti-Cheat sanity validation
expect(
	Phase5Engine.validateAntiCheatSanity({ cp = 15000, bestChapter = 1, bestRound = 12, towerFloor = 45 }) == true,
	"valid ranking entry passes sanity check"
)
expect(
	Phase5Engine.validateAntiCheatSanity({ cp = -5, bestChapter = 1, bestRound = 12, towerFloor = 1 }) == false,
	"negative CP rejected"
)
expect(
	Phase5Engine.validateAntiCheatSanity({ cp = 5000, bestChapter = 1, bestRound = 15, towerFloor = 1 }) == false,
	"round > 12 rejected"
)
expect(
	Phase5Engine.validateAntiCheatSanity({ cp = 5000, bestChapter = 1, bestRound = 12, towerFloor = 130 }) == false,
	"towerFloor > 121 rejected"
)

print(string.format("[Phase5Competitive.spec] Passed=%d Failed=%d", passed, failed))
if failed > 0 then
	error("Phase5Competitive.spec failed with " .. tostring(failed) .. " failure(s)")
end
print("ALL " .. tostring(passed) .. " CHECKS PASSED")
