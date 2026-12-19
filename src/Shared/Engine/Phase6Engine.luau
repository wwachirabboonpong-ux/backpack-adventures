--!strict
-- Pure-Luau Phase 6 Engine (Endgame & LiveOps):
--   - Artifact & Pray (Pity 50, Restore 50 Shards, ★1-10, S-Weapon Synergy)
--   - Gear Disassembly & Crafting (Ch.50+, 12 Epic -> 1 Legendary Prototype)
--   - Auras (LV.1-80)
--   - Skins (0★-5★) + Skin Skills (Quest -> Reward)
-- Zero Roblox globals so headless Lune tests can execute directly.

local Phase6Catalog = require("../Configs/Phase6Catalog")
local ProfileTypes = require("../Types/ProfileTypes")

type PlayerProfile = ProfileTypes.PlayerProfile
type OwnedArtifact = ProfileTypes.OwnedArtifact
type OwnedSkin = ProfileTypes.OwnedSkin

export type Phase6Bonuses = {
	pctAtk: number,
	pctHp: number,
	critChance: number,
	hasSWeaponSynergy: boolean,
}

local Phase6Engine = {}

function Phase6Engine.getOrCreateArtifact(profile: PlayerProfile, artifactId: string): OwnedArtifact
	local existing = profile.ownedArtifacts[artifactId]
	if existing ~= nil then
		return existing
	end
	local created: OwnedArtifact = {
		id = artifactId,
		unlocked = false,
		stars = 0,
		shards = 0,
	}
	profile.ownedArtifacts[artifactId] = created
	return created
end

function Phase6Engine.getOrCreateSkin(profile: PlayerProfile, skinId: string): OwnedSkin
	local existing = profile.ownedSkins[skinId]
	if existing ~= nil then
		return existing
	end
	local created: OwnedSkin = {
		id = skinId,
		unlocked = false,
		stars = 0,
		questProgress = 0,
		questClaimed = false,
	}
	profile.ownedSkins[skinId] = created
	return created
end

local function hasEquippedSEpic(profile: PlayerProfile): boolean
	local preset = profile.presets[profile.activePresetIndex] or profile.presets[1]
	if preset == nil then
		return false
	end
	for _, uid in preset.gearUids do
		for i = 1, #profile.gearInventory do
			local g = profile.gearInventory[i]
			if g.uid == uid and g.isSEpic then
				return true
			end
		end
	end
	return false
end

function Phase6Engine.advanceSkinQuest(profile: PlayerProfile, skinId: string, delta: number)
	local def = Phase6Catalog.SkinById[skinId]
	if def == nil or delta <= 0 then
		return
	end
	local skin = Phase6Engine.getOrCreateSkin(profile, skinId)
	if skin.questClaimed then
		return
	end
	skin.questProgress = math.min(def.questTarget, skin.questProgress + math.floor(delta))
	if skin.questProgress >= def.questTarget then
		skin.questClaimed = true
		skin.unlocked = true
		if profile.equippedSkinId == nil then
			profile.equippedSkinId = skinId
		end
	end
end

function Phase6Engine.prayArtifact(profile: PlayerProfile, useGems: boolean, rngFloat: () -> number): (boolean, string)
	if useGems then
		if profile.gems < Phase6Catalog.PRAY_GEMS_COST then
			return false, string.format("Need %d Gems", Phase6Catalog.PRAY_GEMS_COST)
		end
		profile.gems -= Phase6Catalog.PRAY_GEMS_COST
	else
		if profile.holyFire < Phase6Catalog.PRAY_HOLY_FIRE_COST then
			return false, "Need 1 Holy Fire"
		end
		profile.holyFire -= Phase6Catalog.PRAY_HOLY_FIRE_COST
	end

	profile.artifactPity += 1
	profile.artifactRushPulls += 1
	Phase6Engine.advanceSkinQuest(profile, "skin_arcane_weave", 1)

	local isPity = profile.artifactPity >= Phase6Catalog.PRAY_PITY
	local pickedKind = "Shards"
	if isPity then
		pickedKind = "ArtifactFull"
	else
		local roll = rngFloat() * 100
		local acc = 0
		for i = 1, #Phase6Catalog.PrayRates do
			acc += Phase6Catalog.PrayRates[i].ratePct
			if roll <= acc then
				pickedKind = Phase6Catalog.PrayRates[i].kind
				break
			end
		end
	end

	local artCount = #Phase6Catalog.Artifacts
	local aIdx = math.clamp(math.floor(rngFloat() * artCount) + 1, 1, artCount)
	local artDef = Phase6Catalog.Artifacts[aIdx]
	local owned = Phase6Engine.getOrCreateArtifact(profile, artDef.id)

	if pickedKind == "ArtifactFull" then
		profile.artifactPity = 0
		if not owned.unlocked then
			owned.unlocked = true
			if profile.equippedArtifactId == nil then
				profile.equippedArtifactId = artDef.id
			end
			return true, string.format("PRAY JACKPOT: Unlocked %s!", artDef.name)
		end
		owned.shards += Phase6Catalog.ARTIFACT_RESTORE_SHARDS
		return true, string.format("PRAY: %s +%d Shards!", artDef.name, Phase6Catalog.ARTIFACT_RESTORE_SHARDS)
	elseif pickedKind == "HolyEmber" then
		profile.holyFire += 1
		return true, "PRAY: Found +1 Holy Fire!"
	elseif pickedKind == "Enhancement" then
		profile.enhanceStones += 12
		return true, "PRAY: +12 Enhance Stones"
	end

	owned.shards += 10
	return true, string.format("PRAY: %s +10 Shards (%d)", artDef.name, owned.shards)
