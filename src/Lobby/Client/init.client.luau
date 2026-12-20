--!strict
-- Lobby Place Client entrypoint (Phase 4: 360x640 Full-Screen + 5-Tab UI + TextChatService).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local installTeleportScreen = require(ReplicatedStorage.Shared.UI.TeleportScreen)
installTeleportScreen("Preparing your adventure...")
local TextChatService = game:GetService("TextChatService")
local Workspace = game:GetService("Workspace")

local LobbyLayoutController = require(script:WaitForChild("LobbyLayoutController"))
local LobbyUI = require(script:WaitForChild("LobbyUI"))

local camera = Workspace.CurrentCamera
if camera ~= nil then
	camera.CameraType = Enum.CameraType.Scriptable
end

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui

local remotes = ReplicatedStorage:WaitForChild("LobbyRemotes")
local lobbyActionEvent = remotes:WaitForChild("LobbyAction") :: RemoteEvent
local lobbyStateSyncEvent = remotes:WaitForChild("LobbyStateSync") :: RemoteEvent

local safeViewport = LobbyLayoutController.Init(playerGui)
LobbyUI.Init(safeViewport, function(action: string, arg: any?)
	lobbyActionEvent:FireServer(action, arg)
end)

lobbyStateSyncEvent.OnClientEvent:Connect(function(state: any)
	if typeof(state) == "table" then
		LobbyUI.SetState(state)
	end
end)

TextChatService.MessageReceived:Connect(function(message: TextChatMessage)
	local sender = if message.TextSource ~= nil then message.TextSource.Name else "System"
	LobbyUI.AppendChatLine(sender, message.Text)
end)

lobbyActionEvent:FireServer("RequestState")
print("[LobbyClient] Initialized Phase 4 (360x640 Full-Screen + 5-Tab Meta UI + TextChatService)")
