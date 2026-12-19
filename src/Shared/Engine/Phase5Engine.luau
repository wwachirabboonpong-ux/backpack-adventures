--!strict
-- Pure-Luau Phase 5 Engine: Dragon's Blessing, Codex Sets, Arena ELO, Tower Rewards,
-- Ranking Shadow-Ban Filter, and Anti-Cheat Sanity Validation.
-- Zero Roblox globals so headless Lune tests can run every function directly.

local Phase5Catalog = require("../Configs/Phase5Catalog")
local ProfileTypes = require("../Types/ProfileTypes")

type PlayerProfile = ProfileTypes.PlayerProfile
type BlessingSlot = ProfileTypes.BlessingSlot
type BlessingPreset = ProfileTypes.BlessingPreset
type HeroBlessingState = ProfileTypes.HeroBlessingState
type RankingEntry = ProfileTypes.RankingEntry

export type BlessingBonuses = {
	flatAtk: number,
	flatHp: number,
	flatBlock: number,
	pctAtk: number,
	pctHp: number,
	critChance: number,
}

export type CodexBonuses = {
	pctAtk: number,
	pctHp: number,
}

export type TowerReward = {
	coins: number,
	gems: number,
	classGems: number,
	bonusTickets: number,
	isBoss: boolean,
}

local Phase5Engine = {}

local function makeEmptySlot(): BlessingSlot
	return {
		stat = "atk",
		value = 0,
		rarity = "Common",
		locked = false,
	}
end

local function makeEmptyPreset(): BlessingPreset
	local slots: { BlessingSlot } = {}
	for i = 1, Phase5Catalog.BLESSING_SLOT_COUNT do
		slots[i] = makeEmptySlot()
	end
	return { slots = slots }
end

function Phase5Engine.getOrCreateHeroBlessing(profile: PlayerProfile, heroId: string): HeroBlessingState
	local existing = profile.heroBlessings[heroId]
	if existing ~= nil then
		-- Guarantee 3 presets and 5 slots per preset
		while #existing.presets < Phase5Catalog.BLESSING_PRESETS_PER_HERO do
			table.insert(existing.presets, makeEmptyPreset())
		end
		for p = 1, #existing.presets do
			while #existing.presets[p].slots < Phase5Catalog.BLESSING_SLOT_COUNT do
				table.insert(existing.presets[p].slots, makeEmptySlot())
			end
		end
		existing.activePreset = math.clamp(existing.activePreset or 1, 1, Phase5Catalog.BLESSING_PRESETS_PER_HERO)
		return existing
	end

	local created: HeroBlessingState = {
		activePreset = 1,
		presets = {
			makeEmptyPreset(),
			makeEmptyPreset(),
			makeEmptyPreset(),
		},
	}
	profile.heroBlessings[heroId] = created
	return created
end

function Phase5Engine.computeBlessingBonuses(profile: PlayerProfile): BlessingBonuses
	local out: BlessingBonuses = {
		flatAtk = 0,
		flatHp = 0,
		flatBlock = 0,
		pctAtk = 0,
		pctHp = 0,
		critChance = 0,
	}
	local preset = profile.presets[profile.activePresetIndex] or profile.presets[1]
	local heroId = if preset ~= nil then preset.heroId else "fighter"
	local heroBlessing = profile.heroBlessings[heroId]
	if heroBlessing == nil then
		return out
	end
	local bPreset = heroBlessing.presets[heroBlessing.activePreset]
	if bPreset == nil then
		return out
	end
	for i = 1, #bPreset.slots do
		local s = bPreset.slots[i]
		if s.value > 0 then
			if s.stat == "atk" then
				out.flatAtk += s.value
			elseif s.stat == "hp" then
				out.flatHp += s.value
			elseif s.stat == "block" then
				out.flatBlock += s.value
			elseif s.stat == "pctAtk" then
				out.pctAtk += s.value / 100
			elseif s.stat == "pctHp" then
				out.pctHp += s.value / 100
			elseif s.stat == "critChance" then
				out.critChance += s.value / 100
			end
		end
	end
	return out
end

function Phase5Engine.getBlessingRollCost(preset: BlessingPreset): (number, number, number)
	local lockedCount = 0
	for i = 1, #preset.slots do
		if preset.slots[i].locked then
			lockedCount += 1
		end
	end
	local gemCost = Phase5Catalog.BLESSING_ROLL_CLASS_GEMS
	local sealCost = lockedCount * Phase5Catalog.BLESSING_SEAL_STONE_PER_LOCK
	return gemCost, sealCost, lockedCount
end

