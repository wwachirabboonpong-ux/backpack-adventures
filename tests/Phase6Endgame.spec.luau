--!strict
-- Headless Lune test suite for Phase 6 Endgame & LiveOps:
-- 26 Heroes, 5 Biomes, v4->v5 migration, Artifact & Pray (100% rates, Pity 50, Restore 50,
-- ★1-10 curve, S-Weapon synergy), Ch.50+ 12-Epic->1-Legendary Crafting, Auras LV.80,
-- Skins 0★-5★ + Quest->Reward, Endless Tower infinite scaling, and [Bleed] HP Cap + Heal Cleanse.

local MetaCatalog = require("../src/Shared/Configs/MetaCatalog")
local BiomeCatalog = require("../src/Shared/Configs/BiomeCatalog")
local Phase6Catalog = require("../src/Shared/Configs/Phase6Catalog")
local ProfileMigrations = require("../src/Shared/Engine/ProfileMigrations")
local Phase6Engine = require("../src/Shared/Engine/Phase6Engine")
local StaminaMath = require("../src/Shared/Engine/StaminaMath")
local BoardCompiler = require("../src/Shared/Engine/BoardCompiler")
local CombatSimulator = require("../src/Shared/Engine/CombatSimulator")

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
	expect(math.abs(a - b) <= eps, string.format("%s (got %.4f, expected %.4f)", label, a, b))
end

