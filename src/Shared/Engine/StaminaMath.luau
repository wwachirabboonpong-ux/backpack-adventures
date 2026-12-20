--!strict
-- Pure-Luau Stamina / Monthly Card / Expedition / Meta Stats Math (v3.5 Section 5.1 & 6.2).
-- Zero Roblox globals so headless Lune tests can verify exact math.

local MetaCatalog = require("../Configs/MetaCatalog")
local ProfileTypes = require("../Types/ProfileTypes")
local Phase5Engine = require("./Phase5Engine")
local Phase6Engine = require("./Phase6Engine")

type PlayerProfile = ProfileTypes.PlayerProfile

export type ExpeditionRewards = {
	elapsedSec: number,
	coins: number,
	enhanceStones: number,
	petTreats: number,
	gems: number,
}

export type MetaStats = {
	totalAtk: number,
	maxHp: number,
	initialBlock: number,
	cp: number,
	crit: number,
}

local StaminaMath = {
	BASE_MAX_ENERGY = 50,
	MONTHLY_BONUS_ENERGY = 20,
	REGEN_INTERVAL_SEC = 420, -- 7 minutes per Energy (spec: 6-8 min)
	CHAPTER_COST = 5,
	BOSS_RUSH_COST = 5,
	QUICK_EXPEDITION_COST = 10,
	QUIT_R1_REFUND = 3,
	EXPEDITION_CAP_SEC = 86400, -- 24h cap
	MONTHLY_DURATION_SEC = 30 * 86400,
	FREE_QUICK_EXPEDITIONS_PER_DAY = 3,
}

function StaminaMath.isMonthlyCardActive(profile: PlayerProfile, nowSec: number): boolean
	return (profile.monthlyCardExpiresAt or 0) > nowSec
end

function StaminaMath.getMaxEnergy(profile: PlayerProfile, nowSec: number): number
	if StaminaMath.isMonthlyCardActive(profile, nowSec) then
		return StaminaMath.BASE_MAX_ENERGY + StaminaMath.MONTHLY_BONUS_ENERGY
	end
	return StaminaMath.BASE_MAX_ENERGY
end

function StaminaMath.applyOfflineRegen(profile: PlayerProfile, nowSec: number): number
	local maxEnergy = StaminaMath.getMaxEnergy(profile, nowSec)
	local lastTs = profile.energyUpdatedAt or nowSec
	if nowSec < lastTs then
		profile.energyUpdatedAt = nowSec
		return 0
	end

	-- v3.5 rule: when Monthly Card expires, preserve surplus > cap and pause regen until < cap.
	if profile.energy >= maxEnergy then
		profile.energyUpdatedAt = nowSec
		return 0
	end

	local elapsed = nowSec - lastTs
	local gained = math.floor(elapsed / StaminaMath.REGEN_INTERVAL_SEC)
	if gained <= 0 then
		return 0
	end

	local actualGain = math.min(gained, maxEnergy - profile.energy)
	profile.energy += actualGain
	if profile.energy >= maxEnergy then
		profile.energyUpdatedAt = nowSec
	else
		profile.energyUpdatedAt = lastTs + actualGain * StaminaMath.REGEN_INTERVAL_SEC
	end
	return actualGain
end

function StaminaMath.getSecondsToNextEnergy(profile: PlayerProfile, nowSec: number): number
	local maxEnergy = StaminaMath.getMaxEnergy(profile, nowSec)
	if profile.energy >= maxEnergy then
		return 0
	end
	local elapsed = math.max(0, nowSec - (profile.energyUpdatedAt or nowSec))
	local rem = StaminaMath.REGEN_INTERVAL_SEC - (elapsed % StaminaMath.REGEN_INTERVAL_SEC)
	return rem
end

function StaminaMath.extendMonthlyCard(profile: PlayerProfile, nowSec: number): number
	local baseTime = math.max(nowSec, profile.monthlyCardExpiresAt or 0)
	profile.monthlyCardExpiresAt = baseTime + StaminaMath.MONTHLY_DURATION_SEC
	return profile.monthlyCardExpiresAt
end

function StaminaMath.computeExpeditionRewards(
	profile: PlayerProfile,
	elapsedSec: number,
	nowSec: number
): ExpeditionRewards
	local capped = math.clamp(math.floor(elapsedSec), 0, StaminaMath.EXPEDITION_CAP_SEC)
	local hours = capped / 3600
	local chapterMult = 1 + (math.max(1, profile.bestChapter) - 1) * 0.25
	local monthlyMult = if StaminaMath.isMonthlyCardActive(profile, nowSec) then 1.2 else 1.0
	local mult = chapterMult * monthlyMult

	return {
		elapsedSec = capped,
		coins = math.floor(hours * 120 * mult),
		enhanceStones = math.floor(hours * 2 * mult),
		petTreats = math.floor(hours * 8 * mult),
		gems = math.floor(hours * 3 * mult),
	}
end

