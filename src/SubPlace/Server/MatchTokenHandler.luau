--!strict
-- SubPlace Multi-Place Type B Token Verification, Full Checkpoint Persistence & Reward Return.
-- NEVER trust raw TeleportData. Always verify Snapshot.userId == player.UserId against MemoryStoreService.
-- Atomically marks token "CONSUMED", persists full ActiveRunState checkpoint on every change and disconnect
-- (never clearing on disconnect!), and writes idempotent reward inbox entries when a run genuinely finishes.

local DataStoreService = game:GetService("DataStoreService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ProfileTypes = require(Shared.Types.ProfileTypes)
local HandoffSecurity = require(Shared.Engine.HandoffSecurity)

type MatchSnapshot = ProfileTypes.MatchSnapshot
type ActiveRunState = ProfileTypes.ActiveRunState

local MATCH_TOKEN_MAP = "MatchTokens_v1"
local ACTIVE_RUN_MAP = "ActiveRuns_v1"
local REWARD_INBOX_STORE = "MatchRewardInbox_v1"
local ACTIVE_RUN_TTL_SEC = 2100 -- 35 minutes (spec: 30-45 min)
local LOBBY_PLACE_ID = 0 -- Set published Lobby PlaceId when deploying live
local MAX_INBOX_ENTRIES = 10

local verifiedSessions: { [number]: MatchSnapshot } = {}
local activeRunStates: { [number]: ActiveRunState } = {}
local finalizedTokens: { [string]: boolean } = {}

local MatchTokenHandler = {}

local function isOfflineStudio(): boolean
	return RunService:IsStudio() and game.GameId == 0
end

function MatchTokenHandler.VerifyAndConsume(player: Player): (boolean, MatchSnapshot?)
	local userId = player.UserId
	local joinData = player:GetJoinData()
	local teleportData = if typeof(joinData) == "table" then joinData.TeleportData else nil
	local rawToken = if typeof(teleportData) == "table" then teleportData.MatchToken else nil

	-- Automatic Studio Play Solo fallback when launched directly without Lobby teleport
	if isOfflineStudio() or (RunService:IsStudio() and (typeof(rawToken) ~= "string" or rawToken == "")) then
		local fallback: MatchSnapshot = {
			token = "studio_solo_" .. tostring(userId),
			userId = userId,
			chapterId = 1,
			round = 1,
			heroId = "fighter",
			backpackTier = "Base",
			presetIndex = 1,
			isPractice = false,
			baseMaxHp = 1800,
			baseTotalAtk = 120,
			baseInitialBlock = 150,
			bonusCritChance = 0.08,
			gemsBalance = 500,
			speed3xUnlocked = false,
			status = "CONSUMED",
			createdAt = os.time(),
		}
		verifiedSessions[userId] = fallback
		print(string.format("[MatchTokenHandler] Studio fallback verified for %s (%d)", player.Name, userId))
		return true, fallback
	end

	if typeof(rawToken) ~= "string" or rawToken == "" then
		warn(string.format("[MatchTokenHandler] Missing MatchToken for %d", userId))
		return false, nil
	end

	-- Strict MemoryStore verification + atomic CONSUMED mark
	local verifiedSnapshot: MatchSnapshot? = nil
	local rejectedReason = "Lookup failed"
	local ok, err = pcall(function()
		local map = MemoryStoreService:GetSortedMap(MATCH_TOKEN_MAP)
		map:UpdateAsync(rawToken, function(existing: any)
			if typeof(existing) ~= "table" then
				rejectedReason = "Token not found or expired"
				return nil
			end
			-- CRITICAL SECURITY CHECK: Snapshot.userId MUST match player.UserId
			if existing.userId ~= userId then
				rejectedReason = "UserId mismatch"
				return nil
			end
			if existing.status == "CONSUMED" then
				rejectedReason = "Token already consumed"
				return nil
			end
			existing.status = "CONSUMED"
			verifiedSnapshot = existing :: MatchSnapshot
			return existing
		end, 120)
	end)

	if not ok or verifiedSnapshot == nil then
		warn(
			string.format(
				"[MatchTokenHandler] Token rejected for %d (%s, err=%s)",
				userId,
				rejectedReason,
				tostring(err)
			)
		)
		return false, nil
	end

	verifiedSessions[userId] = verifiedSnapshot
	return true, verifiedSnapshot
end

function MatchTokenHandler.SaveFullCheckpoint(player: Player, checkpoint: ActiveRunState)
	local userId = player.UserId
	activeRunStates[userId] = checkpoint

	if isOfflineStudio() then
		return
	end
	pcall(function()
		local map = MemoryStoreService:GetSortedMap(ACTIVE_RUN_MAP)
		map:SetAsync("run_" .. tostring(userId), checkpoint, ACTIVE_RUN_TTL_SEC)
	end)
end

function MatchTokenHandler.SaveActiveRun(
	player: Player,
	round: number,
	hearts: number,
	gold: number,
	rerollCount: number
)
	local snap = verifiedSessions[player.UserId]
	local active: ActiveRunState = {
		matchId = if snap ~= nil then snap.token else "unknown",
		userId = player.UserId,
		chapterId = if snap ~= nil then snap.chapterId else 1,
		round = round,
		hearts = hearts,
		gold = gold,
		rerollCount = rerollCount,
		updatedAt = os.time(),
	}
	MatchTokenHandler.SaveFullCheckpoint(player, active)
end

function MatchTokenHandler.ClearActiveRun(player: Player)
	local userId = player.UserId
	activeRunStates[userId] = nil
	verifiedSessions[userId] = nil

	if isOfflineStudio() then
		return
	end
	pcall(function()
		local map = MemoryStoreService:GetSortedMap(ACTIVE_RUN_MAP)
		map:RemoveAsync("run_" .. tostring(userId))
	end)
end

function MatchTokenHandler.ReleaseInMemoryOnly(player: Player)
	local userId = player.UserId
	activeRunStates[userId] = nil
	verifiedSessions[userId] = nil
end

function MatchTokenHandler.FinalizeRunAndReturn(
	player: Player,
	outcome: HandoffSecurity.RunOutcome,
	roundReached: number,
	reviveGemsSpent: number
): boolean
	local userId = player.UserId
	local snap = verifiedSessions[userId]
	local token = if snap ~= nil then snap.token else "unknown"
	local isPractice = snap ~= nil and snap.isPractice == true
	local rewards = HandoffSecurity.computeRunRewards(outcome, roundReached, isPractice, reviveGemsSpent)

	local wroteInbox = true
	if token ~= "unknown" and not finalizedTokens[token] then
		if not isOfflineStudio() then
			local ok, err = pcall(function()
				local store = DataStoreService:GetDataStore(REWARD_INBOX_STORE)
				store:UpdateAsync("rew_" .. tostring(userId), function(existing: any)
					local list: { any } = if typeof(existing) == "table" then existing else {}
					for i = 1, #list do
						if typeof(list[i]) == "table" and list[i].matchId == token then
							return list
						end
					end
					table.insert(list, {
						matchId = token,
						userId = userId,
						rewardDelta = rewards,
						outcome = outcome,
						ts = os.time(),
					})
					while #list > MAX_INBOX_ENTRIES do
						table.remove(list, 1)
					end
					return list
				end)
			end)
			if not ok then
				wroteInbox = false
				warn(string.format("[MatchTokenHandler] Reward inbox write failed for %d: %s", userId, tostring(err)))
			else
				finalizedTokens[token] = true
			end
		else
			finalizedTokens[token] = true
			print(
				string.format(
					"[MatchTokenHandler] Studio finalized %s (R%d): +%dC +%dG +%dS (spent %dG)",
					outcome,
					roundReached,
					rewards.coins,
					rewards.gems,
					rewards.enhanceStones,
					rewards.gemsSpent
				)
			)
		end
	end

	MatchTokenHandler.ClearActiveRun(player)

	if LOBBY_PLACE_ID > 0 and not RunService:IsStudio() and player.Parent ~= nil then
		pcall(function()
			TeleportService:TeleportAsync(LOBBY_PLACE_ID, { player })
		end)
	end

	return wroteInbox
end

function MatchTokenHandler.GetVerifiedSnapshot(player: Player): MatchSnapshot?
	return verifiedSessions[player.UserId]
end

function MatchTokenHandler.PersistAllOnClose()
	if isOfflineStudio() then
		return
	end
	for userId, active in activeRunStates do
		pcall(function()
			local map = MemoryStoreService:GetSortedMap(ACTIVE_RUN_MAP)
			map:SetAsync("run_" .. tostring(userId), active, ACTIVE_RUN_TTL_SEC)
		end)
	end
end

return MatchTokenHandler
