--!strict
-- Lobby Place Profile Authority (Multi-Place Type B: Full Write Authority).
-- Only Lobby opens sessions. Studio always uses the isolated ProfileStore mock.

local DataStoreService = game:GetService("DataStoreService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ProfileTypes = require(Shared.Types.ProfileTypes)
local ProfileMigrations = require(Shared.Engine.ProfileMigrations)
local Codec = require(Shared.Engine.ProfileCodec)
local HandoffSecurity = require(Shared.Engine.HandoffSecurity)
local StaminaMath = require(Shared.Engine.StaminaMath)

type PlayerProfile = ProfileTypes.PlayerProfile

export type RewardDelta = {
	coins: number?,
	gems: number?,
	enhanceStones: number?,
	petTreats: number?,
	bestChapter: number?,
	bestRound: number?,
	gemsSpent: number?,
	energyRefund: number?,
}

local Deployment = require(Shared.Configs.Deployment)
local PlayerMutex = require(Shared.Engine.PlayerMutex)
local ProfileStore = require(game:GetService("ServerScriptService"):WaitForChild("ProfileStore")) :: any
local liveStore = ProfileStore.New(Deployment.Store, {})
local store = if RunService:IsStudio() then liveStore.Mock else liveStore
local sessions: { [Player]: any } = {}
local profiles: { [Player]: PlayerProfile } = {}
local savedAt: { [Player]: number } = {}
local scheduled: { [Player]: boolean } = {}
local ProfileManager = {}

function ProfileManager.GetProfile(player: Player): PlayerProfile?
	return profiles[player]
end

function ProfileManager.IsReadOnly(player: Player): boolean
	local session = sessions[player]
	return not session or not session:IsActive() or ProfileStore.IsCriticalState
end

function ProfileManager.MarkDirty(player: Player)
	local session = sessions[player]
	if not session or scheduled[player] then
		return
	end
	scheduled[player] = true
	task.delay(math.max(0, 6 - (os.clock() - (savedAt[player] or 0))), function()
		scheduled[player] = nil
		if sessions[player] == session and not ProfileManager.IsReadOnly(player) then
			session:Save()
		end
	end)
end

function ProfileManager.SaveImmediate(player: Player, force: boolean?): boolean
	if ProfileManager.IsReadOnly(player) then
		return false
	end
	if not force then
		ProfileManager.MarkDirty(player)
		return true
	end
	local session = sessions[player]
	local revision = (session.Data.r or 0) + 1
	session.Data.r = revision
	local confirmed = false
	local listener = session.OnAfterSave:Connect(function(data: any)
		if data and data.r == revision then
			confirmed = true
		end
	end)
	local ok = pcall(function()
		session:Save()
	end)
	local deadline = os.clock() + 20
	while ok and not confirmed and session:IsActive() and os.clock() < deadline do
		task.wait(0.05)
	end
	listener:Disconnect()
	return confirmed and sessions[player] == session
end

function ProfileManager.ApplyMatchRewardMessage(player: Player, matchId: string, delta: RewardDelta): boolean
	local profile = profiles[player]
	if not profile or ProfileManager.IsReadOnly(player) then
		return false
	end
	return HandoffSecurity.applyMatchRewardTransactional(profile, matchId, delta, function()
		return ProfileManager.SaveImmediate(player, true)
	end)
end

local function acceptReward(player: Player, session: any, message: any, processed: () -> ())
	if
		typeof(message) ~= "table"
		or message.userId ~= player.UserId
		or typeof(message.matchId) ~= "string"
		or typeof(message.rewardDelta) ~= "table"
	then
		return
	end
	while sessions[player] == session and session:IsActive() do
		local done = PlayerMutex.run(player, function()
			local profile = profiles[player]
			if not profile or ProfileManager.IsReadOnly(player) then
				return false
			end
			if
				not ProfileMigrations.hasInRingBuffer(profile.processedMatchIds, message.matchId)
				and not ProfileManager.ApplyMatchRewardMessage(player, message.matchId, message.rewardDelta)
			then
				return false
			end
			processed()
			return true
		end)
		if done then
			return
		end
		task.wait(1)
	end
end

function ProfileManager.LoadProfile(player: Player): PlayerProfile
	if profiles[player] then
		return profiles[player]
	end
	local now = os.time()
	local session: any = nil
	local key = Deployment.key(player.UserId)
	local ok, result = pcall(function()
		session = store:StartSessionAsync(key, {
			Cancel = function()
				return player.Parent == nil
			end,
		})
		assert(session and session:IsActive(), "No profile session")
		local raw = session.Data.p
		if raw == nil and not RunService:IsStudio() then
			local legacy = DataStoreService:GetDataStore("OvergearedHero_Profile_v3"):GetAsync(key)
			if legacy ~= nil then
				assert(typeof(legacy) == "table" and typeof(legacy.data) == "table", "Invalid legacy data")
				local lock = legacy._sessionLock
				assert(not lock or os.time() - lock.ts >= 180, "Legacy session is still live")
				raw = legacy.data
			end
		end
		assert(raw == nil or typeof(raw) == "table", "Invalid profile")
		local profile = ProfileMigrations.migrate(if raw then Codec.unpack(raw) else nil, now)
		StaminaMath.applyOfflineRegen(profile, now)
		assert(player.Parent and session:IsActive(), "Player left during load")
		session:AddUserId(player.UserId)
		session.Data.p = Codec.pack(profile)
		session.OnSave:Connect(function()
			session.Data.p = Codec.pack(profile)
		end)
		return profile
	end)
	if not ok then
		if session and session:IsActive() then
			session:EndSession()
		end
		warn("[ProfileManager] Read-only:", result)
		local fallback = ProfileMigrations.createDefaultProfile(now)
		if player.Parent then
			profiles[player] = fallback
		end
		return fallback
	end
	profiles[player] = result
	sessions[player] = session
	savedAt[player] = os.clock()
	session.OnAfterSave:Connect(function()
		if sessions[player] == session then
			savedAt[player] = os.clock()
		end
	end)
	session.OnSessionEnd:Connect(function()
		if sessions[player] == session then
			sessions[player] = nil
		end
	end)
	session:MessageHandler(function(message: any, processed: () -> ())
		acceptReward(player, session, message, processed)
	end)
	return result
end

function ProfileManager.ReleaseProfile(player: Player)
	local session = sessions[player]
	sessions[player], profiles[player], scheduled[player], savedAt[player] = nil, nil, nil, nil
	if session and session:IsActive() then
		session:EndSession()
	end
end

function ProfileManager.SaveAllOnShutdown()
	for player in profiles do
		ProfileManager.ReleaseProfile(player)
	end
end

return ProfileManager
