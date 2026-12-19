--!strict
-- In-Game Sub-Place Server entrypoint (Multi-Place Type B: Pooled Read-Only Server).
-- Hosts authoritative 12-Round RunSessionService with zero-trust validation & rate limiting.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SimulationQueue = require(script.SimulationQueue)
local RunSessionService = require(script.RunSessionService)
local MatchTokenHandler = require(script.MatchTokenHandler)
local AdminQAConsole = require(script.AdminQAConsole)

Players.CharacterAutoLoads = false
SimulationQueue.Start()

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
local MIN_ACTION_INTERVAL = 0.08

local function sendState(player: Player)
	if player.Parent == nil then
		return
	end
	local state = RunSessionService.GetClientState(player)
	if state ~= nil then
		runStateSyncEvent:FireClient(player, state)
		MatchTokenHandler.SaveActiveRun(player, state.round, state.hearts, state.gold, state.rerollCount)
	end
end

local function initPlayerRun(player: Player)
	local ok, _snapshot = MatchTokenHandler.VerifyAndConsume(player)
	if not ok then
		player:Kick("Invalid or expired match token. Please start from Lobby.")
		return
	end
	RunSessionService.StartNewRun(player)
	AdminQAConsole.BindPlayer(player, {
		giveItem = RunSessionService.AdminGiveItem,
		setGold = RunSessionService.AdminSetGold,
		skipRound = RunSessionService.AdminSkipRound,
		onSync = sendState,
	})
	sendState(player)
end

Players.PlayerAdded:Connect(initPlayerRun)

Players.PlayerRemoving:Connect(function(player: Player)
	RunSessionService.RemoveSession(player)
	MatchTokenHandler.ClearActiveRun(player)
	lastActionTime[player.UserId] = nil
end)

game:BindToClose(function()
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
			RunSessionService.StartNewRun(player)
		end
		sendState(player)
	elseif action == "RestartRun" then
		RunSessionService.StartNewRun(player)
		sendState(player)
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
				end
			end
		end)
		if not ok then
			sendState(player)
		end
	end
end)

print("[SubPlaceServer] Initialized Phase 4 (Type B MatchToken + ActiveRunKey + BindToClose)")