-- Deterministic-friendly roll: caller supplies rngFloat() -> [0, 1)
function Phase5Engine.rollBlessingPreset(
	profile: PlayerProfile,
	heroId: string,
	rngFloat: () -> number
): (boolean, string)
	local state = Phase5Engine.getOrCreateHeroBlessing(profile, heroId)
	local preset = state.presets[state.activePreset]
	local gemCost, sealCost, lockedCount = Phase5Engine.getBlessingRollCost(preset)

	if lockedCount >= Phase5Catalog.BLESSING_SLOT_COUNT then
		return false, "All 5 slots are locked"
	end
	if profile.classGems < gemCost then
		return false, string.format("Need %d Class Gems", gemCost)
	end
	if profile.sealStones < sealCost then
		return false, string.format("Need %d Seal Stones", sealCost)
	end

	profile.classGems -= gemCost
	profile.sealStones -= sealCost

	local lvScale = 1 + (math.clamp(profile.blessingLevel, 1, Phase5Catalog.BLESSING_MAX_LEVEL) - 1) * 0.18
	local pool = Phase5Catalog.BlessingStatPool
	local rarities = Phase5Catalog.BlessingRarities

	for i = 1, #preset.slots do
		local slot = preset.slots[i]
		if not slot.locked then
			-- Pick rarity by weight
			local roll = rngFloat() * 100
			local acc = 0
			local pickedRarity = rarities[1]
			for r = 1, #rarities do
				acc += rarities[r].weight
				if roll <= acc then
					pickedRarity = rarities[r]
					break
				end
			end
			-- Pick stat uniformly
			local sIdx = math.clamp(math.floor(rngFloat() * #pool) + 1, 1, #pool)
			local statDef = pool[sIdx]
			slot.stat = statDef.stat
			slot.rarity = pickedRarity.name
			slot.value = math.max(1, math.round(statDef.baseValue * pickedRarity.mult * lvScale))
		end
	end

	-- Advance blessing XP & level (capped at Lv.9)
	if profile.blessingLevel < Phase5Catalog.BLESSING_MAX_LEVEL then
		profile.blessingXp += 10
		while
			profile.blessingLevel < Phase5Catalog.BLESSING_MAX_LEVEL
			and profile.blessingXp >= Phase5Catalog.BLESSING_XP_PER_LEVEL
		do
			profile.blessingXp -= Phase5Catalog.BLESSING_XP_PER_LEVEL
			profile.blessingLevel += 1
		end
	end

	return true, string.format("Rolled Blessing (LV.%d)", profile.blessingLevel)
end

function Phase5Engine.isCodexSetComplete(profile: PlayerProfile, setId: string): boolean
	local setDef = Phase5Catalog.getCodexSet(setId)
	if setDef == nil then
		return false
	end
	for i = 1, #setDef.itemIds do
		if not profile.discoveredCodexIds[setDef.itemIds[i]] then
			return false
		end
	end
	return true
end

function Phase5Engine.computeCodexBonuses(profile: PlayerProfile): CodexBonuses
	local pctAtk = 0
	local pctHp = 0
	for i = 1, #Phase5Catalog.CodexSets do
		local s = Phase5Catalog.CodexSets[i]
		if profile.claimedCodexSets[s.id] then
			pctAtk += s.bonusPctAtk / 100
			pctHp += s.bonusPctHp / 100
		end
	end
	return {
		pctAtk = pctAtk,
		pctHp = pctHp,
	}
end

function Phase5Engine.computeArenaEloDelta(playerRating: number, opponentRating: number, didWin: boolean): number
	local expected = 1 / (1 + 10 ^ ((opponentRating - playerRating) / 400))
	local score = if didWin then 1.0 else 0.0
	local delta = math.round(32 * (score - expected))
	if didWin and delta < 10 then
		return 10
	elseif not didWin and delta > -8 then
		return -8
	end
	return delta
end

function Phase5Engine.computeTowerReward(floor: number): TowerReward
	local cfg = Phase5Catalog.getFloorConfig(floor)
	return {
		coins = cfg.rewardCoins,
		gems = cfg.rewardGems,
		classGems = cfg.rewardClassGems,
		bonusTickets = cfg.bonusTickets,
		isBoss = cfg.isBoss,
	}
end

-- Shadow-Ban rule: shadow-banned players see themselves, but all other players never see them.
function Phase5Engine.filterVisibleRankings(
	entries: { RankingEntry },
	viewerUserId: number,
	limit: number?
): { RankingEntry }
	local maxCount = limit or Phase5Catalog.RANKING_MAX_VISIBLE
	local out: { RankingEntry } = {}
	for i = 1, #entries do
		local e = entries[i]
		if not e.shadowBanned or e.userId == viewerUserId then
			table.insert(out, e)
			if #out >= maxCount then
				break
			end
		end
	end
	return out
end

function Phase5Engine.validateAntiCheatSanity(entry: {
	cp: number,
	bestChapter: number,
	bestRound: number,
	towerFloor: number,
}): boolean
	if entry.cp < 0 or entry.cp > 100000000 then
		return false
	end
	if entry.bestChapter < 1 or entry.bestRound < 1 or entry.bestRound > 12 then
		return false
	end
	if entry.towerFloor < 1 or entry.towerFloor > Phase5Catalog.TOWER_TOTAL_FLOORS + 1 then
		return false
	end
	return true
end

return table.freeze(Phase5Engine)
