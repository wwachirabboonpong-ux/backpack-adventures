--!strict
-- Multi-Place Type B Two-Phase Energy Handoff + StudioMockBridge + Reward Inbox Drain.
-- NEVER mocks outside Studio. If SUBPLACE_ID == 0 in live servers, StartRun fails safely without charging Energy.
-- Supports zero-cost ResumeActiveRun, strict save checks before teleport, and no-double-refund TTL handling.

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MetaCatalog = require(Shared.Configs.MetaCatalog)
local ProfileTypes = require(Shared.Types.ProfileTypes)
local ProfileMigrations = require(Shared.Engine.ProfileMigrations)
local HandoffSecurity = require(Shared.Engine.HandoffSecurity)
local StaminaMath = require(Shared.Engine.StaminaMath)

local ProfileManager = require(script.Parent.ProfileManager)
local KillSwitchService = require(script.Parent.KillSwitchService)

type MatchSnapshot = ProfileTypes.MatchSnapshot
type ActiveRunState = ProfileTypes.ActiveRunState

local MATCH_TOKEN_MAP = "MatchTokens_v1"
local ACTIVE_RUN_MAP = "ActiveRuns_v1"
local REWARD_INBOX_STORE = "MatchRewardInbox_v1"
local TOKEN_TTL_SEC = 120
local SUBPLACE_ID = 0 -- Set published SubPlace PlaceId when deploying live

local pendingRecoveryByUser: { [number]: ActiveRunState? } = {}

local MatchHandoffService = {}

local function getBridgeMode(): HandoffSecurity.BridgeMode
	return HandoffSecurity.resolveBridgeMode(RunService:IsStudio(), SUBPLACE_ID)
end

local function isOfflineStudio(): boolean
	return RunService:IsStudio() and game.GameId == 0
end

local function makeToken(): string
	return "mt_" .. string.gsub(HttpService:GenerateGUID(false), "-", "")
end

local function buildMatchSnapshot(
	player: Player,
	profile: ProfileTypes.PlayerProfile,
	token: string,
	targetChapter: number,
	isPractice: boolean,
	isResume: boolean,
	resumeState: ActiveRunState?
): MatchSnapshot
	local preset = profile.presets[profile.activePresetIndex] or profile.presets[1]
	local heroId = if preset ~= nil then preset.heroId else "fighter"
	local heroDef = MetaCatalog.HeroById[heroId]
	local heroClass = if heroDef ~= nil then heroDef.heroClass else "Warrior"
	local backpackTier = profile.unlockedBackpackTiers[heroClass] or "Base"
	local metaStats = StaminaMath.computeMetaStats(profile)

	return {
		token = token,
		userId = player.UserId,
		chapterId = targetChapter,
		round = if resumeState ~= nil then resumeState.round else 1,
		heroId = heroId,
		backpackTier = backpackTier,
		presetIndex = profile.activePresetIndex,
		isPractice = isPractice,
		baseMaxHp = math.max(100, math.round(metaStats.maxHp)),
		baseTotalAtk = math.max(10, math.round(metaStats.totalAtk)),
		baseInitialBlock = math.max(0, math.round(metaStats.initialBlock)),
		bonusCritChance = 0.08,
		gemsBalance = profile.gems,
		speed3xUnlocked = profile.speed3xUnlocked,
		isResume = isResume,
		resumeState = resumeState,
		status = "PENDING",
		createdAt = os.time(),
	}
end

function MatchHandoffService.DrainRewardInbox(player: Player): number
	if isOfflineStudio() then
		return 0
	end
	local profile = ProfileManager.GetProfile(player)
	if profile == nil or ProfileManager.IsReadOnly(player) then
		return 0
	end

	local inboxOk, inboxStore = pcall(function()
		return DataStoreService:GetDataStore(REWARD_INBOX_STORE)
	end)
	if not inboxOk or inboxStore == nil then
		return 0
	end

	local key = "rew_" .. tostring(player.UserId)
	local readOk, entries = pcall(function()
		return inboxStore:GetAsync(key)
	end)
	if not readOk or typeof(entries) ~= "table" or #entries == 0 then
		return 0
	end

	local handledIds: { [string]: boolean } = {}
	local appliedCount = 0
	for i = 1, #entries do
		local entry = entries[i]
		if typeof(entry) == "table" and typeof(entry.matchId) == "string" then
			local matchId = entry.matchId
			if ProfileMigrations.hasInRingBuffer(profile.processedMatchIds, matchId) then
				handledIds[matchId] = true
			else
				local applied = ProfileManager.ApplyMatchRewardMessage(player, matchId, entry.rewardDelta or {})
				if applied then
					handledIds[matchId] = true
					appliedCount += 1
				end
			end
		end
	end

	if next(handledIds) ~= nil then
		pcall(function()
			inboxStore:UpdateAsync(key, function(existing: any)
				if typeof(existing) ~= "table" then
					return nil
				end
				local remaining: { any } = {}
				for i = 1, #existing do
					local e = existing[i]
					if typeof(e) == "table" and typeof(e.matchId) == "string" and not handledIds[e.matchId] then
						table.insert(remaining, e)
					end
				end
				return if #remaining > 0 then remaining else nil
			end)
		end)
	end

	return appliedCount
