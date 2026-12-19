--!strict
-- Lobby Place Profile Authority (Multi-Place Type B: Full Write Authority).
-- Uses session-locked DataStoreService UpdateAsync (compatible with ProfileStore semantics),
-- 6s SaveImmediate debounce, Read-Only Safe Mode fallback, FIFO Ring Buffers (50/100),
-- and graceful in-memory fallback in Studio when API Services are disabled.

local DataStoreService = game:GetService("DataStoreService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ProfileTypes = require(Shared.Types.ProfileTypes)
local ProfileMigrations = require(Shared.Engine.ProfileMigrations)
local StaminaMath = require(Shared.Engine.StaminaMath)

type PlayerProfile = ProfileTypes.PlayerProfile

export type RewardDelta = {
	coins: number?,
	gems: number?,
	enhanceStones: number?,
	petTreats: number?,
	bestChapter: number?,
	bestRound: number?,
}

local DATASTORE_NAME = "OvergearedHero_Profile_v3"
local SAVE_DEBOUNCE_SEC = 6
local SESSION_LOCK_TTL_SEC = 180

local profileStore: DataStore? = nil
do
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(DATASTORE_NAME)
	end)
	if ok then
		profileStore = result
	end
end

local profiles: { [number]: PlayerProfile } = {}
local readOnlyFlags: { [number]: boolean } = {}
local lastSaveTimes: { [number]: number } = {}
local dirtyFlags: { [number]: boolean } = {}
local pendingSaveScheduled: { [number]: boolean } = {}
local serverJobId = if game.JobId ~= "" then game.JobId else "studio_local"

local ProfileManager = {}

local function getKey(userId: number): string
	return "u_" .. tostring(userId)
end

local function isStoreAvailable(): boolean
	return profileStore ~= nil and not (RunService:IsStudio() and game.GameId == 0)
end

function ProfileManager.LoadProfile(player: Player): PlayerProfile
	local nowSec = os.time()
	local userId = player.UserId

	if not isStoreAvailable() then
		local fresh = ProfileMigrations.createDefaultProfile(nowSec)
		StaminaMath.applyOfflineRegen(fresh, nowSec)
		profiles[userId] = fresh
		readOnlyFlags[userId] = false
		dirtyFlags[userId] = false
		print(string.format("[ProfileManager] Studio in-memory profile loaded for %s (%d)", player.Name, userId))
		return fresh
	end

	local loadedRaw: any = nil
	local sessionConflict = false
	local ok, err = pcall(function()
		(profileStore :: DataStore):UpdateAsync(getKey(userId), function(existing: any)
			local wrapper = if typeof(existing) == "table" then existing else {}
			local lock = wrapper._sessionLock
			if
				typeof(lock) == "table"
				and lock.jobId ~= serverJobId
				and (nowSec - (tonumber(lock.ts) or 0)) < SESSION_LOCK_TTL_SEC
			then
				sessionConflict = true
				return nil
			end
			local data = ProfileMigrations.migrate(wrapper.data, nowSec)
			wrapper.data = data
			wrapper._sessionLock = {
				jobId = serverJobId,
				ts = nowSec,
			}
			loadedRaw = data
			return wrapper
		end)
	end)

	if not ok or sessionConflict then
		warn(
			string.format(
				"[ProfileManager] Entering Read-Only Safe Mode for %d (ok=%s, conflict=%s, err=%s)",
				userId,
				tostring(ok),
				tostring(sessionConflict),
				tostring(err)
			)
		)
		local safeProfile = ProfileMigrations.migrate(loadedRaw, nowSec)
		StaminaMath.applyOfflineRegen(safeProfile, nowSec)
		profiles[userId] = safeProfile
		readOnlyFlags[userId] = true
		dirtyFlags[userId] = false
		return safeProfile
	end

	local profile = ProfileMigrations.migrate(loadedRaw, nowSec)
	StaminaMath.applyOfflineRegen(profile, nowSec)
	profiles[userId] = profile
	readOnlyFlags[userId] = false
	dirtyFlags[userId] = false
	lastSaveTimes[userId] = os.clock()
	return profile
