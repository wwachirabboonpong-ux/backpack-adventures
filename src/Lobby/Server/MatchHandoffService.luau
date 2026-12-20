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
local StagePrep = require(Shared.Engine.StagePrep)
local CombatLoadout = require(Shared.Engine.CombatLoadout)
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
local Deployment = require(Shared.Configs.Deployment)
local SUBPLACE_ID = Deployment.SubPlace

local pendingRecoveryByUser: { [number]: ActiveRunState? } = {}
local recoveryBusy: { [number]: boolean } = {}

local MatchHandoffService = {}
local departing: { [Player]: string } = {}

function MatchHandoffService.IsDeparting(player: Player): boolean
	return departing[player] ~= nil
end

function MatchHandoffService.Forget(player: Player)
	departing[player] = nil
	pendingRecoveryByUser[player.UserId] = nil
	recoveryBusy[player.UserId] = nil
end

function MatchHandoffService.CancelDeparture(player: Player, token: string): boolean
	if departing[player] ~= token then
		return false
	end
	local ok, cancelled = pcall(function()
		return MemoryStoreService:GetSortedMap(MATCH_TOKEN_MAP):UpdateAsync(token, function(current: any)
			if not current or current.userId ~= player.UserId or current.status ~= "PENDING" then
				return nil
			end
			current.status = "CANCELLED"
			return current
		end, TOKEN_TTL_SEC)
	end)
	if not ok or not cancelled or cancelled.status ~= "CANCELLED" then
		return false
	end
	departing[player] = nil
	MatchHandoffService.CheckRecoveryOnJoin(player)
	return true
end

local function getBridgeMode(): HandoffSecurity.BridgeMode
	return HandoffSecurity.resolveBridgeMode(
		RunService:IsStudio(),
		if Deployment.ready() and game.PlaceId == Deployment.Lobby then SUBPLACE_ID else 0
	)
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
	local kit = if resumeState and resumeState.loadout then resumeState.loadout else CombatLoadout.build(profile)

	return {
		token = token,
		userId = player.UserId,
		chapterId = targetChapter,
		round = if resumeState ~= nil then resumeState.round else 1,
		heroId = kit.heroId,
		loadout = kit,
		backpackTier = kit.tier,
		presetIndex = kit.presetIndex,
		isPractice = isPractice,
		baseMaxHp = math.max(100, math.round(kit.maxHp)),
		baseTotalAtk = math.max(10, math.round(kit.totalAtk)),
		baseInitialBlock = math.max(0, math.round(kit.initialBlock)),
		bonusCritChance = kit.crit,
		gemsBalance = profile.gems,
		speed3xUnlocked = profile.speed3xUnlocked,
		isResume = isResume,
		resumeState = resumeState,
		status = "PENDING",
		createdAt = os.time(),
	}
end

function MatchHandoffService.DrainRewardInbox(player: Player): number
	if RunService:IsStudio() then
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
				return HandoffSecurity.pruneInbox(existing, handledIds)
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
		if not ok then
			warn("Active run lookup failed; deferring recovery")
			return nil
		end
		if typeof(fetched) == "table" and fetched.userId == player.UserId then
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
			if not ok then
				return nil
			end
			if typeof(snap) == "table" and snap.status == "CONSUMED" then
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

	if
		activeRun
		and (
			activeRun.pendingOutcome or ProfileMigrations.hasInRingBuffer(profile.processedMatchIds, activeRun.matchId)
		)
	then
		pendingRecoveryByUser[player.UserId] = activeRun
		local settled = MatchHandoffService.SettleRecovery(player)
		if settled then
			return nil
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
	if recoveryBusy[player.UserId] then
		return false, "Recovery in progress"
	end
	if active == nil then
		return false, "No active run to resume"
	end
	if active.pendingOutcome then
		return MatchHandoffService.SettleRecovery(player)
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
	local resumeSnapshot =
		buildMatchSnapshot(player, profile, token, active.chapterId, active.isPractice ~= false, true, active)
	recoveryBusy[player.UserId] = true

	local mapOk, mapErr = pcall(function()
		local map = MemoryStoreService:GetSortedMap(MATCH_TOKEN_MAP)
		map:SetAsync(token, resumeSnapshot, TOKEN_TTL_SEC)
	end)
	if not mapOk then
		recoveryBusy[player.UserId] = nil
		return false, "Resume token write failed: " .. tostring(mapErr)
	end

	local teleportOptions = Instance.new("TeleportOptions")
	teleportOptions:SetTeleportData({ MatchToken = token })
	departing[player] = token

	local tpOk, tpErr = pcall(function()
		TeleportService:TeleportAsync(SUBPLACE_ID, { player }, teleportOptions)
	end)
	recoveryBusy[player.UserId] = nil
	if not tpOk then
		MatchHandoffService.CancelDeparture(player, token)
		return false, "Resume teleport failed: " .. tostring(tpErr)
	end

	pendingRecoveryByUser[player.UserId] = nil
	return true, string.format("Resuming Round %d...", active.round)
