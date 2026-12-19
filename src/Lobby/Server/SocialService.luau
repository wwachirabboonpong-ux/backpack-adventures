--!strict
-- Phase 5 Rankings Service: First Clear Rankings + Top 100 Inspect + Shadow-Ban.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Phase5Catalog = require(Shared.Configs.Phase5Catalog)
local Phase5Engine = require(Shared.Engine.Phase5Engine)
local StaminaMath = require(Shared.Engine.StaminaMath)
local ProfileTypes = require(Shared.Types.ProfileTypes)

local ProfileManager = require(script.Parent.ProfileManager)

type RankingEntry = ProfileTypes.RankingEntry

export type ActionResult = {
	ok: boolean,
	message: string,
}

local rankings: { RankingEntry } = {
	{
		userId = 8000001,
		displayName = "BagArchon",
		heroId = "berserker",
		bestChapter = 1,
		bestRound = 12,
		towerFloor = 64,
		cp = 14820,
		shadowBanned = false,
		clearedAt = 1700000100,
	},
	{
		userId = 8000002,
		displayName = "ShadowCheater",
		heroId = "fighter",
		bestChapter = 1,
		bestRound = 12,
		towerFloor = 120,
		cp = 999999,
		shadowBanned = true, -- Hidden from all other viewers via filterVisibleRankings
		clearedAt = 1700000050,
	},
	{
		userId = 8000003,
		displayName = "VenomQueen",
		heroId = "venom_archer",
		bestChapter = 1,
		bestRound = 11,
		towerFloor = 52,
		cp = 11250,
		shadowBanned = false,
		clearedAt = 1700000200,
	},
	{
		userId = 8000004,
		displayName = "FrostSage",
		heroId = "frost_mage",
		bestChapter = 1,
		bestRound = 9,
		towerFloor = 38,
		cp = 8740,
		shadowBanned = false,
		clearedAt = 1700000300,
	},
}

local inspectedByUser: { [number]: RankingEntry? } = {}

local SocialService = {}

local function sortRankings()
	table.sort(rankings, function(a, b)
		if a.bestChapter ~= b.bestChapter then
			return a.bestChapter > b.bestChapter
		end
		if a.bestRound ~= b.bestRound then
			return a.bestRound > b.bestRound
		end
		if a.towerFloor ~= b.towerFloor then
			return a.towerFloor > b.towerFloor
		end
		return a.cp > b.cp
	end)
end

sortRankings()

function SocialService.UpsertPlayerRanking(player: Player)
	local profile = ProfileManager.GetProfile(player)
	if profile == nil then
		return
	end
	local stats = StaminaMath.computeMetaStats(profile)
	local preset = profile.presets[profile.activePresetIndex] or profile.presets[1]
	local heroId = if preset ~= nil then preset.heroId else "fighter"

	local candidate: RankingEntry = {
		userId = player.UserId,
		displayName = player.Name,
		heroId = heroId,
		bestChapter = profile.bestChapter,
		bestRound = profile.bestRound,
		towerFloor = math.max(1, profile.towerFloor - 1),
		cp = stats.cp,
		shadowBanned = profile.shadowBanned,
		clearedAt = os.time(),
	}

	if not Phase5Engine.validateAntiCheatSanity(candidate) then
		candidate.shadowBanned = true
		profile.shadowBanned = true
	end

	local replaced = false
	for i = 1, #rankings do
		if rankings[i].userId == player.UserId then
			rankings[i] = candidate
			replaced = true
			break
		end
	end
	if not replaced then
		table.insert(rankings, candidate)
	end
	sortRankings()
end

function SocialService.GetRankings(player: Player): { RankingEntry }
	return Phase5Engine.filterVisibleRankings(rankings, player.UserId, Phase5Catalog.RANKING_MAX_VISIBLE)
end

function SocialService.InspectRankedPlayer(player: Player, targetUserId: any): ActionResult
	if typeof(targetUserId) ~= "number" then
		inspectedByUser[player.UserId] = nil
		return { ok = false, message = "Invalid player" }
	end
	local visible = SocialService.GetRankings(player)
	for i = 1, #visible do
		if visible[i].userId == targetUserId then
			inspectedByUser[player.UserId] = visible[i]
			return { ok = true, message = "Inspecting " .. visible[i].displayName }
		end
	end
	inspectedByUser[player.UserId] = nil
	return { ok = false, message = "Player not in visible rankings" }
end

function SocialService.GetInspectedEntry(player: Player): RankingEntry?
	return inspectedByUser[player.UserId]
end

function SocialService.SetShadowBan(player: Player, banned: boolean)
	local profile = ProfileManager.GetProfile(player)
	if profile == nil then
		return
	end
	profile.shadowBanned = banned
	for i = 1, #rankings do
		if rankings[i].userId == player.UserId then
			rankings[i].shadowBanned = banned
			break
		end
	end
end

function SocialService.ClearPlayer(player: Player)
	inspectedByUser[player.UserId] = nil
end

return SocialService