end

function ProfileManager.GetProfile(player: Player): PlayerProfile?
	return profiles[player.UserId]
end

function ProfileManager.IsReadOnly(player: Player): boolean
	return readOnlyFlags[player.UserId] == true
end

function ProfileManager.MarkDirty(player: Player)
	local userId = player.UserId
	if profiles[userId] ~= nil and not readOnlyFlags[userId] then
		dirtyFlags[userId] = true
	end
end

local function writeToStore(userId: number, profile: PlayerProfile, releaseLock: boolean): boolean
	if not isStoreAvailable() then
		dirtyFlags[userId] = false
		lastSaveTimes[userId] = os.clock()
		return true
	end
	if readOnlyFlags[userId] then
		return false
	end
	local nowSec = os.time()
	local ok, err = pcall(function()
		(profileStore :: DataStore):UpdateAsync(getKey(userId), function(existing: any)
			local wrapper = if typeof(existing) == "table" then existing else {}
			local lock = wrapper._sessionLock
			if typeof(lock) == "table" and lock.jobId ~= serverJobId then
				-- Another server stole the session; abort write to prevent rollback
				readOnlyFlags[userId] = true
				return nil
			end
			wrapper.data = profile
			wrapper._sessionLock = if releaseLock
				then nil
				else {
					jobId = serverJobId,
					ts = nowSec,
				}
			return wrapper
		end)
	end)
	if ok then
		dirtyFlags[userId] = false
		lastSaveTimes[userId] = os.clock()
		return true
	end
	warn(string.format("[ProfileManager] Save failed for %d: %s", userId, tostring(err)))
	return false
end

function ProfileManager.SaveImmediate(player: Player, forceBypassDebounce: boolean?): boolean
	local userId = player.UserId
	local profile = profiles[userId]
	if profile == nil then
		return false
	end
	if readOnlyFlags[userId] then
		return false
	end

	local now = os.clock()
	local last = lastSaveTimes[userId] or 0
	if not forceBypassDebounce and (now - last) < SAVE_DEBOUNCE_SEC then
		dirtyFlags[userId] = true
		if not pendingSaveScheduled[userId] then
			pendingSaveScheduled[userId] = true
			local waitTime = SAVE_DEBOUNCE_SEC - (now - last)
			task.delay(waitTime, function()
				pendingSaveScheduled[userId] = nil
				local p = profiles[userId]
				if p ~= nil and dirtyFlags[userId] then
					writeToStore(userId, p, false)
				end
			end)
		end
		return true
	end

	return writeToStore(userId, profile, false)
end

function ProfileManager.ApplyMatchRewardMessage(player: Player, matchId: string, rewardDelta: RewardDelta): boolean
	local profile = profiles[player.UserId]
	if profile == nil or readOnlyFlags[player.UserId] then
		return false
	end
	if typeof(matchId) ~= "string" or matchId == "" then
		return false
	end
	-- Idempotent FIFO Ring Buffer (max 50 matches)
	local inserted =
		ProfileMigrations.pushRingBuffer(profile.processedMatchIds, matchId, ProfileMigrations.MATCH_BUFFER_CAP)
	if not inserted then
		return false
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

	ProfileManager.SaveImmediate(player, true)
	return true
end

function ProfileManager.ReleaseProfile(player: Player)
	local userId = player.UserId
	local profile = profiles[userId]
	if profile ~= nil then
		writeToStore(userId, profile, true)
	end
	profiles[userId] = nil
	readOnlyFlags[userId] = nil
	lastSaveTimes[userId] = nil
	dirtyFlags[userId] = nil
	pendingSaveScheduled[userId] = nil
end

function ProfileManager.SaveAllOnShutdown()
	for userId, profile in profiles do
		if not readOnlyFlags[userId] then
			writeToStore(userId, profile, true)
		end
	end
end

return ProfileManager
