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

local installTeleportScreen = require(ReplicatedStorage.Shared.UI.TeleportScreen)
installTeleportScreen("Returning to camp...")
local camera = Workspace.CurrentCamera
if camera ~= nil then
	camera.CameraType = Enum.CameraType.Scriptable
end

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui

AudioController.Init()
AssetPreloader.PreloadAll()
local safeViewport = UILayoutController.Init(playerGui)
local function layer(name: string, z: number): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.Size = UDim2.fromOffset(360, 640)
	f.BackgroundTransparency = 1
	f.ZIndex = z
	f.Parent = safeViewport
	return f
end
local shop = layer("ShopScene", 1)
local fight = layer("FightScene", 2)
fight.ClipsDescendants = true
fight.Visible = false
shop.ClipsDescendants = true
local shield = layer("TransitionBlocker", 200)
shield.Active = true
shield.Visible = false
local waiting = Instance.new("TextLabel")
waiting.Size = UDim2.fromOffset(360, 32)
waiting.Position = UDim2.fromOffset(0, 608)
waiting.BackgroundColor3 = Color3.fromRGB(27, 22, 44)
waiting.TextColor3 = Color3.fromRGB(250, 204, 21)
waiting.Text = "Preparing fight..."
waiting.Font = Enum.Font.GothamBold
waiting.Visible = false
waiting.Parent = shield

-- One clock for both scenes, including the reverse trip. No reparenting item pools.
local motion: RBXScriptConnection? = nil
local function pose(p: number)
	local bottom = BattleReplayer.SetTravel(p)
	shop.Position = UDim2.fromOffset(0, bottom - 412)
end
local function settle(battle: boolean)
	if motion then
		motion:Disconnect()
		motion = nil
	end
	shop.Position = UDim2.fromOffset(0, 0)
	HeroBagPanel.SetMarketTravel(if battle then 1 else 0)
	BattleReplayer.SetTravel(1)
	shop.Visible = not battle
	fight.Visible = battle
	shield.Visible = false
	waiting.Visible = false
end
local function transition(enter: boolean, done: (() -> ())?)
	settle(not enter)
	shop.Visible = true
	fight.Visible = not enter
	if enter then
		BattleReplayer.SetTravel(0)
	else
		pose(1)
	end
	shield.Visible = true
	local elapsed = 0
	motion = game:GetService("RunService").RenderStepped:Connect(function(dt)
		elapsed += math.min(dt, 1 / 20)
		local t = math.min(1, elapsed / (if enter then 0.32 else 0.31))
		local phase = if enter then t else 1 - t
		local slide = math.clamp((phase - 0.16) / 0.84, 0, 1)
		local p = slide * slide * (3 - 2 * slide)
		HeroBagPanel.SetMarketTravel(math.clamp(phase / 0.43, 0, 1))
		fight.Visible = p > 0
		if p > 0 then
			pose(p)
		else
			shop.Position = UDim2.fromOffset(0, 0)
		end
		if t >= 1 then
			settle(enter)
			if done then
				done()
			end
		end
	end)
end
local poolOverlay = HeroBagPanel.Init(shop)
GhostCellPool.Init(poolOverlay)
SocketMarkerPool.Init(poolOverlay)
MergeLinePool.Init(poolOverlay)
BattleReplayer.Init(fight)
CodexModal.Init(safeViewport)

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local runActionEvent = remotes:WaitForChild("RunAction") :: RemoteEvent
local runStateSyncEvent = remotes:WaitForChild("RunStateSync") :: RemoteEvent
local battleReplayEvent = remotes:WaitForChild("BattleReplay") :: RemoteEvent

local latestState: any = nil
local inBattle = false
local battleRequest = 0

SettingsModal.Init(safeViewport, function()
	inBattle = false
	settle(false)
	BattleReplayer.Stop()
	HeroBagPanel.ResetLayoutPositions()
	HeroBagPanel.SetVisible(true)
	BagDragController.SetEnabled(true)
	runActionEvent:FireServer("RestartRun")
end, function()
	inBattle = false
	settle(false)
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

HeroBagPanel.OnPetActivated(function(pet)
	if pet == "phoenix" then
		runActionEvent:FireServer("ArmPhoenix")
		return
	end
	if pet ~= "mimic" then
		return
	end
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
	if latestState.phase == "Defeat" and not latestState.reviveUsed and latestState.gemsAvailable >= 100 then
		runActionEvent:FireServer("ReviveRun")
		return
	end
	if latestState.phase == "Victory" or latestState.phase == "Defeat" then
		runActionEvent:FireServer("RestartRun")
		return
	end
	inBattle = true
	battleRequest += 1
	local request = battleRequest
	shield.Visible = true
	waiting.Visible = true
	waiting.TextTransparency = 1
	waiting.BackgroundTransparency = 1
	task.delay(0.22, function()
		if request == battleRequest and waiting.Visible then
			waiting.TextTransparency = 0
			waiting.BackgroundTransparency = 0
		end
	end)
	BagDragController.SetEnabled(false)
	runActionEvent:FireServer("StartBattle")
	task.delay(12, function()
		if request == battleRequest and inBattle and waiting.Visible then
			settle(false)
			inBattle = false
			BagDragController.SetEnabled(true)
			runActionEvent:FireServer("RequestState")
		end
	end)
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
		latestState.gold or 0,
		latestState.unlockedTierId,
		latestState.lockedPairs
	)
end

runStateSyncEvent.OnClientEvent:Connect(function(state)
	latestState = state
	if not inBattle then
		applyLatestToUI()
	end
end)

battleReplayEvent.OnClientEvent:Connect(function(payload, nextState)
	if not inBattle or not waiting.Visible then
		return
	end
	if not payload then
		settle(false)
		inBattle = false
		applyLatestToUI()
		BagDragController.SetEnabled(true)
		return
	end
	local tier = latestState.tierId
	BattleReplayer.SetCompanions(latestState.pets or {}, latestState.petEnergy or 0)
	latestState = nextState or latestState
	BattleReplayer.Play(payload, payload.playerItems or {}, tier, function()
		applyLatestToUI()
		transition(false, function()
			BattleReplayer.Stop()
			inBattle = false
			HeroBagPanel.ShowMerge(latestState.lastMergedNames)
			BagDragController.SetEnabled(true)
			if latestState.phase == "Victory" and not game:GetService("RunService"):IsStudio() then
				runActionEvent:FireServer("RestartRun")
			end
		end)
	end)
	transition(true, nil)
end)

-- Request initial authoritative RunState from server
runActionEvent:FireServer("RequestState")
print("[SubPlaceClient] Initialized Phase 3 (12-Round Run + Shop + Deferred Merge + Codex + Settings)")