end

function Phase6Engine.restoreArtifact(profile: PlayerProfile, artifactId: string): (boolean, string)
	local def = Phase6Catalog.ArtifactById[artifactId]
	if def == nil then
		return false, "Unknown artifact"
	end
	local owned = Phase6Engine.getOrCreateArtifact(profile, artifactId)
	if owned.unlocked then
		return false, "Already unlocked"
	end
	if owned.shards < Phase6Catalog.ARTIFACT_RESTORE_SHARDS then
		return false, string.format("Need %d Shards", Phase6Catalog.ARTIFACT_RESTORE_SHARDS)
	end
	owned.shards -= Phase6Catalog.ARTIFACT_RESTORE_SHARDS
	owned.unlocked = true
	if profile.equippedArtifactId == nil then
		profile.equippedArtifactId = artifactId
	end
	return true, string.format("Restored %s!", def.name)
end

function Phase6Engine.upgradeArtifactStar(profile: PlayerProfile, artifactId: string): (boolean, string)
	local def = Phase6Catalog.ArtifactById[artifactId]
	if def == nil then
		return false, "Unknown artifact"
	end
	local owned = Phase6Engine.getOrCreateArtifact(profile, artifactId)
	if not owned.unlocked then
		return false, "Restore artifact first"
	end
	if owned.stars >= Phase6Catalog.ARTIFACT_MAX_STARS then
		return false, "Already MAX ★10"
	end
	local cost = Phase6Catalog.getArtifactStarCost(owned.stars)
	if cost == nil or owned.shards < cost then
		return false, string.format("Need %d Shards", cost or 0)
	end
	owned.shards -= cost
	owned.stars += 1
	return true, string.format("%s -> ★%d!", def.name, owned.stars)
end

function Phase6Engine.disassembleEpicGear(profile: PlayerProfile, gearUid: string): (boolean, string)
	local idx: number? = nil
	for i = 1, #profile.gearInventory do
		if profile.gearInventory[i].uid == gearUid then
			idx = i
			break
		end
	end
	if idx == nil then
		return false, "Gear not found"
	end
	local gear = profile.gearInventory[idx]
	if gear.grade ~= "Epic" then
		return false, "Only Epic gear can disassemble"
	end

	-- Prevent deleting equipped gear
	for p = 1, #profile.presets do
		for _, eqUid in profile.presets[p].gearUids do
			if eqUid == gearUid then
				return false, "Unequip gear first"
			end
		end
	end

	table.remove(profile.gearInventory, idx)
	profile.epicScrap += 1
	return true,
		string.format("Disassembled -> Epic Scrap (%d/%d)", profile.epicScrap, Phase6Catalog.EPIC_PER_LEGENDARY_PROTO)
end

function Phase6Engine.craftLegendaryPrototype(profile: PlayerProfile): (boolean, string)
	if profile.bestChapter < Phase6Catalog.CRAFT_UNLOCK_CHAPTER then
		return false, string.format("Unlocks at Ch.%d+", Phase6Catalog.CRAFT_UNLOCK_CHAPTER)
	end
	if profile.epicScrap < Phase6Catalog.EPIC_PER_LEGENDARY_PROTO then
		return false, string.format("Need %d Epic Scrap", Phase6Catalog.EPIC_PER_LEGENDARY_PROTO)
	end
	profile.epicScrap -= Phase6Catalog.EPIC_PER_LEGENDARY_PROTO
	profile.legendaryPrototypes += 1
	Phase6Engine.advanceSkinQuest(profile, "skin_frost_sovereign", 1)
	return true, string.format("Crafted Legendary Prototype #%d!", profile.legendaryPrototypes)
