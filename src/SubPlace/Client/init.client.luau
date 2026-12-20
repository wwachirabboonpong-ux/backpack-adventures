--!strict
-- In-Game Sub-Place Client entrypoint (Phase 3 Full In-Run Loop).

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UILayoutController = require(script:WaitForChild("UILayoutController"))
local HeroBagPanel = require(script:WaitForChild("HeroBagPanel"))
local GhostCellPool = require(script:WaitForChild("GhostCellPool"))
local SocketMarkerPool = require(script:WaitForChild("SocketMarkerPool"))
local MergeLinePool = require(script:WaitForChild("MergeLinePool"))
local BagDragController = require(script:WaitForChild("BagDragController"))
local BattleReplayer = require(script:WaitForChild("BattleReplayer"))
local AudioController = require(script:WaitForChild("AudioController"))
local CodexModal = require(script:WaitForChild("CodexModal"))
local SettingsModal = require(script:WaitForChild("SettingsModal"))
local AssetPreloader = require(script:WaitForChild("AssetPreloader"))

local camera = Workspace.CurrentCamera
if camera ~= nil then
	camera.CameraType = Enum.CameraType.Scriptable
end

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui

AudioController.Init()
AssetPreloader.PreloadAll()
local safeViewport = UILayoutController.Init(playerGui)
local poolOverlay = HeroBagPanel.Init(safeViewport)
GhostCellPool.Init(poolOverlay)
SocketMarkerPool.Init(poolOverlay)
MergeLinePool.Init(poolOverlay)
BattleReplayer.Init(safeViewport)
CodexModal.Init(safeViewport)

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local runActionEvent = remotes:WaitForChild("RunAction") :: RemoteEvent
local runStateSyncEvent = remotes:WaitForChild("RunStateSync") :: RemoteEvent
local battleReplayEvent = remotes:WaitForChild("BattleReplay") :: RemoteEvent

local latestState: any = nil
local inBattle = false

SettingsModal.Init(safeViewport, function()
	inBattle = false
	BattleReplayer.Stop()
	HeroBagPanel.ResetLayoutPositions()
	HeroBagPanel.SetVisible(true)
	BagDragController.SetEnabled(true)
	runActionEvent:FireServer("RestartRun")
end, function()
	inBattle = false
	BattleReplayer.Stop()
	HeroBagPanel.ResetLayoutPositions()
	HeroBagPanel.SetVisible(true)
	BagDragController.SetEnabled(true)
	runActionEvent:FireServer("AbandonRun")
end)

BagDragController.Init({
	onSyncBoard = function(items)
		runActionEvent:FireServer("SyncBoard", items)
	end,
	onSellItem = function(uid)
		runActionEvent:FireServer("SellItem", uid)
	end,
	onBuyShopSlot = function(payload)
		runActionEvent:FireServer("BuyShopSlot", payload)
	end,
	onCycleTier = function(nextTier)
		runActionEvent:FireServer("SetTier", nextTier)
	end,
})

HeroBagPanel.OnShopBuyActivated(function(slotIndex)
	AudioController.PlaySFX("ui_buy", false, 1)
	runActionEvent:FireServer("BuyShopSlot", slotIndex)
end)

HeroBagPanel.OnShopLockActivated(function(slotIndex)
	runActionEvent:FireServer("ToggleShopLock", slotIndex)
end)

HeroBagPanel.OnRerollActivated(function()
	AudioController.PlaySFX("ui_reroll", false, 1)
	runActionEvent:FireServer("RerollShop")
end)

HeroBagPanel.OnMimicActivated(function()
	AudioController.PlaySFX("ui_merge_done", false, 1)
	runActionEvent:FireServer("UsePetMimic")
end)

HeroBagPanel.OnCodexActivated(function()
	local disc = if latestState ~= nil then (latestState.discoveredIds or {}) else {}
	CodexModal.Show(disc)
end)

HeroBagPanel.OnSettingsActivated(function()
	SettingsModal.Show()
end)

HeroBagPanel.OnStartBattleActivated(function()
	if inBattle or latestState == nil then
		return
	end
	if latestState.phase == "Defeat" and not latestState.reviveUsed then
		runActionEvent:FireServer("ReviveRun")
		return
	end
	if latestState.phase == "Victory" or latestState.phase == "Defeat" then
		runActionEvent:FireServer("RestartRun")
		return
	end
	inBattle = true
	BagDragController.SetEnabled(false)
	runActionEvent:FireServer("StartBattle")
end)

local function applyLatestToUI()
	if latestState == nil then
		return
	end
	BattleReplayer.SetSpeed3xUnlocked(latestState.speed3xUnlocked == true)
	HeroBagPanel.ApplyRunMeta(latestState)
	BagDragController.ApplyServerState(
		latestState.items or {},
		latestState.shopSlots or {},
		latestState.tierId or "Base",
		latestState.gold or 0
	)
end

runStateSyncEvent.OnClientEvent:Connect(function(state)
	latestState = state
	if not inBattle then
		applyLatestToUI()
	end
end)

battleReplayEvent.OnClientEvent:Connect(function(payload)
	HeroBagPanel.AnimateOutToBattle(function()
		BattleReplayer.Play(
			payload,
			payload.playerItems or {},
			if latestState ~= nil then latestState.tierId else "Base",
			function()
				inBattle = false
				applyLatestToUI()
				HeroBagPanel.AnimateInFromBattle(if latestState ~= nil then latestState.lastMergedNames else nil)
				BagDragController.SetEnabled(true)
			end
		)
	end)
end)

-- Request initial authoritative RunState from server
runActionEvent:FireServer("RequestState")
print("[SubPlaceClient] Initialized Phase 3 (12-Round Run + Shop + Deferred Merge + Codex + Settings)")
