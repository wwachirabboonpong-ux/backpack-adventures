--!strict
-- SubPlace Multi-Place Type B Token Verification & ActiveRunKey Persistence (Read-Only Server).
-- NEVER trust raw TeleportData. Always verify Snapshot.userId == player.UserId against MemoryStoreService.
-- Atomically marks token "CONSUMED" via UpdateAsync, saves ActiveRunKey (TTL 35 min) per round,
-- and provides automatic Studio Play Solo fallback when no live token exists.

local MemoryStoreService = game:GetService("MemoryStoreService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ProfileTypes = require(Shared.Types.ProfileTypes)

type MatchSnapshot = ProfileTypes.MatchSnapshot
type ActiveRunState = ProfileTypes.ActiveRunState

local MATCH_TOKEN_MAP = "MatchTokens_v1"
local ACTIVE_RUN_MAP = "ActiveRuns_v1"
local ACTIVE_RUN_TTL_SEC = 2100 -- 35 minutes (spec: 30-45 min)

local verifiedSessions: { [number]: MatchSnapshot } = {}
local activeRunStates: { [number]: ActiveRunState } = {}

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

function MatchTokenHandler.SaveActiveRun(
	player: Player,
	round: number,
	hearts: number,
	gold: number,
	rerollCount: number
)
	local userId = player.UserId
	local snap = verifiedSessions[userId]
	local active: ActiveRunState = {
		matchId = if snap ~= nil then snap.token else "unknown",
		userId = userId,
		chapterId = if snap ~= nil then snap.chapterId else 1,
		round = round,
		hearts = hearts,
		gold = gold,
		rerollCount = rerollCount,
		updatedAt = os.time(),
	}
	activeRunStates[userId] = active

	if isOfflineStudio() then
		return
	end
	pcall(function()
		local map = MemoryStoreService:GetSortedMap(ACTIVE_RUN_MAP)
		map:SetAsync("run_" .. tostring(userId), active, ACTIVE_RUN_TTL_SEC)
	end)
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
