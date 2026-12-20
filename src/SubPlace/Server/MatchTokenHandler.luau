--!strict
-- SubPlace Multi-Place Type B Token Verification, Full Checkpoint Persistence & Reward Return.
-- NEVER trust raw TeleportData. Always verify Snapshot.userId == player.UserId against MemoryStoreService.
-- Atomically marks token "CONSUMED", persists full ActiveRunState checkpoint on every change and disconnect
-- (never clearing on disconnect!), and sends ProfileStore messages for completed runs.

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
local Deployment = require(Shared.Configs.Deployment)
local ProfileStore = require(game:GetService("ServerScriptService"):WaitForChild("ProfileStore")) :: any
local rewardStore = ProfileStore.New(Deployment.Store, {})
local ACTIVE_RUN_TTL_SEC = 2100 -- 35 minutes (spec: 30-45 min)
local LOBBY_PLACE_ID = Deployment.Lobby

local verifiedSessions: { [number]: MatchSnapshot } = {}
local activeRunStates: { [number]: ActiveRunState } = {}
local writing: { [number]: boolean } = {}

local MatchTokenHandler = {}
local returning: { [Player]: boolean } = {}

function MatchTokenHandler.ReturnToLobby(player: Player)
	if returning[player] or LOBBY_PLACE_ID <= 0 or RunService:IsStudio() or not player.Parent then
		return
	end
	returning[player] = true
	local ok = pcall(function()
		TeleportService:TeleportAsync(LOBBY_PLACE_ID, { player })
	end)
	if not ok then
		returning[player] = nil
	end
end

function MatchTokenHandler.ResetReturn(player: Player)
	returning[player] = nil
end

local function isOfflineStudio(): boolean
	return RunService:IsStudio()
end

function MatchTokenHandler.VerifyAndConsume(player: Player): (boolean, MatchSnapshot?)
	local userId = player.UserId
	local joinData = player:GetJoinData()
	local teleportData = if typeof(joinData) == "table" then joinData.TeleportData else nil
	local rawToken = if typeof(teleportData) == "table" then teleportData.MatchToken else nil

	-- Automatic Studio Play Solo fallback when launched directly without Lobby teleport
	if isOfflineStudio() then
		local kit = require(Shared.Engine.CombatLoadout).build(
			require(Shared.Engine.ProfileMigrations).createDefaultProfile(os.time())
		)
		local fallback: MatchSnapshot = {
			loadout = kit,
			token = "studio_solo_" .. tostring(userId),
			userId = userId,
			chapterId = 1,
			round = 1,
			heroId = "fighter",
			backpackTier = "Base",
			presetIndex = 1,
			isPractice = false,
			baseMaxHp = kit.maxHp,
			baseTotalAtk = kit.totalAtk,
			baseInitialBlock = kit.initialBlock,
			bonusCritChance = kit.crit,
			gemsBalance = 500,
			speed3xUnlocked = false,
			status = "CONSUMED",
			createdAt = os.time(),
		}
		verifiedSessions[userId] = fallback
		print(string.format("[MatchTokenHandler] Studio fallback verified for %s (%d)", player.Name, userId))
		return true, fallback
	end

	if
		not Deployment.ready()
		or game.PlaceId ~= Deployment.SubPlace
		or typeof(rawToken) ~= "string"
		or rawToken == ""
	then
		warn(string.format("[MatchTokenHandler] Missing MatchToken for %d", userId))
		return false, nil
	end

	-- Strict MemoryStore verification + atomic CONSUMED mark
	local verifiedSnapshot: MatchSnapshot? = nil
	local rejectedReason = "Lookup failed"
	local ok, err = pcall(function()
		local map = MemoryStoreService:GetSortedMap(MATCH_TOKEN_MAP)
		map:UpdateAsync(rawToken, function(existing: any)
			verifiedSnapshot = nil
			if typeof(existing) ~= "table" then
				rejectedReason = "Token not found or expired"
				return nil
			end
			-- CRITICAL SECURITY CHECK: Snapshot.userId MUST match player.UserId
			if
				existing.userId ~= userId
				or (
					existing.isResume
					and (
						typeof(existing.resumeState) ~= "table"
						or existing.resumeState.userId ~= userId
						or existing.resumeState.pendingOutcome ~= nil
					)
				)
			then
				rejectedReason = "UserId mismatch"
				return nil
			end
			if existing.token ~= rawToken or existing.status ~= "PENDING" then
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
	if not verifiedSessions[userId] then
		return
	end
	local current = activeRunStates[userId]
	if current and current.pendingOutcome and current ~= checkpoint then
		return
	end
	activeRunStates[userId] = checkpoint

	if isOfflineStudio() then
		return
	end
	local attempts = if checkpoint.pendingOutcome then 3 else 1
	for attempt = 1, attempts do
		local ok = pcall(function()
			local map = MemoryStoreService:GetSortedMap(ACTIVE_RUN_MAP)
			map:SetAsync("run_" .. tostring(userId), checkpoint, ACTIVE_RUN_TTL_SEC)
		end)
		if ok then
			return
		end
		if attempt < attempts then
			task.wait(attempt)
		end
	end
	warn(string.format("[MatchTokenHandler] Checkpoint write failed for %d", userId))
end

function MatchTokenHandler.PendingOutcome(player: Player): HandoffSecurity.RunOutcome?
	local active = activeRunStates[player.UserId]
	return if active then active.pendingOutcome else nil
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
	local active = activeRunStates[userId]
	if not snap or not active or writing[userId] then
		return false
	end
	writing[userId] = true
	-- Keep one immutable result across retries, disconnect and shutdown.
	if not active.pendingOutcome then
		active.pendingOutcome = outcome
		active.round = roundReached
		active.reviveGemsSpent = reviveGemsSpent
		active.updatedAt = os.time()
	end
	MatchTokenHandler.SaveFullCheckpoint(player, active)
	local entry = {
		matchId = active.matchId,
		userId = userId,
		rewardDelta = HandoffSecurity.recoveryDelta(active),
		outcome = active.pendingOutcome,
		ts = active.updatedAt,
	}
	if not isOfflineStudio() then
		local delivered = false
		for attempt = 1, 3 do
			local ok, result = pcall(function()
				return rewardStore:MessageAsync(Deployment.key(userId), entry)
			end)
			if ok and result == true then
				delivered = true
				break
			end
			if attempt < 3 then
				task.wait(attempt)
			end
		end
		if not delivered then
			writing[userId] = nil
			warn(string.format("[MatchTokenHandler] Reward pending for %d; checkpoint retained", userId))
			return false
		end
	end

	-- Lobby removes the terminal checkpoint after confirming the profile write.
	MatchTokenHandler.ReleaseInMemoryOnly(player)
	writing[userId] = nil
	if outcome ~= "Victory" then
		MatchTokenHandler.ReturnToLobby(player)
	end
	return true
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
