--!strict
-- In-Game Sub-Place Server entrypoint (Multi-Place Type B: Read-Only Snapshot + Verified MatchToken).
-- Enforces CharacterAutoLoads = false, passes real Lobby snapshot stats into RunSessionService,
-- persists full checkpoints on disconnect (NEVER clearing ActiveRun on disconnect!),
-- gates QA RestartRun to Studio only, and finalizes rewards back to Lobby via ProfileStore messages.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local RunSessionService = require(script:WaitForChild("RunSessionService"))
local MatchTokenHandler = require(script:WaitForChild("MatchTokenHandler"))
local AdminQAConsole = require(script:WaitForChild("AdminQAConsole"))

Players.CharacterAutoLoads = false
local Deployment = require(ReplicatedStorage.Shared.Configs.Deployment)
if not RunService:IsStudio() and (Players.MaxPlayers < 15 or Players.MaxPlayers > 25) then
	warn(string.format("Set SubPlace capacity to %d players (15-25 supported)", Deployment.TargetPlayers))
end

-- Ensure Remotes folder
local remotes = ReplicatedStorage:FindFirstChild("Remotes") :: Folder?
if remotes == nil then
	remotes = Instance.new("Folder")
	remotes.Name = "Remotes"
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

local runActionEvent = ensureRemoteEvent("RunAction")
local runStateSyncEvent = ensureRemoteEvent("RunStateSync")
local battleReplayEvent = ensureRemoteEvent("BattleReplay")

local PlayerMutex = require(ReplicatedStorage.Shared.Engine.PlayerMutex)
local RemoteGuard = require(ReplicatedStorage.Shared.Engine.RemoteGuard)
local lastActionTime: { [number]: number } = {}
local MIN_ACTION_INTERVAL = 0.05

local function persistCheckpoint(player: Player)
	if not MatchTokenHandler.GetVerifiedSnapshot(player) or MatchTokenHandler.PendingOutcome(player) then
		return
	end
	local checkpoint = RunSessionService.ExportCheckpoint(player)
	if checkpoint ~= nil then
		MatchTokenHandler.SaveFullCheckpoint(player, checkpoint)
	end
end

local queued: { [Player]: boolean } = {}
local function queueCheckpoint(player: Player)
	if queued[player] then
		return
	end
	queued[player] = true
	task.delay(1, function()
		queued[player] = nil
		if player.Parent then
			persistCheckpoint(player)
		end
	end)
end

local function sendState(player: Player)
	if player.Parent == nil then
		return
	end
	local state = RunSessionService.GetClientState(player)
	if state ~= nil then
		runStateSyncEvent:FireClient(player, state)
		if state.phase == "Prep" or state.phase == "Battle" then
			queueCheckpoint(player)
		end
	end
end

local function initPlayerRun(player: Player)
	local ok, snapshot = MatchTokenHandler.VerifyAndConsume(player)
	if not ok then
		player:Kick("Invalid or expired match token. Please start from Lobby.")
		return
	end
	RunSessionService.StartNewRun(player, snapshot)
	persistCheckpoint(player)
	AdminQAConsole.BindPlayer(player, {
		giveItem = RunSessionService.AdminGiveItem,
		setGold = RunSessionService.AdminSetGold,
		skipRound = RunSessionService.AdminSkipRound,
		setPetEnergy = RunSessionService.AdminSetPetEnergy,
		setHearts = RunSessionService.AdminSetHearts,
		onSync = sendState,
	})
	sendState(player)
end

Players.PlayerAdded:Connect(initPlayerRun)
game:GetService("TeleportService").TeleportInitFailed:Connect(function(player)
	MatchTokenHandler.ResetReturn(player)
end)

Players.PlayerRemoving:Connect(function(player: Player)
	local session = RunSessionService.GetSession(player)
	if session ~= nil then
		local pending = MatchTokenHandler.PendingOutcome(player)
		if pending or session.phase == "Victory" or session.phase == "Defeat" then
			MatchTokenHandler.FinalizeRunAndReturn(
				player,
				pending or session.phase,
				session.round,
				session.reviveGemsSpent
			)
		else
			-- Disconnect mid-run: preserve full ActiveRunState checkpoint in MemoryStore for Resume!
			persistCheckpoint(player)
		end
	end
	MatchTokenHandler.ReleaseInMemoryOnly(player)
	RunSessionService.RemoveSession(player)
	MatchTokenHandler.ResetReturn(player)
	lastActionTime[player.UserId] = nil
end)

game:BindToClose(function()
	for _, player in Players:GetPlayers() do
		persistCheckpoint(player)
	end
	MatchTokenHandler.PersistAllOnClose()
end)

