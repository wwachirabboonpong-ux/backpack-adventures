--!strict
-- In-Game Sub-Place Server entrypoint (Multi-Place Type B: Read-Only Snapshot + Verified MatchToken).
-- Enforces CharacterAutoLoads = false, passes real Lobby snapshot stats into RunSessionService,
-- persists full checkpoints on disconnect (NEVER clearing ActiveRun on disconnect!),
-- gates QA RestartRun to Studio only, and finalizes rewards back to Lobby via Reward Inbox.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local RunSessionService = require(script:WaitForChild("RunSessionService"))
local MatchTokenHandler = require(script:WaitForChild("MatchTokenHandler"))
local AdminQAConsole = require(script:WaitForChild("AdminQAConsole"))

Players.CharacterAutoLoads = false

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

local lastActionTime: { [number]: number } = {}
local MIN_ACTION_INTERVAL = 0.05

local function persistCheckpoint(player: Player)
	local checkpoint = RunSessionService.ExportCheckpoint(player)
	if checkpoint ~= nil then
		MatchTokenHandler.SaveFullCheckpoint(player, checkpoint)
	end
end

local function sendState(player: Player)
	if player.Parent == nil then
		return
	end
	local state = RunSessionService.GetClientState(player)
	if state ~= nil then
		runStateSyncEvent:FireClient(player, state)
		if state.phase == "Prep" or state.phase == "Battle" then
			persistCheckpoint(player)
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

Players.PlayerRemoving:Connect(function(player: Player)
	local session = RunSessionService.GetSession(player)
	if session ~= nil then
		if session.phase == "Victory" or session.phase == "Defeat" then
			MatchTokenHandler.FinalizeRunAndReturn(player, session.phase, session.round, session.reviveGemsSpent)
		else
			-- Disconnect mid-run: preserve full ActiveRunState checkpoint in MemoryStore for Resume!
			persistCheckpoint(player)
			MatchTokenHandler.ReleaseInMemoryOnly(player)
		end
	else
		MatchTokenHandler.ReleaseInMemoryOnly(player)
	end
	RunSessionService.RemoveSession(player)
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

runActionEvent.OnServerEvent:Connect(function(player: Player, action: any, arg: any)
	if typeof(action) ~= "string" then
		return
	end
	local now = os.clock()
	local prev = lastActionTime[player.UserId]
	if action ~= "SyncBoard" and prev ~= nil and (now - prev) < MIN_ACTION_INTERVAL then
		return
	end
	lastActionTime[player.UserId] = now

	if action == "RequestState" then
		if RunSessionService.GetSession(player) == nil then
			initPlayerRun(player)
			return
		end
		sendState(player)
	elseif action == "RestartRun" then
		if RunService:IsStudio() then
			RunSessionService.StartNewRun(player, MatchTokenHandler.GetVerifiedSnapshot(player))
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
	elseif action == "UsePetMimic" then
		RunSessionService.UsePetMimic(player)
		sendState(player)
	elseif action == "SetTier" then
		RunSessionService.SetTier(player, arg)
		sendState(player)
	elseif action == "StartBattle" then
		local ok = RunSessionService.RequestBattle(player, function(replayPayload, nextState)
			if player.Parent ~= nil then
				battleReplayEvent:FireClient(player, replayPayload)
				if nextState ~= nil then
					runStateSyncEvent:FireClient(player, nextState)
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
			sendState(player)
		end
	end
end)

print("[SubPlaceServer] Initialized Type B Hardened (Snapshot Stats + Checkpoints + Entitlements + Reward Inbox)")
