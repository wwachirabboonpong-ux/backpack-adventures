--!strict
-- Phase 5 Async PvP Arena Service (Lobby Authority):
-- Server-Minted Snapshots, Packed Bucket Storage (15-20 builds per key) with 60s RAM Cache,
-- Studio seeded 16-opponent pool, real deterministic CombatSimulator fight resolution,
-- and Arena Shop.

local MemoryStoreService = game:GetService("MemoryStoreService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Deck = require(Shared.Engine.DeckMigration)
local Bags = require(Shared.Configs.BackpackTiers)
local ItemCatalog = require(Shared.Configs.ItemCatalog)
local MetaCatalog = require(Shared.Configs.MetaCatalog)
local Phase5Catalog = require(Shared.Configs.Phase5Catalog)
local BoardCompiler = require(Shared.Engine.BoardCompiler)
local CombatSimulator = require(Shared.Engine.CombatSimulator)
local HandoffSecurity = require(Shared.Engine.HandoffSecurity)
local Phase5Engine = require(Shared.Engine.Phase5Engine)
local StaminaMath = require(Shared.Engine.StaminaMath)
local ProfileTypes = require(Shared.Types.ProfileTypes)
local ItemSchema = require(Shared.Types.ItemSchema)
local CombatTypes = require(Shared.Types.CombatTypes)

local ProfileManager = require(script.Parent.ProfileManager)

type ArenaSnapshot = ProfileTypes.ArenaSnapshot
type PlayerProfile = ProfileTypes.PlayerProfile
type ItemInstance = ItemSchema.ItemInstance
type CombatantStats = CombatTypes.CombatantStats

export type ActionResult = {
	ok: boolean,
	message: string,
}

local BUCKET_MAP_NAME = "ArenaSnapshots_v1"
local BUCKET_TTL_SEC = 86400

local bucketCache: { [string]: { fetchedAt: number, snapshots: { ArenaSnapshot } } } = {}
local lastFightResultByUser: { [number]: string } = {}

local ArenaService = {}

local function isOfflineStudio(): boolean
	return RunService:IsStudio() and game.GameId == 0
end

local function bucketKeyForRating(rating: number): string
	local band = math.floor(math.max(0, rating) / 200)
	return "bucket_" .. tostring(band)
end

local function classForHero(heroId: string): string
	local def = MetaCatalog.HeroById[heroId]
	return if def ~= nil then def.heroClass else "Warrior"
end

local function buildSeededOpponents(): { ArenaSnapshot }
	local names = {
		"IronVanguard",
		"SwiftArrow",
		"PyroScribe",
		"BagTactician",
		"ShieldBearer",
		"VenomScout",
		"FrostCaster",
		"BladeSmith",
		"ThornKnight",
		"RuneSeeker",
		"EmberArcher",
		"OakGuardian",
		"GoldMerchant",
		"PixelRogue",
		"StormWizard",
		"SteelWarden",
	}
	local heroes = { "fighter", "scout", "apprentice", "berserker", "venom_archer", "pyromancer" }
	local list: { ArenaSnapshot } = {}
	local now = os.time()
	for i = 1, #names do
		local heroId = heroes[((i - 1) % #heroes) + 1]
		local rating = 900 + i * 22
		local maxHp = 950 + i * 95
		local totalAtk = 72 + i * 9
		local initialBlock = 70 + i * 16
		local cp = math.round(0.45 * maxHp + 2.8 * totalAtk + 0.60 * initialBlock)
		local tierId = if i >= 12 then "Rare" else "Base"
		local items = HandoffSecurity.buildClassArenaLoadout(classForHero(heroId), i >= 8, "seed_" .. tostring(i))
		table.insert(list, {
			snapshotId = "seed_snap_" .. tostring(i),
			userId = 9000000 + i,
			displayName = names[i],
			heroId = heroId,
			rating = rating,
			cp = cp,
			maxHp = maxHp,
			totalAtk = totalAtk,
			initialBlock = initialBlock,
			tierId = tierId,
			items = items,
			updatedAt = now,
		})
	end
	return list
end

local function getBucketSnapshots(bucketKey: string): { ArenaSnapshot }
	local now = os.clock()
	local cached = bucketCache[bucketKey]
	if cached ~= nil and (now - cached.fetchedAt) < Phase5Catalog.ARENA_CACHE_TTL_SEC then
		return cached.snapshots
	end

	local snapshots: { ArenaSnapshot } = {}
	if not isOfflineStudio() then
		local ok, raw = pcall(function()
			local map = MemoryStoreService:GetSortedMap(BUCKET_MAP_NAME)
			return map:GetAsync(bucketKey)
		end)
		if ok and typeof(raw) == "table" then
			snapshots = raw :: { ArenaSnapshot }
		end
	end

	if #snapshots == 0 then
		snapshots = buildSeededOpponents()
	end

	bucketCache[bucketKey] = {
		fetchedAt = now,
		snapshots = snapshots,
	}
	return snapshots
end

function ArenaService.MintSnapshot(player: Player): ArenaSnapshot?
	local profile = ProfileManager.GetProfile(player)
	if profile == nil then
		return nil
	end
	local stats = StaminaMath.computeMetaStats(profile)
	local preset = profile.presets[profile.activePresetIndex] or profile.presets[1]
	local heroId = if preset ~= nil then preset.heroId else "fighter"
	local pItems, pTierId = HandoffSecurity.buildArenaLoadoutForProfile(profile, "sn_" .. tostring(player.UserId))

	local snap: ArenaSnapshot = {
		snapshotId = string.format("sn_%d_%d", player.UserId, os.time()),
		userId = player.UserId,
		displayName = player.Name,
		heroId = heroId,
		rating = profile.arenaRating,
		cp = stats.cp,
		maxHp = stats.maxHp,
		totalAtk = stats.totalAtk,
		initialBlock = stats.initialBlock,
		tierId = pTierId,
		items = pItems,
		updatedAt = os.time(),
	}

	local key = bucketKeyForRating(profile.arenaRating)
	local bucket = table.clone(getBucketSnapshots(key))
	local replaced = false
	for i = 1, #bucket do
		if bucket[i].userId == player.UserId then
			bucket[i] = snap
			replaced = true
			break
		end
	end
	if not replaced then
		table.insert(bucket, snap)
		while #bucket > Phase5Catalog.ARENA_PACK_BUCKET_MAX do
			table.remove(bucket, 1)
		end
	end

	bucketCache[key] = {
		fetchedAt = os.clock(),
		snapshots = bucket,
	}

	if not isOfflineStudio() then
		pcall(function()
			local map = MemoryStoreService:GetSortedMap(BUCKET_MAP_NAME)
			map:SetAsync(key, bucket, BUCKET_TTL_SEC)
		end)
	end

	return snap
end

local function refreshDailyTickets(profile: PlayerProfile, nowSec: number)
	local today = math.floor(nowSec / 86400)
	if profile.arenaDayKey ~= today then
		profile.arenaDayKey = today
		profile.arenaTickets = math.max(profile.arenaTickets, Phase5Catalog.ARENA_DAILY_TICKETS)
	end
end

function ArenaService.GetOpponents(player: Player): { ArenaSnapshot }
	local profile = ProfileManager.GetProfile(player)
	if profile == nil then
		return {}
	end
	local bucket = getBucketSnapshots(bucketKeyForRating(profile.arenaRating))
	local candidates: { ArenaSnapshot } = {}
	for i = 1, #bucket do
		if bucket[i].userId ~= player.UserId then
			table.insert(candidates, bucket[i])
		end
	end
	table.sort(candidates, function(a, b)
		return math.abs(a.rating - profile.arenaRating) < math.abs(b.rating - profile.arenaRating)
	end)
	local out: { ArenaSnapshot } = {}
	for i = 1, math.min(3, #candidates) do
		table.insert(out, candidates[i])
	end
	return out
end

function ArenaService.GetLastResult(player: Player): string?
	return lastFightResultByUser[player.UserId]
end

function ArenaService.FightOpponent(player: Player, snapshotId: any): ActionResult
	local profile = ProfileManager.GetProfile(player)
	if profile == nil or ProfileManager.IsReadOnly(player) then
		return { ok = false, message = "Profile unavailable" }
	end
	if typeof(snapshotId) ~= "string" then
		return { ok = false, message = "Invalid opponent" }
	end

	refreshDailyTickets(profile, os.time())
	if profile.arenaTickets <= 0 then
		return { ok = false, message = "No Arena tickets left" }
	end

	local bucket = getBucketSnapshots(bucketKeyForRating(profile.arenaRating))
	local opp: ArenaSnapshot? = nil
	for i = 1, #bucket do
		if bucket[i].snapshotId == snapshotId and bucket[i].userId ~= player.UserId then
			opp = bucket[i]
			break
		end
	end
	if opp == nil then
		return { ok = false, message = "Opponent snapshot expired" }
	end

	profile.arenaTickets -= 1
	local pMeta = StaminaMath.computeMetaStats(profile)
	local bBonus = Phase5Engine.computeBlessingBonuses(profile)

	local pStats: CombatantStats = {
		maxHp = pMeta.maxHp,
		totalAtk = pMeta.totalAtk,
		initialBlock = pMeta.initialBlock,
		bonusCritChance = 0.05 + bBonus.critChance,
		bonusCritDmg = 0,
		dmgReduction = 0,
		additionalDmg = 0,
		finalDmgMult = 1,
	}
	local eStats: CombatantStats = {
		maxHp = opp.maxHp,
		totalAtk = opp.totalAtk,
		initialBlock = opp.initialBlock,
		bonusCritChance = 0.05,
		bonusCritDmg = 0,
		dmgReduction = 0,
		additionalDmg = 0,
		finalDmgMult = 1,
	}

	local pItems, pTierId = HandoffSecurity.buildArenaLoadoutForProfile(profile, "pa")
	local eItems: { ItemInstance } = if typeof(opp.items) == "table" and #(opp.items :: any) > 0
		then opp.items :: { ItemInstance }
		else HandoffSecurity.buildClassArenaLoadout(classForHero(opp.heroId), opp.rating >= 1050, "ea")

	-- Old snapshots can contain retired IDs. Work on copies so cached opponents stay immutable.
	eItems = table.clone(eItems)
	for i, item in eItems do
		eItems[i] = table.clone(item)
	end
	Deck.restore(eItems, Bags.fromSave(opp.tierId))
	local pState = BoardCompiler.compile({
		id = player.Name,
		isPlayer = true,
		stats = pStats,
		items = pItems,
		configs = ItemCatalog.ById,
		tierId = pTierId :: any,
		isEnemyGrid = false,
	})
	local eState = BoardCompiler.compile({
		id = opp.displayName,
		isPlayer = false,
		stats = eStats,
		items = eItems,
		configs = ItemCatalog.ById,
		tierId = Bags.fromSave(opp.tierId),
		isEnemyGrid = false,
	})

	local seed = bit32.bxor(player.UserId, os.time() + opp.userId)
	local out = CombatSimulator.simulate(pState, eState, {
		seed = seed,
		timeoutPolicy = "CompareHPPercent",
		recordLog = false,
	})

	local didWin = out.result.winner == "Player"
	local eloDelta = Phase5Engine.computeArenaEloDelta(profile.arenaRating, opp.rating, didWin)
	profile.arenaRating = math.max(0, profile.arenaRating + eloDelta)
	local tokenGain = if didWin then 35 else 15
	profile.arenaTokens += tokenGain

	ArenaService.MintSnapshot(player)
	ProfileManager.SaveImmediate(player, false)

	local summary = string.format(
		"%s vs %s (%+d ELO, +%d Tokens)",
		if didWin then "WIN" else "LOSS",
		opp.displayName,
		eloDelta,
		tokenGain
	)
	lastFightResultByUser[player.UserId] = summary
	return { ok = true, message = summary }
end

function ArenaService.BuyArenaShopItem(player: Player, itemId: any): ActionResult
	local profile = ProfileManager.GetProfile(player)
	if profile == nil or ProfileManager.IsReadOnly(player) then
		return { ok = false, message = "Profile unavailable" }
	end
	if typeof(itemId) ~= "string" then
		return { ok = false, message = "Invalid shop item" }
	end
	local def = Phase5Catalog.getArenaShopItem(itemId)
	if def == nil then
		return { ok = false, message = "Unknown Arena item" }
	end
	if profile.arenaTokens < def.costTokens then
		return { ok = false, message = string.format("Need %d Tokens", def.costTokens) }
	end

	profile.arenaTokens -= def.costTokens
	if def.rewardKind == "enhanceStones" then
		profile.enhanceStones += def.amount
	elseif def.rewardKind == "blueprints" then
		profile.blueprints += def.amount
	elseif def.rewardKind == "petTreats" then
		profile.petTreats += def.amount
	elseif def.rewardKind == "classGems" then
		profile.classGems += def.amount
	elseif def.rewardKind == "sealStones" then
		profile.sealStones += def.amount
	elseif def.rewardKind == "legendaryKey" then
		profile.keys.legendary = (profile.keys.legendary or 0) + def.amount
	end

	ProfileManager.SaveImmediate(player, false)
	return { ok = true, message = "Bought " .. def.name }
end

function ArenaService.ClearPlayer(player: Player)
	lastFightResultByUser[player.UserId] = nil
end

return ArenaService