end

function MatchHandoffService.CheckRecoveryOnJoin(player: Player): ActiveRunState?
	local profile = ProfileManager.GetProfile(player)
	if profile == nil then
		return nil
	end

	-- 0. Drain any cross-place SubPlace rewards before deciding refund or recovery
	MatchHandoffService.DrainRewardInbox(player)

	local mode = getBridgeMode()

	-- 1. Check ActiveRunKey first so expired 120s tokens never cause duplicate Energy refunds
	local activeRun: ActiveRunState? = nil
	if mode == "Live" then
		local ok, fetched = pcall(function()
			local map = MemoryStoreService:GetSortedMap(ACTIVE_RUN_MAP)
			return map:GetAsync("run_" .. tostring(player.UserId))
		end)
		if ok and typeof(fetched) == "table" then
			activeRun = fetched :: ActiveRunState
		end
	end

	-- 2. Recover unconsumed PendingMatch (refund ONLY if unconsumed, no matching ActiveRun, and not rewarded)
	if profile.pendingMatch ~= nil then
		local pending = profile.pendingMatch
		local tokenConsumed = false
		if mode == "Live" then
			local ok, snap = pcall(function()
				local map = MemoryStoreService:GetSortedMap(MATCH_TOKEN_MAP)
				return map:GetAsync(pending.token)
			end)
			if ok and typeof(snap) == "table" and snap.status == "CONSUMED" then
				tokenConsumed = true
			end
		end

		local hasMatchingActiveRun = activeRun ~= nil and activeRun.matchId == pending.token
		local alreadyProcessed = ProfileMigrations.hasInRingBuffer(profile.processedMatchIds, pending.token)
		local shouldRefund =
			HandoffSecurity.shouldRefundPendingMatch(tokenConsumed, hasMatchingActiveRun, alreadyProcessed)

		local prevEnergy = profile.energy
		local prevPending = profile.pendingMatch
		if shouldRefund and pending.cost > 0 then
			profile.energy += pending.cost
		end
		profile.pendingMatch = nil
		local saved = ProfileManager.SaveImmediate(player, true)
		if not saved then
			profile.energy = prevEnergy
			profile.pendingMatch = prevPending
		elseif shouldRefund and pending.cost > 0 then
			print(string.format("[MatchHandoff] Refunded +%d EN for unconsumed token %s", pending.cost, pending.token))
		end
	end

	pendingRecoveryByUser[player.UserId] = activeRun
	return activeRun
end

function MatchHandoffService.GetActiveRunRecovery(player: Player): ActiveRunState?
	return pendingRecoveryByUser[player.UserId]
end

function MatchHandoffService.ResumeActiveRun(player: Player): (boolean, string)
	if KillSwitchService.IsDisabled("matchmakingDisabled") then
		return false, "Matchmaking paused"
	end
	local profile = ProfileManager.GetProfile(player)
	if profile == nil then
		return false, "Profile missing"
	end
	if ProfileManager.IsReadOnly(player) then
		return false, "Read-Only Safe Mode"
	end
	local active = pendingRecoveryByUser[player.UserId]
	if active == nil then
		return false, "No active run to resume"
	end

	local mode = getBridgeMode()
	if mode == "Blocked" then
		return false, "SubPlace unavailable (SUBPLACE_ID not configured)"
	end

	if mode == "Mock" then
		pendingRecoveryByUser[player.UserId] = nil
		return true, string.format("Mock Resume Round %d (0 EN)", active.round)
	end

	-- Charge 0 Energy for resume; issue a fresh 120s token carrying the full ActiveRunState checkpoint
	local token = makeToken()
	local resumeSnapshot = buildMatchSnapshot(player, profile, token, active.chapterId, false, true, active)

	local mapOk, mapErr = pcall(function()
		local map = MemoryStoreService:GetSortedMap(MATCH_TOKEN_MAP)
		map:SetAsync(token, resumeSnapshot, TOKEN_TTL_SEC)
	end)
	if not mapOk then
		return false, "Resume token write failed: " .. tostring(mapErr)
	end

	local teleportOptions = Instance.new("TeleportOptions")
	teleportOptions:SetTeleportData({ MatchToken = token })

	local tpOk, tpErr = pcall(function()
		TeleportService:TeleportAsync(SUBPLACE_ID, { player }, teleportOptions)
	end)
	if not tpOk then
		return false, "Resume teleport failed: " .. tostring(tpErr)
	end

	pendingRecoveryByUser[player.UserId] = nil
	return true, string.format("Resuming Round %d...", active.round)
