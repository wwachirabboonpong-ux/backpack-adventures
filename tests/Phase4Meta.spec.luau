--!strict
-- Headless Lune test suite for Phase 4 Meta Core:
-- ProfileMigrations (v1->v3 & Ring Buffers 50/100), StaminaMath (Regen/Monthly/Expedition/CP),
-- and MetaCatalog (Gacha % Drop Rate sums to 100.00%, Hero/Gear/Pet counts).

local MetaCatalog = require("../src/Shared/Configs/MetaCatalog")
local ProfileMigrations = require("../src/Shared/Engine/ProfileMigrations")
local StaminaMath = require("../src/Shared/Engine/StaminaMath")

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

local function expectClose(a: number, b: number, eps: number, label: string)
	expect(math.abs(a - b) <= eps, string.format("%s (got %.6f, expected %.6f)", label, a, b))
end

-- 1. MetaCatalog structure & exact 100.00% Gacha drop rates
expect(#MetaCatalog.Heroes == 26, "26 heroes total (9 soft-launch + 17 Phase 6)")
local classCounts = { Warrior = 0, Ranger = 0, Wizard = 0 }
for i = 1, #MetaCatalog.Heroes do
	local h = MetaCatalog.Heroes[i]
	classCounts[h.heroClass] = (classCounts[h.heroClass] or 0) + 1
end
expect(classCounts.Warrior == 9, "9 Warrior heroes")
expect(classCounts.Ranger == 9, "9 Ranger heroes")
expect(classCounts.Wizard == 8, "8 Wizard heroes")
expect(#MetaCatalog.GearSlots == 6, "6 permanent gear slots")
expect(#MetaCatalog.Pets == 6, "6 pets")
expect(#MetaCatalog.HeroShardCurve == 9, "9-step hero shard curve")
expect(#MetaCatalog.GachaChests == 5, "5 gacha chests")

for i = 1, #MetaCatalog.GachaChests do
	local chest = MetaCatalog.GachaChests[i]
	local sum = 0
	for r = 1, #chest.rates do
		sum += chest.rates[r].ratePct
	end
	expectClose(sum, 100.0, 0.0001, chest.id .. " drop rates sum to 100.00%")
end

expect(MetaCatalog.getGearSlotBlueprintCost(10) == 2, "LV.10 blueprint cost = 2")
expect(MetaCatalog.getGearSlotBlueprintCost(11) == 0, "LV.11 blueprint cost = 0")
expect(MetaCatalog.getNextGearGrade("Common") == "Uncommon", "Common -> Uncommon fuse")
expect(MetaCatalog.getNextGearGrade("Mythic") == nil, "Mythic has no next grade")

-- 2. ProfileMigrations v1 -> v2 -> v3 & Ring Buffers
local now = 1700000000
local legacyV1 = {
	schemaVersion = 1,
	stamina = 37,
	gems = 999,
}
local migrated = ProfileMigrations.migrate(legacyV1, now)
expect(migrated.schemaVersion == ProfileMigrations.CURRENT_SCHEMA_VERSION, "migrated schemaVersion == CURRENT")
expect(migrated.energy == 37, "legacy stamina migrated to energy")
expect(migrated.gems == 999, "existing gems preserved")
expect(migrated.ownedHeroes.fighter ~= nil, "default fighter hero backfilled")
expect(#migrated.presets == 2, "2 loadout presets backfilled")
expect(migrated.monthlyCardExpiresAt == 0, "monthlyCardExpiresAt defaulted to 0")

-- Match Ring Buffer cap 50 & dedup
local matchBuf: { string } = {}
expect(ProfileMigrations.pushRingBuffer(matchBuf, "m_1", 50) == true, "push first matchId succeeds")
expect(ProfileMigrations.pushRingBuffer(matchBuf, "m_1", 50) == false, "duplicate matchId rejected")
for i = 2, 60 do
	ProfileMigrations.pushRingBuffer(matchBuf, "m_" .. tostring(i), 50)
end
expect(#matchBuf == 50, "match ring buffer capped at 50")
expect(matchBuf[1] == "m_11", "match ring buffer FIFO evicted m_1..m_10")
expect(ProfileMigrations.hasInRingBuffer(matchBuf, "m_60") == true, "newest matchId retained")

-- Purchase Ring Buffer cap 100
local buyBuf: { string } = {}
for i = 1, 115 do
	ProfileMigrations.pushRingBuffer(buyBuf, "p_" .. tostring(i), 100)
end
expect(#buyBuf == 100, "purchase ring buffer capped at 100")
expect(buyBuf[1] == "p_16", "purchase ring buffer FIFO evicted p_1..p_15")

-- 3. StaminaMath: Regen, Monthly Card stacking/surplus, Expedition 24h cap, MetaStats
local p = ProfileMigrations.createDefaultProfile(now)
expect(StaminaMath.getMaxEnergy(p, now) == 50, "base max energy = 50")
p.energy = 40
p.energyUpdatedAt = now
local gained = StaminaMath.applyOfflineRegen(p, now + 420 * 3 + 100)
expect(gained == 3, "regen +3 energy after 3 intervals")
expect(p.energy == 43, "energy updated to 43")
expect(p.energyUpdatedAt == now + 420 * 3, "partial regen remainder preserved")

-- Monthly Card stacking
local exp1 = StaminaMath.extendMonthlyCard(p, now)
expect(exp1 == now + 30 * 86400, "first Monthly Card = now + 30d")
local exp2 = StaminaMath.extendMonthlyCard(p, now + 5 * 86400)
expect(exp2 == now + 60 * 86400, "second Monthly Card stacks from current expiry")
expect(StaminaMath.getMaxEnergy(p, now + 10) == 70, "active Monthly Card max energy = 70")

-- Monthly Card expired: preserve surplus >50 and pause regen
p.energy = 64
p.energyUpdatedAt = exp2 + 10
local afterExpiryGain = StaminaMath.applyOfflineRegen(p, exp2 + 10 + 420 * 5)
expect(afterExpiryGain == 0, "surplus energy >50 pauses regen after expiry")
expect(p.energy == 64, "surplus energy 64 preserved after expiry")

-- Expedition 24h cap & +20% Monthly bonus
local expNoCard = StaminaMath.computeExpeditionRewards(p, 100000, exp2 + 100)
expect(expNoCard.elapsedSec == 86400, "expedition capped at 24h")
local expWithCard = StaminaMath.computeExpeditionRewards(p, 86400, now + 100)
expect(expWithCard.coins > expNoCard.coins, "Monthly Card boosts expedition coins by +20%")

-- computeMetaStats Section 5.1 check
local stats = StaminaMath.computeMetaStats(p)
expect(stats.totalAtk > 0, "meta totalAtk > 0")
expect(stats.maxHp > 0, "meta maxHp > 0")
expect(stats.cp > 0, "meta CP > 0")
local expectedCp = math.round((0.45 * stats.maxHp + 2.8 * stats.totalAtk + 0.60 * stats.initialBlock) * 1.0)
expect(stats.cp == expectedCp, "CP matches Section 5.1 exact formula")

print(string.format("[Phase4Meta.spec] Passed=%d Failed=%d", passed, failed))
if failed > 0 then
	error("Phase4Meta.spec failed with " .. tostring(failed) .. " failure(s)")
end
print("ALL " .. tostring(passed) .. " CHECKS PASSED")