end

function Phase6Engine.upgradeAura(profile: PlayerProfile, auraId: string): (boolean, string)
	local found = false
	for i = 1, #Phase6Catalog.Auras do
		if Phase6Catalog.Auras[i].id == auraId then
			found = true
			break
		end
	end
	if not found then
		return false, "Unknown aura"
	end
	local lv = profile.auraLevels[auraId] or 1
	if lv >= Phase6Catalog.AURA_MAX_LEVEL then
		return false, "Aura at MAX LV.80"
	end
	local coinCost, stoneCost = Phase6Catalog.getAuraUpgradeCost(lv)
	if profile.coins < coinCost then
		return false, string.format("Need %d Coins", coinCost)
	end
	if profile.enhanceStones < stoneCost then
		return false, string.format("Need %d Stones", stoneCost)
	end
	profile.coins -= coinCost
	profile.enhanceStones -= stoneCost
	profile.auraLevels[auraId] = lv + 1
	Phase6Engine.advanceSkinQuest(profile, "skin_emerald_stalker", 1)
	return true, string.format("%s -> LV.%d", auraId, lv + 1)
end

function Phase6Engine.unlockOrUpgradeSkin(profile: PlayerProfile, skinId: string): (boolean, string)
	local def = Phase6Catalog.SkinById[skinId]
	if def == nil then
		return false, "Unknown skin"
	end
	local owned = Phase6Engine.getOrCreateSkin(profile, skinId)
	if owned.unlocked and owned.stars >= Phase6Catalog.SKIN_MAX_STARS then
		return false, "Skin at MAX ★5"
	end
	local cost = Phase6Catalog.getSkinStarCost(owned.stars)
	if profile.skinTokens < cost then
		return false, string.format("Need %d Skin Tokens", cost)
	end
	profile.skinTokens -= cost
	if not owned.unlocked then
		owned.unlocked = true
		if profile.equippedSkinId == nil then
			profile.equippedSkinId = skinId
		end
		return true, string.format("Unlocked %s (0★)!", def.name)
	end
	owned.stars += 1
	return true, string.format("%s -> ★%d!", def.name, owned.stars)
end

function Phase6Engine.computePhase6Bonuses(profile: PlayerProfile): Phase6Bonuses
	local pctAtk = 0
	local pctHp = 0
	local critChance = 0
	local hasSyn = hasEquippedSEpic(profile)

	-- Equipped Artifact + S-Weapon Synergy
	local artId = profile.equippedArtifactId
	if artId ~= nil then
		local owned = profile.ownedArtifacts[artId]
		local def = Phase6Catalog.ArtifactById[artId]
		if owned ~= nil and owned.unlocked and def ~= nil then
			local starScale = 1 + owned.stars * 0.15
			local synMult = if hasSyn then 1.25 else 1.0
			pctAtk += (def.baseAtkPct * starScale * synMult) / 100
			pctHp += (def.baseHpPct * starScale * synMult) / 100
		end
	end

	-- All Auras (LV.1-80)
	for i = 1, #Phase6Catalog.Auras do
		local aura = Phase6Catalog.Auras[i]
		local lv = math.max(0, (profile.auraLevels[aura.id] or 1) - 1)
		local val = (lv * aura.perLevelValue) / 100
		if aura.stat == "pctAtk" then
			pctAtk += val
		elseif aura.stat == "pctHp" then
			pctHp += val
		elseif aura.stat == "critChance" then
			critChance += val
		end
	end

	-- Owned Skins (0★-5★)
	for i = 1, #Phase6Catalog.Skins do
		local sDef = Phase6Catalog.Skins[i]
		local owned = profile.ownedSkins[sDef.id]
		if owned ~= nil and owned.unlocked then
			local starMult = 1 + owned.stars * 0.2
			pctAtk += (sDef.bonusPctAtk * starMult) / 100
			pctHp += (sDef.bonusPctHp * starMult) / 100
		end
	end

	return {
		pctAtk = pctAtk,
		pctHp = pctHp,
		critChance = critChance,
		hasSWeaponSynergy = hasSyn,
	}
end

return table.freeze(Phase6Engine)
