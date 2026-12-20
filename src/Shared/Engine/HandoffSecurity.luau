--!strict
-- Pure-Luau Multi-Place Type B Security, Entitlement, Transactional Reward & Receipt Engine.
-- Zero Roblox globals so headless Lune tests can validate every P0 invariant.

local MetaCatalog = require("../Configs/MetaCatalog")
local ProfileTypes = require("../Types/ProfileTypes")
local ProfileMigrations = require("./ProfileMigrations")
local StaminaMath = require("./StaminaMath")

type PlayerProfile = ProfileTypes.PlayerProfile

export type BridgeMode = "Mock" | "Live" | "Blocked"
export type RunOutcome = "Victory" | "Defeat" | "Abandon"
export type ReceiptDecision = "PurchaseGranted" | "NotProcessedYet"

export type RunRewardDelta = {
	coins: number,
	gems: number,
	enhanceStones: number,
	petTreats: number?,
	bestChapter: number,
	bestRound: number,
	gemsSpent: number,
	energyRefund: number,
}

local TIER_RANK: { [string]: number } = table.freeze({
	Base = 1,
	Rare = 2,
	Legendary = 3,
})

local HandoffSecurity = {
	REVIVE_GEM_COST = 100,
}

local function cloneStringList(list: { string }): { string }
	local copy: { string } = table.create(#list)
	for i = 1, #list do
		copy[i] = list[i]
	end
	return copy
end

function HandoffSecurity.resolveBridgeMode(isStudio: boolean, subplaceId: number): BridgeMode
	if isStudio then
		return "Mock"
	end
	if typeof(subplaceId) == "number" and subplaceId > 0 then
		return "Live"
	end
	return "Blocked"
end

function HandoffSecurity.isTierAllowed(requestedTier: string, unlockedTier: string, isStudio: boolean): boolean
	local reqRank = TIER_RANK[requestedTier]
	if reqRank == nil then
		return false
	end
	if isStudio then
		return true
	end
	local unlockedRank = TIER_RANK[if unlockedTier == "Epic" then "Legendary" else unlockedTier] or 1
	return reqRank <= unlockedRank
end

function HandoffSecurity.canAffordRevive(gemsAvailable: number, reviveUsed: boolean): (boolean, string?)
	if reviveUsed then
		return false, "Revive already used"
	end
	if typeof(gemsAvailable) ~= "number" or gemsAvailable < HandoffSecurity.REVIVE_GEM_COST then
		return false, string.format("Need %d Gems to revive", HandoffSecurity.REVIVE_GEM_COST)
	end
	return true, nil
end

function HandoffSecurity.shouldRefundPendingMatch(
	tokenConsumedInMemoryStore: boolean,
	hasMatchingActiveRun: boolean,
	alreadyProcessedMatch: boolean
): boolean
	return not tokenConsumedInMemoryStore and not hasMatchingActiveRun and not alreadyProcessedMatch
end

function HandoffSecurity.computeRunRewards(
	outcome: RunOutcome,
	roundReached: number,
	isPractice: boolean,
	reviveGemsSpent: number
): RunRewardDelta
	local safeRound = math.max(1, math.floor(roundReached))
	local safeSpent = math.max(0, math.floor(reviveGemsSpent))
	local refund = if outcome == "Abandon" and safeRound == 1 and not isPractice then StaminaMath.QUIT_R1_REFUND else 0
	if isPractice then
		return {
			coins = 0,
			gems = 0,
			enhanceStones = 0,
			petTreats = 0,
			bestChapter = 1,
			bestRound = safeRound,
			gemsSpent = safeSpent,
			energyRefund = 0,
		}
	end
	local winBonusCoins = if outcome == "Victory" then 180 else 0
	local winBonusGems = if outcome == "Victory" then 15 else 0
	local winBonusStones = if outcome == "Victory" then 2 else 0
	return {
		coins = safeRound * 60 + winBonusCoins,
		gems = math.floor(safeRound / 2) * 5 + winBonusGems,
		enhanceStones = math.floor(safeRound / 3) + winBonusStones,
		petTreats = 0,
		bestChapter = 1,
		bestRound = safeRound,
		gemsSpent = safeSpent,
		energyRefund = refund,
	}
end

function HandoffSecurity.restoreUidCounter(run: ProfileTypes.ActiveRunState): number
	-- Older checkpoints only have the surviving items. Never reuse a live UID.
	local counter = run.nextUidCounter or 0
	for _, item in run.items or {} do
		local suffix = string.match(item.uid, "^it_(%d+)$")
		counter = math.max(counter, tonumber(suffix) or 0)
	end
	return counter
end

function HandoffSecurity.recoveryDelta(run: ProfileTypes.ActiveRunState): RunRewardDelta
	-- Missing mode on legacy checkpoints is not proof of a paid entry.
	local practice = run.isPractice ~= false
	if run.pendingOutcome then
		return HandoffSecurity.computeRunRewards(run.pendingOutcome, run.round, practice, run.reviveGemsSpent or 0)
	end
	return {
		coins = 0,
		gems = 0,
		enhanceStones = 0,
		bestChapter = 0,
		bestRound = 0,
		energyRefund = if run.round == 1 and not practice then StaminaMath.QUIT_R1_REFUND else 0,
		gemsSpent = run.reviveGemsSpent or 0,
	}
end

function HandoffSecurity.pruneInbox(existing: any, handled: { [string]: boolean }): { any }?
	if typeof(existing) ~= "table" then
		return nil
	end
	local remaining = {}
	for i = 1, #existing do
		local entry = existing[i]
		if typeof(entry) ~= "table" or typeof(entry.matchId) ~= "string" or not handled[entry.matchId] then
			table.insert(remaining, entry)
		end
	end
	-- Returning nil would cancel UpdateAsync, leaving the old inbox intact.
	return remaining
end

function HandoffSecurity.applyMatchRewardTransactional(
	profile: PlayerProfile,
	matchId: string,
	rewardDelta: any,
	saveFn: () -> boolean
): boolean
	if typeof(matchId) ~= "string" or matchId == "" then
		return false
	end
	if ProfileMigrations.hasInRingBuffer(profile.processedMatchIds, matchId) then
		return false
	end

	-- Snapshot mutable fields so save failures roll back atomically
	local snapCoins = profile.coins
	local snapGems = profile.gems
	local snapEnergy = profile.energy
	local snapStones = profile.enhanceStones
	local snapTreats = profile.petTreats
	local snapBestChapter = profile.bestChapter
	local snapBestRound = profile.bestRound
	local snapMatchIds = cloneStringList(profile.processedMatchIds)

	ProfileMigrations.pushRingBuffer(profile.processedMatchIds, matchId, ProfileMigrations.MATCH_BUFFER_CAP)

	if typeof(rewardDelta) == "table" then
		if typeof(rewardDelta.gemsSpent) == "number" and rewardDelta.gemsSpent > 0 then
			profile.gems = math.max(0, profile.gems - math.floor(rewardDelta.gemsSpent))
		end
		if typeof(rewardDelta.energyRefund) == "number" and rewardDelta.energyRefund > 0 then
			profile.energy += math.floor(rewardDelta.energyRefund)
		end
		if typeof(rewardDelta.coins) == "number" and rewardDelta.coins > 0 then
			profile.coins += math.floor(rewardDelta.coins)
		end
		if typeof(rewardDelta.gems) == "number" and rewardDelta.gems > 0 then
			profile.gems += math.floor(rewardDelta.gems)
		end
		if typeof(rewardDelta.enhanceStones) == "number" and rewardDelta.enhanceStones > 0 then
			profile.enhanceStones += math.floor(rewardDelta.enhanceStones)
		end
		if typeof(rewardDelta.petTreats) == "number" and rewardDelta.petTreats > 0 then
			profile.petTreats += math.floor(rewardDelta.petTreats)
		end
		if typeof(rewardDelta.bestChapter) == "number" and rewardDelta.bestChapter > profile.bestChapter then
			profile.bestChapter = math.floor(rewardDelta.bestChapter)
		end
		if typeof(rewardDelta.bestRound) == "number" and rewardDelta.bestRound > profile.bestRound then
			profile.bestRound = math.floor(rewardDelta.bestRound)
		end
	end

	local saved = saveFn()
	if not saved then
		profile.coins = snapCoins
		profile.gems = snapGems
		profile.energy = snapEnergy
		profile.enhanceStones = snapStones
		profile.petTreats = snapTreats
		profile.bestChapter = snapBestChapter
		profile.bestRound = snapBestRound
		profile.processedMatchIds = snapMatchIds
		return false
	end
	return true
end

function HandoffSecurity.buildClassArenaLoadout(heroClass: string, upgraded: boolean, prefix: string): { any }
	if heroClass == "Ranger" then
		return {
			{
				uid = prefix .. "_bow",
				configId = if upgraded then "frost_longbow" else "short_bow",
				gridCol = 2,
				gridRow = 2,
				rotation = 0,
				actualPaidPrice = 4,
				isPermanentGear = false,
				inHoldingTray = false,
			},
			{
				uid = prefix .. "_qv",
				configId = if upgraded then "venom_quiver" else "leather_quiver",
				gridCol = 4,
				gridRow = 2,
				rotation = 0,
				actualPaidPrice = 4,
				isPermanentGear = false,
				inHoldingTray = false,
			},
			{
				uid = prefix .. "_sg",
				configId = if upgraded then "chrono_prism" else "quick_crystal",
				gridCol = 5,
				gridRow = 4,
				rotation = 0,
				actualPaidPrice = 3,
				isPermanentGear = false,
				inHoldingTray = false,
			},
		}
	elseif heroClass == "Wizard" then
		return {
			{
				uid = prefix .. "_st",
				configId = if upgraded then "flame_scepter" else "training_staff",
				gridCol = 2,
				gridRow = 2,
				rotation = 0,
				actualPaidPrice = 4,
				isPermanentGear = false,
				inHoldingTray = false,
			},
			{
				uid = prefix .. "_eb",
				configId = if upgraded then "arcane_barrage" else "arcane_bolt",
				gridCol = 3,
				gridRow = 2,
				rotation = 0,
				actualPaidPrice = 4,
				isPermanentGear = false,
				inHoldingTray = false,
			},
			{
				uid = prefix .. "_sc",
				configId = if upgraded then "chrono_prism" else "fire_scroll",
				gridCol = 4,
				gridRow = 4,
				rotation = 0,
				actualPaidPrice = 3,
				isPermanentGear = false,
				inHoldingTray = false,
			},
		}
	end
	return {
		{
			uid = prefix .. "_sw",
			configId = if upgraded then "tempered_longsword" else "training_blade",
			gridCol = 3,
			gridRow = 2,
			rotation = 0,
			actualPaidPrice = 4,
			isPermanentGear = false,
			inHoldingTray = false,
		},
		{
			uid = prefix .. "_bk",
			configId = if upgraded then "spiked_targe" else "oak_buckler",
			gridCol = 5,
			gridRow = 2,
			rotation = 0,
			actualPaidPrice = 4,
			isPermanentGear = false,
			inHoldingTray = false,
		},
		{
			uid = prefix .. "_wh",
			configId = "iron_whetstone",
			gridCol = 2,
			gridRow = 4,
			rotation = 0,
			actualPaidPrice = 2,
			isPermanentGear = false,
			inHoldingTray = false,
		},
	}
end

function HandoffSecurity.buildArenaLoadoutForProfile(profile: PlayerProfile, prefix: string): ({ any }, string)
	local preset = profile.presets[profile.activePresetIndex] or profile.presets[1]
	local heroId = if preset ~= nil then preset.heroId else "fighter"
	local heroDef = MetaCatalog.HeroById[heroId]
	local heroClass = if heroDef ~= nil then heroDef.heroClass else "Warrior"
	local unlockedTier = profile.unlockedBackpackTiers[heroClass] or "Base"
	if TIER_RANK[unlockedTier] == nil then
		unlockedTier = "Base"
	end

	local wpnLv = profile.gearSlotLevels.Weapon or 1
	local shdLv = profile.gearSlotLevels.Shield or 1
	local upgraded = wpnLv >= 5 or shdLv >= 5
	if not upgraded and preset ~= nil and preset.gearUids ~= nil then
		local eqWpnUid = preset.gearUids.Weapon
		local eqShdUid = preset.gearUids.Shield
		for i = 1, #profile.gearInventory do
			local g = profile.gearInventory[i]
			if g.uid == eqWpnUid or g.uid == eqShdUid then
				if g.grade == "Rare" or g.grade == "Epic" or g.grade == "Legendary" or g.grade == "Mythic" then
					upgraded = true
					break
				end
			end
		end
	end

	return HandoffSecurity.buildClassArenaLoadout(heroClass, upgraded, prefix), unlockedTier
end

function HandoffSecurity.applyReceiptTransactional(
	profile: PlayerProfile,
	purchaseId: string,
	productId: number,
	nowSec: number,
	saveFn: () -> boolean,
	catalogOverride: { any }?
): ReceiptDecision
	if typeof(purchaseId) ~= "string" or purchaseId == "" then
		return "NotProcessedYet"
	end
	if ProfileMigrations.hasInRingBuffer(profile.processedPurchaseIds, purchaseId) then
		return "PurchaseGranted"
	end

	local catalog = catalogOverride or MetaCatalog.RobuxCatalog
	local matchedId: string? = nil
	for i = 1, #catalog do
		local prod = catalog[i]
		if prod.productId ~= 0 and prod.productId == productId then
			matchedId = prod.id
			break
		end
	end
	if matchedId == nil then
		return "NotProcessedYet"
	end

	-- Snapshot mutable fields before granting so save failure rolls back cleanly
	local snapGems = profile.gems
	local snapEnergy = profile.energy
	local snapMonthly = profile.monthlyCardExpiresAt
	local snapChapterFund = profile.chapterFundOwned
	local snapPurchaseIds = cloneStringList(profile.processedPurchaseIds)

	if matchedId == "prod_gems_small" then
		profile.gems += 100
	elseif matchedId == "prod_gems_large" then
		profile.gems += 6500
	elseif matchedId == "prod_monthly_card" then
		StaminaMath.extendMonthlyCard(profile, nowSec)
	elseif matchedId == "prod_energy_refill" then
		profile.energy += 30
	elseif matchedId == "prod_chapter_fund" then
		profile.chapterFundOwned = true
	else
		return "NotProcessedYet"
	end

	ProfileMigrations.pushRingBuffer(profile.processedPurchaseIds, purchaseId, ProfileMigrations.PURCHASE_BUFFER_CAP)

	local saved = saveFn()
	if not saved then
		profile.gems = snapGems
		profile.energy = snapEnergy
		profile.monthlyCardExpiresAt = snapMonthly
		profile.chapterFundOwned = snapChapterFund
		profile.processedPurchaseIds = snapPurchaseIds
		return "NotProcessedYet"
	end
	return "PurchaseGranted"
end

return table.freeze(HandoffSecurity)