end

function MatchHandoffService.AbandonActiveRun(player: Player): (boolean, string)
	local profile = ProfileManager.GetProfile(player)
	local active = pendingRecoveryByUser[player.UserId]
	pendingRecoveryByUser[player.UserId] = nil
	local mode = getBridgeMode()
	if active ~= nil and mode == "Live" then
		pcall(function()
			local map = MemoryStoreService:GetSortedMap(ACTIVE_RUN_MAP)
			map:RemoveAsync("run_" .. tostring(player.UserId))
		end)
	end
	-- Round 1 quit refund (3 / 5 Energy)
	if profile ~= nil and active ~= nil and active.round == 1 then
		local prevEnergy = profile.energy
		profile.energy += StaminaMath.QUIT_R1_REFUND
		local saved = ProfileManager.SaveImmediate(player, true)
		if not saved then
			profile.energy = prevEnergy
			return false, "Refund save failed"
		end
		return true, "Abandoned R1 (Refunded +3 EN)"
	end
	return true, "Run abandoned"
end

function MatchHandoffService.StartRun(player: Player, chapterId: any): (boolean, string)
	if KillSwitchService.IsDisabled("matchmakingDisabled") then
		return false, "Matchmaking paused"
	end
	local profile = ProfileManager.GetProfile(player)
	if profile == nil then
		return false, "Profile missing"
	end
	if ProfileManager.IsReadOnly(player) then
		return false, "Read-Only Safe Mode"
	end

	local mode = getBridgeMode()
	if mode == "Blocked" then
		return false, "SubPlace unavailable (SUBPLACE_ID not configured)"
	end

	local nowSec = os.time()
	StaminaMath.applyOfflineRegen(profile, nowSec)
	local targetChapter = if typeof(chapterId) == "number" then math.max(1, math.floor(chapterId)) else 1
	local isPractice = profile.energy < StaminaMath.CHAPTER_COST
	local cost = if isPractice then 0 else StaminaMath.CHAPTER_COST

	-- Phase 1: Deduct energy + write PendingMatch, and VERIFY save succeeded before proceeding!
	local prevEnergy = profile.energy
	local prevPending = profile.pendingMatch
	local token = makeToken()
	profile.energy -= cost
	profile.pendingMatch = {
		token = token,
		cost = cost,
		time = nowSec,
	}

	local saved = ProfileManager.SaveImmediate(player, true)
	if not saved then
		profile.energy = prevEnergy
		profile.pendingMatch = prevPending
		return false, "Save failed — energy refunded"
	end

	local snapshot = buildMatchSnapshot(player, profile, token, targetChapter, isPractice, false, nil)

	-- Studio-only Mock Bridge (never reachable outside Studio!)
	if mode == "Mock" then
		snapshot.status = "CONSUMED"
		profile.pendingMatch = nil
		local rewards = HandoffSecurity.computeRunRewards("Victory", 12, isPractice, 0)
		rewards.bestChapter = targetChapter
		local rewardApplied = ProfileManager.ApplyMatchRewardMessage(player, token, rewards)
		print(
			string.format(
				"[StudioMockBridge] Token=%s UserId=%d Practice=%s RewardApplied=%s",
				token,
				player.UserId,
				tostring(isPractice),
				tostring(rewardApplied)
			)
		)
		local msg = if isPractice
			then "Mock Practice Run complete (0 EN)"
			else string.format(
				"Mock Run [%s]: -5 EN, +%d Coins, +%d Gems",
				string.sub(token, 1, 8),
				rewards.coins,
				rewards.gems
			)
		return true, msg
	end

	-- Phase 2 (Live): Write MatchSnapshot to MemoryStoreService (TTL 120s) and TeleportAsync
	local mapOk, mapErr = pcall(function()
		local map = MemoryStoreService:GetSortedMap(MATCH_TOKEN_MAP)
		map:SetAsync(token, snapshot, TOKEN_TTL_SEC)
	end)
	if not mapOk then
		profile.energy = prevEnergy
		profile.pendingMatch = nil
		ProfileManager.SaveImmediate(player, true)
		return false, "Token write failed: " .. tostring(mapErr)
	end

	local teleportOptions = Instance.new("TeleportOptions")
	teleportOptions:SetTeleportData({ MatchToken = token })

	local tpOk, tpErr = pcall(function()
		TeleportService:TeleportAsync(SUBPLACE_ID, { player }, teleportOptions)
	end)
	if not tpOk then
		profile.energy = prevEnergy
		profile.pendingMatch = nil
		ProfileManager.SaveImmediate(player, true)
		return false, "Teleport failed: " .. tostring(tpErr)
	end

	return true, "Teleporting to Run..."
end

return MatchHandoffService