function StaminaMath.computeMetaStats(profile: PlayerProfile): MetaStats
	local preset = profile.presets[profile.activePresetIndex] or profile.presets[1]
	local heroId = if preset ~= nil then preset.heroId else "fighter"
	local heroDef = MetaCatalog.HeroById[heroId] or MetaCatalog.Heroes[1]
	local ownedHero = profile.ownedHeroes[heroId]
	local heroStars = if ownedHero ~= nil then ownedHero.stars else 0
	local function hasPower(id: string): boolean
		if heroId == id then
			return true
		end
		if not ownedHero or not profile.ownedHeroes[id] or MetaCatalog.HeroById[id].heroClass ~= heroDef.heroClass then
			return false
		end
		for i = 1, 2 do
			if heroStars >= 4 * i and ownedHero.skillLinks[i] == id then
				return true
			end
		end
		return false
	end
	local starMult = 1 + heroStars * 0.08

	local heroAtk = heroDef.baseAtk * starMult
	local heroHp = heroDef.baseHp * starMult

	-- Ownership bonuses across all owned heroes
	local pctAtkBonus = 0
	local pctHpBonus = 0
	for i = 1, #MetaCatalog.Heroes do
		local h = MetaCatalog.Heroes[i]
		if profile.ownedHeroes[h.id] ~= nil then
			local ownPct = h.ownershipBonusPct / 100
			pctAtkBonus += ownPct
			pctHpBonus += ownPct
		end
	end

	-- Gear Slot flat stats + equipped gear bonuses
	local gearAtk = 0
	local gearHp = 0
	local gearBlock = 0
	for i = 1, #MetaCatalog.GearSlots do
		local slot = MetaCatalog.GearSlots[i]
		local lv = profile.gearSlotLevels[slot] or 1
		if slot == "Weapon" or slot == "Glove1" or slot == "Glove2" then
			gearAtk += (lv - 1) * 6
		else
			gearHp += (lv - 1) * 32
			if slot == "Shield" then
				gearBlock += (lv - 1) * 10
			end
		end
	end

	if preset ~= nil then
		for i = 1, #MetaCatalog.GearSlots do
			local slot = MetaCatalog.GearSlots[i]
			local uid = preset.gearUids[slot]
			if uid ~= nil then
				for g = 1, #profile.gearInventory do
					local item = profile.gearInventory[g]
					if item.uid == uid then
						local gradeMult = MetaCatalog.GearGradeMult[item.grade] or 1.0
						local enhMult = 1 + item.enhance * 0.06
						gearAtk += item.atkBonus * gradeMult * enhMult
						gearHp += item.hpBonus * gradeMult * enhMult
						gearBlock += item.blockBonus * gradeMult * enhMult
						break
					end
				end
			end
		end
	end

	-- Equipped Pet flat stats
	local petAtk = 0
	local petHp = 0
	if preset ~= nil then
		for p = 1, #preset.petUids do
			local pUid = preset.petUids[p]
			for i = 1, #profile.ownedPets do
				local owned = profile.ownedPets[i]
				if owned.uid == pUid then
					local petDef = MetaCatalog.PetById[owned.petId]
					if petDef ~= nil then
						local lvMult = 1 + (owned.level - 1) * 0.05
						petAtk += petDef.baseAtk * lvMult
						petHp += petDef.baseHp * lvMult
					end
					break
				end
			end
		end
	end

	if hasPower("beast_tamer") then
		petAtk *= 1.10
		petHp *= 1.10
	end
	-- Training flat stats
	local tr = profile.trainingLevels
	local trainingAtk = (tr.atk - 1) * 5
	local trainingHp = (tr.hp - 1) * 28
	local trainingBlock = (tr.block - 1) * 8

	-- Phase 5 & 6 bonuses: Dragon's Blessing + Codex Set Rewards + Artifacts/Auras/Skins
	local blessingBonus = Phase5Engine.computeBlessingBonuses(profile)
	local codexBonus = Phase5Engine.computeCodexBonuses(profile)
	local p6Bonus = Phase6Engine.computePhase6Bonuses(profile)

	-- v3.5 Section 5.1 exact formula (+ Phase 5/6 multipliers)
	local totalAtk = math.round(
		(heroAtk + gearAtk + petAtk + trainingAtk + blessingBonus.flatAtk)
			* (1 + pctAtkBonus + blessingBonus.pctAtk + codexBonus.pctAtk + p6Bonus.pctAtk)
	)
	local maxHp = math.round(
		(heroHp + gearHp + petHp + trainingHp + blessingBonus.flatHp)
			* (1 + pctHpBonus + blessingBonus.pctHp + codexBonus.pctHp + p6Bonus.pctHp)
	)
	local initialBlock =
		math.round((trainingBlock + gearBlock + blessingBonus.flatBlock) * (if hasPower("fighter") then 1.06 else 1))
	local skillTierBonus = heroStars * 0.02
	local cp = math.round((0.45 * maxHp + 2.8 * totalAtk + 0.60 * initialBlock) * (1 + skillTierBonus))

	return {
		totalAtk = totalAtk,
		maxHp = maxHp,
		initialBlock = initialBlock,
		cp = cp,
		crit = 0.08 + blessingBonus.critChance + p6Bonus.critChance,
	}
end

return table.freeze(StaminaMath)
