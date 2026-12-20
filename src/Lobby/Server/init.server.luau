--!strict
-- Lobby Place Server entrypoint (Multi-Place Type B: Full Write Authority).
-- Hosts ProfileManager, KillSwitchService, EconomyService, MatchHandoffService,
-- TextChatService compliance, idempotent ProcessReceipt, and BindToClose.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextChatService = game:GetService("TextChatService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local StaminaMath = require(Shared.Engine.StaminaMath)

local ProfileManager = require(script:WaitForChild("ProfileManager"))
local KillSwitchService = require(script:WaitForChild("KillSwitchService"))
local EconomyService = require(script:WaitForChild("EconomyService"))
local MatchHandoffService = require(script:WaitForChild("MatchHandoffService"))
local ArenaService = require(script:WaitForChild("ArenaService"))
local ModesService = require(script:WaitForChild("ModesService"))
local SocialService = require(script:WaitForChild("SocialService"))
local EndgameService = require(script:WaitForChild("EndgameService"))

Players.CharacterAutoLoads = false

-- Enforce modern TextChatService (never legacy TextService:FilterStringAsync)
pcall(function()
	TextChatService.ChatVersion = Enum.ChatVersion.TextChatService
end)

KillSwitchService.Start()
EconomyService.RegisterProcessReceipt()

-- Ensure LobbyRemotes folder
local remotes = ReplicatedStorage:FindFirstChild("LobbyRemotes") :: Folder?
if remotes == nil then
	remotes = Instance.new("Folder")
	remotes.Name = "LobbyRemotes"
	remotes.Parent = ReplicatedStorage
end

local function ensureRemoteEvent(name: string): RemoteEvent
	local existing = (remotes :: Folder):FindFirstChild(name) :: RemoteEvent?
	if existing ~= nil then
		return existing
	end
	local ev = Instance.new("RemoteEvent")
	ev.Name = name
	ev.Parent = remotes
	return ev
end

local lobbyActionEvent = ensureRemoteEvent("LobbyAction")
local lobbyStateSyncEvent = ensureRemoteEvent("LobbyStateSync")

local PlayerMutex = require(ReplicatedStorage.Shared.Engine.PlayerMutex)
local RemoteGuard = require(ReplicatedStorage.Shared.Engine.RemoteGuard)
local lastActionTime: { [number]: number } = {}
local MIN_ACTION_INTERVAL = 0.08

local function buildClientState(player: Player, notice: string?): { [string]: any }?
	local profile = ProfileManager.GetProfile(player)
	if profile == nil then
		return nil
	end
	local nowSec = os.time()
	StaminaMath.applyOfflineRegen(profile, nowSec)
	local metaStats = StaminaMath.computeMetaStats(profile)
	local maxEnergy = StaminaMath.getMaxEnergy(profile, nowSec)
	local expPreview =
		StaminaMath.computeExpeditionRewards(profile, math.max(0, nowSec - profile.expeditionStartedAt), nowSec)
	local recovery = MatchHandoffService.GetActiveRunRecovery(player)

	return {
		profile = profile,
		metaStats = metaStats,
		maxEnergy = maxEnergy,
		nextEnergySec = StaminaMath.getSecondsToNextEnergy(profile, nowSec),
		monthlyActive = StaminaMath.isMonthlyCardActive(profile, nowSec),
		expeditionPreview = expPreview,
		readOnly = ProfileManager.IsReadOnly(player),
		departing = MatchHandoffService.IsDeparting(player),
		killSwitch = KillSwitchService.GetFlags(),
		activeRunRecovery = if recovery
			then {
				round = recovery.round,
				chapterId = recovery.chapterId,
				hearts = recovery.hearts,
				gold = recovery.gold,
			}
			else nil,
		phase5 = {
			arenaOpponents = ArenaService.GetOpponents(player),
			arenaLastResult = ArenaService.GetLastResult(player),
			rankings = SocialService.GetRankings(player),
			inspectedRanker = SocialService.GetInspectedEntry(player),
		},
		notice = notice,
		serverTime = nowSec,
	}
end

local function sendState(player: Player, notice: string?)
	if player.Parent == nil then
		return
	end
	local state = buildClientState(player, notice)
	if state ~= nil then
		lobbyStateSyncEvent:FireClient(player, state)
	end
end

local function initialize(player: Player)
	ProfileManager.LoadProfile(player)
	if ProfileManager.IsReadOnly(player) then
		sendState(player, "Read-only mode. Rejoin to retry.")
		return
	end
	EconomyService.SyncGamepasses(player)
	local recovery = MatchHandoffService.CheckRecoveryOnJoin(player)
	ArenaService.MintSnapshot(player)
	SocialService.UpsertPlayerRanking(player)
	local notice = if recovery ~= nil then "Unfinished run detected" else nil
	sendState(player, notice)
end

local function onPlayerAdded(player: Player)
	PlayerMutex.run(player, function()
		if not ProfileManager.GetProfile(player) then
			initialize(player)
		end
		return true
	end)
end
Players.PlayerAdded:Connect(onPlayerAdded)

Players.PlayerRemoving:Connect(function(player: Player)
	MatchHandoffService.Forget(player)
	ArenaService.ClearPlayer(player)
	SocialService.ClearPlayer(player)
	ProfileManager.ReleaseProfile(player)
	lastActionTime[player.UserId] = nil
end)

-- Studio Play Solo race guard
for _, player in Players:GetPlayers() do
	if ProfileManager.GetProfile(player) == nil then
		onPlayerAdded(player)
	end
end

game:BindToClose(function()
	ProfileManager.SaveAllOnShutdown()
end)

game:GetService("TeleportService").TeleportInitFailed:Connect(function(player, _, _, _, options)
	local data = options and options:GetTeleportData()
	if typeof(data) ~= "table" or typeof(data.MatchToken) ~= "string" then
		return
	end
	while player.Parent and MatchHandoffService.IsDeparting(player) do
		if
			PlayerMutex.run(player, function()
				if MatchHandoffService.CancelDeparture(player, data.MatchToken) then
					sendState(player, "Teleport failed. Please retry.")
				end
				return true
			end)
		then
			break
		end
		task.wait(0.2)
	end
end)

local function dispatch(player: Player, action: string, arg: any)
	local now = os.clock()
	local prev = lastActionTime[player.UserId]
	if prev ~= nil and (now - prev) < MIN_ACTION_INTERVAL then
		return
	end
	lastActionTime[player.UserId] = now

	if action == "RequestState" then
		if ProfileManager.GetProfile(player) == nil then
			initialize(player)
			return
		end
		sendState(player, nil)
	elseif MatchHandoffService.IsDeparting(player) then
		return
	elseif ProfileManager.IsReadOnly(player) then
		sendState(player, "Read-only mode")
	elseif action == "EquipGear" then
		sendState(player, EconomyService.EquipGear(player, arg).message)
	elseif action == "TogglePet" then
		sendState(player, EconomyService.TogglePet(player, arg).message)
	elseif action == "ConfirmStage" then
		local ok, msg = MatchHandoffService.ConfirmStage(player, arg)
		if ok then
			ModesService.AddRushPoints(player, "chapter_rush", 1)
		end
		sendState(player, msg)
	elseif action == "ResumeRecoveryRun" then
		local _ok, msg = MatchHandoffService.ResumeActiveRun(player)
		sendState(player, msg)
	elseif action == "AbandonRecoveryRun" then
		local _ok, msg = MatchHandoffService.SettleRecovery(player)
		sendState(player, msg)
	elseif action == "ClaimExpedition" then
		local res = EconomyService.ClaimExpedition(player)
		sendState(player, res.message)
	elseif action == "QuickExpedition" then
		local res = EconomyService.QuickExpedition(player)
		sendState(player, res.message)
	elseif action == "SelectPreset" then
		local res = EconomyService.SelectPreset(player, arg)
		sendState(player, res.message)
	elseif action == "EquipHero" then
		local res = EconomyService.EquipHero(player, arg)
		sendState(player, res.message)
	elseif action == "RankUpHero" then
		local res = EconomyService.RankUpHero(player, arg)
		sendState(player, res.message)
	elseif action == "SetHeroSkillLink" then
		local res = EconomyService.SetHeroSkillLink(player, arg)
		sendState(player, res.message)
	elseif action == "UpgradeGearSlot" then
		local res = EconomyService.UpgradeGearSlot(player, arg)
		sendState(player, res.message)
	elseif action == "FuseGear" then
		local res = EconomyService.FuseGear(player, arg)
		sendState(player, res.message)
	elseif action == "GearReset" then
		local res = EconomyService.GearReset(player, arg)
		sendState(player, res.message)
	elseif action == "LevelUpPet" then
		local res = EconomyService.LevelUpPet(player, arg)
		sendState(player, res.message)
	elseif action == "ResetPetLevel" then
		local res = EconomyService.ResetPetLevel(player, arg)
		sendState(player, res.message)
	elseif action == "UpgradeTraining" then
		local res = EconomyService.UpgradeTraining(player, arg)
		sendState(player, res.message)
	elseif action == "PullGacha" then
		local res = EconomyService.PullGacha(player, arg)
		if res.ok and arg == "pet_nest" then
			ModesService.AddRushPoints(player, "pet_rush", 1)
		end
		sendState(player, res.message)
	elseif action == "BuyBackpackTier" then
		local res = EconomyService.BuyBackpackTier(player, arg)
		sendState(player, res.message)
	elseif action == "RedeemPromoCode" then
		local res = EconomyService.RedeemPromoCode(player, arg)
		sendState(player, res.message)
	elseif action == "ClaimAttendance" then
		local res = EconomyService.ClaimAttendance(player)
		sendState(player, res.message)
	elseif action == "ClaimQuest" then
		local res = EconomyService.ClaimQuest(player, arg)
		sendState(player, res.message)
	elseif action == "ClaimMailbox" then
		local res = EconomyService.ClaimMailbox(player, arg)
		sendState(player, res.message)
	-- Phase 5 routes
	elseif action == "FightArena" then
		local res = ArenaService.FightOpponent(player, arg)
		if res.ok and string.sub(res.message, 1, 3) == "WIN" then
			ModesService.AddRushPoints(player, "arena_rush", 1)
		end
		sendState(player, res.message)
	elseif action == "BuyArenaShop" then
		local res = ArenaService.BuyArenaShopItem(player, arg)
		sendState(player, res.message)
	elseif action == "ChallengeTower" then
		local res = ModesService.ChallengeTowerFloor(player)
		SocialService.UpsertPlayerRanking(player)
		sendState(player, res.message)
	elseif action == "RunDungeon" then
		local res = ModesService.RunDungeon(player, arg)
		sendState(player, res.message)
	elseif action == "ClaimRushMilestone" then
		local res = ModesService.ClaimRushMilestone(player, arg)
		sendState(player, res.message)
	elseif action == "SelectBlessingPreset" then
		local res = ModesService.SelectBlessingPreset(player, arg)
		sendState(player, res.message)
	elseif action == "ToggleBlessingLock" then
		local res = ModesService.ToggleBlessingLock(player, arg)
		sendState(player, res.message)
	elseif action == "RollBlessing" then
		local res = ModesService.RollBlessing(player)
		SocialService.UpsertPlayerRanking(player)
		sendState(player, res.message)
	elseif action == "ClaimCodexSet" then
		local res = ModesService.ClaimCodexSet(player, arg)
		SocialService.UpsertPlayerRanking(player)
		sendState(player, res.message)
	elseif action == "InspectRanker" then
		local res = SocialService.InspectRankedPlayer(player, arg)
		sendState(player, res.message)
	-- Phase 6 routes
	elseif action == "ChallengeEndless" then
		local res = ModesService.ChallengeEndlessTower(player)
		SocialService.UpsertPlayerRanking(player)
		sendState(player, res.message)
	elseif action == "PrayArtifact" then
		local res = EndgameService.PrayArtifact(player, arg)
		if res.ok then
			ModesService.AddRushPoints(player, "artifact_rush", if typeof(arg) == "number" and arg >= 5 then 5 else 1)
		end
		SocialService.UpsertPlayerRanking(player)
		sendState(player, res.message)
	elseif action == "RestoreArtifact" then
		local res = EndgameService.RestoreArtifact(player, arg)
		SocialService.UpsertPlayerRanking(player)
		sendState(player, res.message)
	elseif action == "UpgradeArtifact" then
		local res = EndgameService.UpgradeArtifact(player, arg)
		SocialService.UpsertPlayerRanking(player)
		sendState(player, res.message)
	elseif action == "EquipArtifact" then
		local res = EndgameService.EquipArtifact(player, arg)
		SocialService.UpsertPlayerRanking(player)
		sendState(player, res.message)
	elseif action == "DisassembleEpicGear" then
		local res = EndgameService.DisassembleEpicGear(player, arg)
		sendState(player, res.message)
	elseif action == "CraftLegendaryPrototype" then
		local res = EndgameService.CraftLegendaryPrototype(player)
		sendState(player, res.message)
	elseif action == "UpgradeAura" then
		local res = EndgameService.UpgradeAura(player, arg)
		SocialService.UpsertPlayerRanking(player)
		sendState(player, res.message)
	elseif action == "UpgradeSkin" then
		local res = EndgameService.UpgradeSkin(player, arg)
		SocialService.UpsertPlayerRanking(player)
		sendState(player, res.message)
	elseif action == "EquipSkin" then
		local res = EndgameService.EquipSkin(player, arg)
		SocialService.UpsertPlayerRanking(player)
		sendState(player, res.message)
	elseif action == "ClaimArtifactRush" then
		local res = EndgameService.ClaimArtifactRush(player)
		sendState(player, res.message)
	end
end

lobbyActionEvent.OnServerEvent:Connect(function(player: Player, action: any, arg: any)
	if not RemoteGuard.valid(true, action, arg) then
		return
	end
	PlayerMutex.run(player, function()
		dispatch(player, action, arg)
		return true
	end)
end)

print("[LobbyServer] Initialized Phase 6 (Full Type B + Meta + Competitive + Endgame)")
