--!strict
-- Multi-Place Type B Two-Phase Energy Handoff + StudioMockBridge.
-- Deducts 5 Energy -> writes PendingMatch -> writes MatchSnapshot (TTL 120s) to MemoryStoreService
-- -> TeleportAsync to Pooled SubPlace with MatchToken only (NEVER trust raw TeleportData).
-- In Studio, StudioMockBridge simulates token issuance, CONSUMED ack, and idempotent reward return.

local HttpService = game:GetService("HttpService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MetaCatalog = require(Shared.Configs.MetaCatalog)
local ProfileTypes = require(Shared.Types.ProfileTypes)
local StaminaMath = require(Shared.Engine.StaminaMath)

local ProfileManager = require(script.Parent.ProfileManager)
local KillSwitchService = require(script.Parent.KillSwitchService)

type MatchSnapshot = ProfileTypes.MatchSnapshot
type ActiveRunState = ProfileTypes.ActiveRunState

local MATCH_TOKEN_MAP = "MatchTokens_v1"
local ACTIVE_RUN_MAP = "ActiveRuns_v1"
local TOKEN_TTL_SEC = 120
local SUBPLACE_ID = 0 -- Set published SubPlace PlaceId when deploying live

local pendingRecoveryByUser: { [number]: ActiveRunState? } = {}

local MatchHandoffService = {}

local function useMockBridge(): boolean
	return RunService:IsStudio() or SUBPLACE_ID == 0
end

local function makeToken(): string
	return "mt_" .. string.gsub(HttpService:GenerateGUID(false), "-", "")
end

function MatchHandoffService.CheckRecoveryOnJoin(player: Player): ActiveRunState?
	local profile = ProfileManager.GetProfile(player)
	if profile == nil then
		return nil
	end

	-- 1. Recover unconsumed PendingMatch (refund energy if player disconnected pre-round 1)
	if profile.pendingMatch ~= nil then
		local pending = profile.pendingMatch
		local consumed = false
		if not useMockBridge() then
			local ok, snap = pcall(function()
				local map = MemoryStoreService:GetSortedMap(MATCH_TOKEN_MAP)
				return map:GetAsync(pending.token)
			end)
			if ok and typeof(snap) == "table" and snap.status == "CONSUMED" then
				consumed = true
			end
		end
		if not consumed and pending.cost > 0 then
			profile.energy += pending.cost
			print(string.format("[MatchHandoff] Refunded +%d EN for unconsumed token %s", pending.cost, pending.token))
		end
		profile.pendingMatch = nil
		ProfileManager.SaveImmediate(player, true)
	end

	-- 2. Check ActiveRunKey for Resume / Abandon modal
	if not useMockBridge() then
		local ok, activeRun = pcall(function()
			local map = MemoryStoreService:GetSortedMap(ACTIVE_RUN_MAP)
			return map:GetAsync("run_" .. tostring(player.UserId))
		end)
		if ok and typeof(activeRun) == "table" then
			pendingRecoveryByUser[player.UserId] = activeRun :: ActiveRunState
			return activeRun :: ActiveRunState
		end
	end

	pendingRecoveryByUser[player.UserId] = nil
	return nil
end

function MatchHandoffService.GetActiveRunRecovery(player: Player): ActiveRunState?
	return pendingRecoveryByUser[player.UserId]
end

function MatchHandoffService.AbandonActiveRun(player: Player): (boolean, string)
	local profile = ProfileManager.GetProfile(player)
	local active = pendingRecoveryByUser[player.UserId]
	pendingRecoveryByUser[player.UserId] = nil
	if active ~= nil and not useMockBridge() then
		pcall(function()
			local map = MemoryStoreService:GetSortedMap(ACTIVE_RUN_MAP)
			map:RemoveAsync("run_" .. tostring(player.UserId))
		end)
	end
	-- Round 1 quit refund (3 / 5 Energy)
	if profile ~= nil and active ~= nil and active.round == 1 then
		profile.energy += StaminaMath.QUIT_R1_REFUND
		ProfileManager.SaveImmediate(player, true)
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

	local nowSec = os.time()
	StaminaMath.applyOfflineRegen(profile, nowSec)
	local targetChapter = if typeof(chapterId) == "number" then math.max(1, math.floor(chapterId)) else 1
	local isPractice = profile.energy < StaminaMath.CHAPTER_COST
	local cost = if isPractice then 0 else StaminaMath.CHAPTER_COST

	-- Phase 1: Deduct energy + write PendingMatch
	profile.energy -= cost
	local token = makeToken()
	profile.pendingMatch = {
		token = token,
		cost = cost,
		time = nowSec,
	}

	local preset = profile.presets[profile.activePresetIndex] or profile.presets[1]
	local heroId = if preset ~= nil then preset.heroId else "fighter"
	local heroDef = MetaCatalog.HeroById[heroId]
	local heroClass = if heroDef ~= nil then heroDef.heroClass else "Warrior"
	local backpackTier = profile.unlockedBackpackTiers[heroClass] or "Base"

	local snapshot: MatchSnapshot = {
		token = token,
		userId = player.UserId,
		chapterId = targetChapter,
		round = 1,
		heroId = heroId,
		backpackTier = backpackTier,
		presetIndex = profile.activePresetIndex,
		status = "PENDING",
		createdAt = nowSec,
	}

	ProfileManager.SaveImmediate(player, true)

	-- StudioMockBridge: simulate token handoff, CONSUMED ack, and idempotent mock reward return
	if useMockBridge() then
		snapshot.status = "CONSUMED"
		profile.pendingMatch = nil
		local rewardApplied = ProfileManager.ApplyMatchRewardMessage(player, token, {
			coins = if isPractice then 0 else 180,
			gems = if isPractice then 0 else 15,
			enhanceStones = if isPractice then 0 else 2,
			bestChapter = targetChapter,
			bestRound = math.max(profile.bestRound, 1),
		})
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
			else string.format("Mock Run [%s]: -5 EN, +180 Coins, +15 Gems", string.sub(token, 1, 8))
		return true, msg
	end

	-- Phase 2: Write MatchSnapshot to MemoryStoreService (TTL 120s) and TeleportAsync
	local mapOk, mapErr = pcall(function()
		local map = MemoryStoreService:GetSortedMap(MATCH_TOKEN_MAP)
		map:SetAsync(token, snapshot, TOKEN_TTL_SEC)
	end)
	if not mapOk then
		-- Rollback energy immediately if MemoryStore write failed
		profile.energy += cost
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
		profile.energy += cost
		profile.pendingMatch = nil
		ProfileManager.SaveImmediate(player, true)
		return false, "Teleport failed: " .. tostring(tpErr)
	end

	return true, "Teleporting to Run..."
end

return MatchHandoffService