end

function MatchHandoffService.SettleRecovery(player: Player): (boolean, string)
	local profile = ProfileManager.GetProfile(player)
	local active = pendingRecoveryByUser[player.UserId]
	if not profile or not active or recoveryBusy[player.UserId] or ProfileManager.IsReadOnly(player) then
		return false, "Recovery unavailable"
	end
	local delta = HandoffSecurity.recoveryDelta(active)
	recoveryBusy[player.UserId] = true
	if not ProfileMigrations.hasInRingBuffer(profile.processedMatchIds, active.matchId) then
		if not ProfileManager.ApplyMatchRewardMessage(player, active.matchId, delta) then
			recoveryBusy[player.UserId] = nil
			return false, "Run save failed. Please retry."
		end
	end
	pendingRecoveryByUser[player.UserId] = nil
	if getBridgeMode() == "Live" then
		pcall(function()
			local map = MemoryStoreService:GetSortedMap(ACTIVE_RUN_MAP)
			map:RemoveAsync("run_" .. tostring(player.UserId))
		end)
	end
	recoveryBusy[player.UserId] = nil
	if active.pendingOutcome then
		return true, "Run rewards saved"
	end
	if delta.energyRefund > 0 then
		return true, "Abandoned R1 (Refunded +3 EN)"
	end
	return true, "Run abandoned"
end

function MatchHandoffService.StartRun(player: Player, chapterId: any): (boolean, string)
	if pendingRecoveryByUser[player.UserId] or recoveryBusy[player.UserId] then
		return false, "Resolve your previous run first"
	end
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
	if chapterId ~= 1 or profile.pendingMatch then
		return false, "Chapter unavailable or run pending"
	end
	local targetChapter = 1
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
	departing[player] = token

	local tpOk, tpErr = pcall(function()
		TeleportService:TeleportAsync(SUBPLACE_ID, { player }, teleportOptions)
	end)
	if not tpOk then
		MatchHandoffService.CancelDeparture(player, token)
		return false, "Teleport failed: " .. tostring(tpErr)
	end

	return true, "Teleporting to Run..."
end

function MatchHandoffService.ConfirmStage(player: Player, draft: any): (boolean, string)
	local profile = ProfileManager.GetProfile(player)
	if not profile or ProfileManager.IsReadOnly(player) then
		return false, "Profile unavailable"
	end
	local preset, err = StagePrep.validate(profile, draft)
	if not preset then
		return false, err or "Invalid loadout"
	end
	local index = draft.presetIndex
	local previous, oldIndex = profile.presets[index], profile.activePresetIndex
	profile.presets[index] = preset
	profile.activePresetIndex = index
	local ok, message = MatchHandoffService.StartRun(player, 1)
	if not ok then
		profile.presets[index] = previous
		profile.activePresetIndex = oldIndex
		ProfileManager.MarkDirty(player)
	end
	return ok, message
end

return MatchHandoffService