-- Handle players already present (Studio Play Solo race guard)
for _, player in Players:GetPlayers() do
	if RunSessionService.GetSession(player) == nil then
		initPlayerRun(player)
	end
end

local function dispatch(player: Player, action: string, arg: any)
	local now = os.clock()
	local prev = lastActionTime[player.UserId]
	if prev ~= nil and (now - prev) < MIN_ACTION_INTERVAL then
		if action == "StartBattle" then
			battleReplayEvent:FireClient(player, nil)
		end
		return
	end
	lastActionTime[player.UserId] = now

	local pending = MatchTokenHandler.PendingOutcome(player)
	if pending then
		if action == "StartBattle" then
			battleReplayEvent:FireClient(player, nil)
		end
		if action == "RestartRun" or action == "AbandonRun" then
			local session = RunSessionService.GetSession(player)
			if session then
				MatchTokenHandler.FinalizeRunAndReturn(player, pending, session.round, session.reviveGemsSpent)
			end
		end
		return
	end
	if not RunService:IsStudio() and not MatchTokenHandler.GetVerifiedSnapshot(player) then
		if action == "StartBattle" then
			battleReplayEvent:FireClient(player, nil)
		end
		if action == "RestartRun" or action == "AbandonRun" then
			MatchTokenHandler.ReturnToLobby(player)
		end
		return
	end

	if action == "RequestState" then
		if RunSessionService.GetSession(player) == nil then
			return
		end
		sendState(player)
	elseif action == "RestartRun" then
		if RunService:IsStudio() then
			local snapshot = MatchTokenHandler.GetVerifiedSnapshot(player)
			if not snapshot then
				initPlayerRun(player)
				return
			end
			RunSessionService.StartNewRun(player, snapshot)
			sendState(player)
		else
			local session = RunSessionService.GetSession(player)
			if session ~= nil and (session.phase == "Victory" or session.phase == "Defeat") then
				MatchTokenHandler.FinalizeRunAndReturn(player, session.phase, session.round, session.reviveGemsSpent)
			end
		end
	elseif action == "AbandonRun" then
		local session = RunSessionService.GetSession(player)
		if session ~= nil then
			MatchTokenHandler.FinalizeRunAndReturn(player, "Abandon", session.round, session.reviveGemsSpent)
		end
	elseif action == "ReviveRun" then
		RunSessionService.ReviveRun(player)
		sendState(player)
	elseif action == "SyncBoard" then
		RunSessionService.SyncBoard(player, arg)
		sendState(player)
	elseif action == "BuyShopSlot" then
		RunSessionService.BuyShopSlot(player, arg)
		sendState(player)
	elseif action == "ToggleShopLock" then
		RunSessionService.ToggleShopLock(player, arg)
		sendState(player)
	elseif action == "RerollShop" then
		RunSessionService.RerollShop(player)
		sendState(player)
	elseif action == "SellItem" then
		RunSessionService.SellItem(player, arg)
		sendState(player)
	elseif action == "ArmPhoenix" then
		RunSessionService.ArmPhoenix(player)
		sendState(player)
	elseif action == "UsePetMimic" then
		RunSessionService.UsePetMimic(player)
		sendState(player)
	elseif action == "SetTier" then
		RunSessionService.SetTier(player, arg)
		sendState(player)
	elseif action == "StartBattle" then
		local ok = RunSessionService.RequestBattle(player, function(replayPayload, nextState)
			if player.Parent ~= nil then
				battleReplayEvent:FireClient(player, replayPayload, nextState)
				if nextState ~= nil then
					if nextState.phase == "Prep" then
						persistCheckpoint(player)
					elseif nextState.phase == "Victory" then
						MatchTokenHandler.FinalizeRunAndReturn(
							player,
							"Victory",
							nextState.round,
							nextState.reviveGemsSpent or 0
						)
					end
				end
			end
		end)
		if not ok then
			battleReplayEvent:FireClient(player, nil)
			sendState(player)
		end
	end
end

runActionEvent.OnServerEvent:Connect(function(player: Player, action: any, arg: any)
	if not RemoteGuard.valid(false, action, arg) then
		return
	end
	local handled = PlayerMutex.run(player, function()
		dispatch(player, action, arg)
		return true
	end)
	if not handled and action == "StartBattle" and player.Parent then
		battleReplayEvent:FireClient(player, nil)
	end
end)

print("[SubPlaceServer] Initialized Type B Hardened (Snapshot Stats + Checkpoints + Entitlements + Reward Inbox)")