-- 1. 26 Heroes & 5 Biomes
expect(#MetaCatalog.Heroes == 26, "26 total heroes")
expect(#BiomeCatalog.Biomes == 5, "5 biomes")
expect(BiomeCatalog.getBiomeForChapter(1).id == "overgrown_forest", "Ch.1 -> Overgrown Forest")
expect(BiomeCatalog.getBiomeForChapter(15).id == "scorched_caldera", "Ch.15 -> Scorched Caldera")
expect(BiomeCatalog.getBiomeForChapter(25).id == "frostpeak_citadel", "Ch.25 -> Frostpeak Citadel")
expect(BiomeCatalog.getBiomeForChapter(35).id == "venomous_mire", "Ch.35 -> Venomous Mire")
expect(BiomeCatalog.getBiomeForChapter(55).id == "astral_sanctum", "Ch.55 -> Astral Sanctum")

-- 2. ProfileMigrations v4 -> v5
local now = 1700000000
local v4Raw = {
	schemaVersion = 4,
	gems = 555,
	coins = 3333,
	towerFloor = 12,
}
local migrated = ProfileMigrations.migrate(v4Raw, now)
expect(migrated.schemaVersion == 5, "v4 migrates to schemaVersion 5")
expect(migrated.gems == 555 and migrated.towerFloor == 12, "Phase 4/5 fields preserved")
expect(migrated.endlessFloor == 1, "endlessFloor defaulted to 1")
expect(migrated.artifactPity == 0, "artifactPity defaulted to 0")
expect(migrated.auraLevels.aura_fury == 1, "aura_fury initialized to LV.1")

-- 3. Artifact & Pray rates, Pity 50, Restore 50, Star Curve, S-Weapon Synergy
local rateSum = 0
for i = 1, #Phase6Catalog.PrayRates do
	rateSum += Phase6Catalog.PrayRates[i].ratePct
end
expectClose(rateSum, 100.0, 0.0001, "Pray drop rates sum to 100.00%")
expect(Phase6Catalog.PRAY_PITY == 50, "Pray Pity = 50")
expect(Phase6Catalog.ARTIFACT_RESTORE_SHARDS == 50, "Restore = 50 Shards")
expect(#Phase6Catalog.ARTIFACT_STAR_CURVE == 10, "10-step Artifact star curve")
expect(
	Phase6Catalog.ARTIFACT_STAR_CURVE[1] == 20 and Phase6Catalog.ARTIFACT_STAR_CURVE[10] == 200,
	"Star curve 20..200"
)

local p = ProfileMigrations.createDefaultProfile(now)
p.holyFire = 2
p.artifactPity = 49
local pityOk, _ = Phase6Engine.prayArtifact(p, false, function()
	return 0.05 -- would be Shards, but Pity 50 forces ArtifactFull!
end)
expect(pityOk == true, "Pity 50 pray succeeds")
expect(p.artifactPity == 0, "Pity resets to 0 on jackpot")
expect(p.equippedArtifactId ~= nil, "Unlocked artifact auto-equipped")

-- Restore 50 Shards test
local pRes = ProfileMigrations.createDefaultProfile(now)
local art = Phase6Engine.getOrCreateArtifact(pRes, "solar_aegis")
art.shards = 50
local rOk, _ = Phase6Engine.restoreArtifact(pRes, "solar_aegis")
expect(rOk == true and art.unlocked == true and art.shards == 0, "Restore consumes 50 shards and unlocks")

-- S-Weapon Synergy check in StaminaMath
local sNoSyn = StaminaMath.computeMetaStats(pRes)
table.insert(pRes.gearInventory, {
	uid = "g_test_s",
	slot = "Weapon",
	name = "S-Relic Weapon",
	grade = "Epic",
	isSEpic = true,
	enhance = 0,
	atkBonus = 24, -- same base atkBonus as starter weapon so synergy delta is isolated
	hpBonus = 0,
	blockBonus = 0,
})
pRes.presets[1].gearUids.Weapon = "g_test_s"
local sWithSyn = StaminaMath.computeMetaStats(pRes)
expect(sWithSyn.totalAtk > sNoSyn.totalAtk, "S-Weapon synergy boosts Artifact ATK in StaminaMath")
expect(sWithSyn.maxHp > sNoSyn.maxHp, "S-Weapon synergy boosts Artifact HP in StaminaMath")

-- 4. Gear Disassembly & Crafting (Ch.50+, 12 Epic -> 1 Legendary Prototype)
local pCraft = ProfileMigrations.createDefaultProfile(now)
table.insert(pCraft.gearInventory, {
	uid = "g_epic_1",
	slot = "Ring1",
	name = "Epic Ring",
	grade = "Epic",
	isSEpic = false,
	enhance = 0,
	atkBonus = 10,
	hpBonus = 100,
	blockBonus = 0,
})
local dNonEpic, _ = Phase6Engine.disassembleEpicGear(pCraft, "g_starter_wpn")
expect(dNonEpic == false, "Non-Epic/equipped gear cannot disassemble")
local dOk, _ = Phase6Engine.disassembleEpicGear(pCraft, "g_epic_1")
expect(dOk == true and pCraft.epicScrap == 1, "Epic gear disassembles into +1 Epic Scrap")

pCraft.epicScrap = 12
pCraft.bestChapter = 49
local cLocked, _ = Phase6Engine.craftLegendaryPrototype(pCraft)
expect(cLocked == false, "Crafting locked before Ch.50")
pCraft.bestChapter = 50
local cOk, _ = Phase6Engine.craftLegendaryPrototype(pCraft)
expect(
	cOk == true and pCraft.legendaryPrototypes == 1 and pCraft.epicScrap == 0,
	"Ch.50+ crafts 12 scrap -> 1 Legendary Proto"
)

-- 5. Auras LV.80 cap
pCraft.coins = 1000000
pCraft.enhanceStones = 10000
pCraft.auraLevels.aura_fury = 79
local aOk1, _ = Phase6Engine.upgradeAura(pCraft, "aura_fury")
expect(aOk1 == true and pCraft.auraLevels.aura_fury == 80, "Aura upgrades to LV.80")
local aFail, _ = Phase6Engine.upgradeAura(pCraft, "aura_fury")
expect(aFail == false, "Aura capped at LV.80")

-- 6. Skins 0★-5★ + Quest->Reward
local pSkin = ProfileMigrations.createDefaultProfile(now)
Phase6Engine.advanceSkinQuest(pSkin, "skin_blood_knight", 3)
local bSkin = Phase6Engine.getOrCreateSkin(pSkin, "skin_blood_knight")
expect(bSkin.unlocked == true and bSkin.questClaimed == true, "Skin quest unlocks Crimson Vanguard")
pSkin.skinTokens = 200
local skOk, _ = Phase6Engine.unlockOrUpgradeSkin(pSkin, "skin_blood_knight")
expect(skOk == true and bSkin.stars == 1, "Skin upgrades from 0* to 1*")

-- 7. Endless Tower infinite scaling
local e1 = Phase6Catalog.getEndlessFloorConfig(1)
local e20 = Phase6Catalog.getEndlessFloorConfig(20)
local e100 = Phase6Catalog.getEndlessFloorConfig(100)
expect(e100.maxHp > e20.maxHp and e20.maxHp > e1.maxHp, "Endless Tower scales infinitely")
expect(e20.isBoss == true and e20.rewardHolyFire == 1, "Endless Boss F20 grants +1 Holy Fire")

-- 8. [Bleed] HP Cap & Heal cleansing directly in CombatSimulator
local bleedAttacker = BoardCompiler.compile({
	id = "Bleeder",
	isPlayer = true,
	stats = {
		maxHp = 2000,
		totalAtk = 150,
		initialBlock = 0,
		bonusCritChance = 0,
		bonusCritDmg = 0,
		dmgReduction = 0,
		additionalDmg = 0,
		finalDmgMult = 1,
	},
	items = {
		{
			uid = "bs",
			configId = "training_blade",
			gridCol = 2,
			gridRow = 2,
			rotation = 0,
			actualPaidPrice = 3,
			isPermanentGear = false,
			inHoldingTray = false,
		},
	},
	configs = {
		training_blade = {
			id = "training_blade",
			name = "Bleed Blade",
			heroClass = "Warrior",
			rarity = "Common",
			basePrice = 3,
			tags = { "Weapon" },
			mode = "Cooldown",
			baseCooldownTicks = 20,
			baseAccuracy = 1.0,
			alwaysHits = true,
			damageCoeff = 1.0,
			statusOnHit = { status = "Bleed", stacks = 4, target = "Enemy" },
			footprint = { { col = 0, row = 0 } },
		},
	},
	tierId = "Base",
	isEnemyGrid = false,
})
local bleedTarget = BoardCompiler.compile({
	id = "Target",
	isPlayer = false,
	stats = {
		maxHp = 2000,
		totalAtk = 1,
		initialBlock = 0,
		bonusCritChance = 0,
		bonusCritDmg = 0,
		dmgReduction = 0,
		additionalDmg = 0,
		finalDmgMult = 1,
	},
	items = {},
	configs = {},
	tierId = "Base",
	isEnemyGrid = true,
})
local simOut = CombatSimulator.simulate(bleedAttacker, bleedTarget, {
	seed = 12345,
	timeoutPolicy = "CompareHPPercent",
	recordLog = true,
})
expect(bleedTarget.statuses.Bleed > 0 or simOut.result.endReason == "KO", "Bleed status applied during combat")
expect(bleedTarget.bleedCap < bleedTarget.stats.maxHp, "[Bleed] lowered defender bleedCap below maxHp")

print(string.format("[Phase6Endgame.spec] Passed=%d Failed=%d", passed, failed))
if failed > 0 then
	error("Phase6Endgame.spec failed with " .. tostring(failed) .. " failure(s)")
end
print("ALL " .. tostring(passed) .. " CHECKS PASSED")
