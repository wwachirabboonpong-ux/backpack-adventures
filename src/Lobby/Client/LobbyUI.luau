--!strict
-- Modular Lobby 5-Tab Shell (Virtual 360x640, English-Only, matches ref 03).
-- Left avatar + Player name + purple CP pill; right EN / GEM / GLD badges.
-- NO UIGridLayout, NO CanvasGroup. Dispatches to 5 sibling tab modules.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared.Constants)
local UITheme = require(Shared.UI.UITheme)

local StagePrepScreen = require(script.Parent.StagePrepScreen)
local LobbyAdventureTab = require(script.Parent.LobbyAdventureTab)
local LobbyItemTab = require(script.Parent.LobbyItemTab)
local LobbyModesTab = require(script.Parent.LobbyModesTab)
local LobbyShopTab = require(script.Parent.LobbyShopTab)
local LobbyTrainTab = require(script.Parent.LobbyTrainTab)

type TabId = "SHOP" | "ITEM" | "ADVENTURE" | "TRAIN" | "MODES"
type ItemSubTab = LobbyItemTab.ItemSubTab
type EndSubTab = LobbyItemTab.EndSubTab
type ModeSubTab = LobbyModesTab.ModeSubTab
type ShopSubTab = LobbyShopTab.ShopSubTab

local Colors = UITheme.Colors

local TOP_H = 44
local NAV_H = 56
local CONTENT_Y = TOP_H
local CONTENT_H = Constants.VIRTUAL_HEIGHT - TOP_H - NAV_H -- 540

local LobbyUI = {}

local rootFrame: Frame? = nil
local playerNameLbl: TextLabel? = nil
local cpLbl: TextLabel? = nil
local energyLbl: TextLabel? = nil
local gemsLbl: TextLabel? = nil
local coinsLbl: TextLabel? = nil
local safeBadgeLbl: TextLabel? = nil
local noticeLbl: TextLabel? = nil
local recoveryModal: Frame? = nil
local recoveryDescLbl: TextLabel? = nil
local chatLogLbl: TextLabel? = nil

local navButtons: { [string]: TextButton } = {}
local navIndicators: { [string]: Frame } = {}
local dynamicLayer: Frame? = nil
local activeTab: TabId = "ADVENTURE"
local activeItemSub: ItemSubTab = "HERO"
local activeEndSub: EndSubTab = "ART"
local activeModeSub: ModeSubTab = "ARENA"
local activeShopSub: ShopSubTab = "CHESTS"
local activeAdvPopup: string? = nil -- nil | "CODE" | "QUEST"
local selectedHeroId: string = "fighter"
local currentState: { [string]: any }? = nil
local sendActionFn: ((string, any?) -> ())? = nil
local chatHistory: { string } = {}

local function emit(action: string, arg: any?)
	if sendActionFn ~= nil then
		sendActionFn(action, arg)
	end
end

local function clearChildren(frame: Frame?)
	if frame == nil then
		return
	end
	local kids = frame:GetChildren()
	for i = 1, #kids do
		kids[i]:Destroy()
	end
end

local function getChatText(): string
	if #chatHistory == 0 then
		return "[Server] Connected via TextChatService."
	end
	return chatHistory[#chatHistory]
end

local function updateChatDisplay()
	if chatLogLbl ~= nil then
		chatLogLbl.Text = getChatText()
	end
end

function LobbyUI.AppendChatLine(sender: string, text: string)
	local clean = string.gsub(text, "<[^>]->", "")
	local line = string.format("[%s]: %s", sender, clean)
	table.insert(chatHistory, line)
	while #chatHistory > 3 do
		table.remove(chatHistory, 1)
	end
	updateChatDisplay()
end

function LobbyUI.Render()
	local state = currentState
	local layer = dynamicLayer
	if state == nil or layer == nil then
		return
	end

	local profile = state.profile
	local stats = state.metaStats
	if cpLbl ~= nil then
		cpLbl.Text = string.format("CP %s", UITheme.formatCompact(stats.cp))
	end
	if energyLbl ~= nil then
		energyLbl.Text = string.format("EN %d/%d", profile.energy, state.maxEnergy or 50)
	end
	if gemsLbl ~= nil then
		gemsLbl.Text = string.format("G %s", UITheme.formatCompact(profile.gems))
	end
	if coinsLbl ~= nil then
		coinsLbl.Text = string.format("C %s", UITheme.formatCompact(profile.coins))
	end
	if safeBadgeLbl ~= nil then
		safeBadgeLbl.Visible = state.readOnly == true
	end
	if noticeLbl ~= nil and typeof(state.notice) == "string" and state.notice ~= "" then
		noticeLbl.Text = state.notice
	end
	if playerNameLbl ~= nil then
		local lp = Players.LocalPlayer
		playerNameLbl.Text = if lp ~= nil then lp.Name else "Hero"
	end

	for tabId, btn in navButtons do
		local active = tabId == activeTab
		UITheme.styleBevel(btn, if active then "TabActive" else "TabIdle")
		local ind = navIndicators[tabId]
		if ind ~= nil then
			ind.Visible = active
		end
	end

	chatLogLbl = nil
	clearChildren(layer)

	if activeTab == "ADVENTURE" then
		LobbyAdventureTab.Render(layer, state, {
			openPrep = function()
				if rootFrame then
					StagePrepScreen.Open(rootFrame, state, emit)
				end
			end,
			emit = emit,
			appendChat = LobbyUI.AppendChatLine,
			getChatText = getChatText,
			bindChatLabel = function(lbl: TextLabel)
				chatLogLbl = lbl
			end,
			getPopup = function()
				return activeAdvPopup
			end,
			setPopup = function(p: string?)
				activeAdvPopup = p
				LobbyUI.Render()
			end,
			switchTab = function(tabId: string, modeSub: string?)
				activeTab = tabId :: TabId
				if modeSub ~= nil then
					activeModeSub = modeSub :: ModeSubTab
				end
				LobbyUI.Render()
			end,
		})
	elseif activeTab == "ITEM" then
		LobbyItemTab.Render(layer, state, {
			emit = emit,
			rerender = LobbyUI.Render,
			getSubTab = function()
				return activeItemSub
			end,
			setSubTab = function(sub: ItemSubTab)
				activeItemSub = sub
			end,
			getEndSubTab = function()
				return activeEndSub
			end,
			setEndSubTab = function(sub: EndSubTab)
				activeEndSub = sub
			end,
			getSelectedHero = function()
				return selectedHeroId
			end,
			setSelectedHero = function(heroId: string)
				selectedHeroId = heroId
			end,
		})
	elseif activeTab == "TRAIN" then
		LobbyTrainTab.Render(layer, state, emit)
	elseif activeTab == "SHOP" then
		LobbyShopTab.Render(layer, state, {
			emit = emit,
			rerender = LobbyUI.Render,
			getSubTab = function()
				return activeShopSub
			end,
			setSubTab = function(sub: ShopSubTab)
				activeShopSub = sub
			end,
		})
	elseif activeTab == "MODES" then
		LobbyModesTab.Render(layer, state, {
			emit = emit,
			rerender = LobbyUI.Render,
			getSubTab = function()
				return activeModeSub
			end,
			setSubTab = function(sub: ModeSubTab)
				activeModeSub = sub
			end,
		})
	end

	if recoveryModal ~= nil then
		local rec = state.activeRunRecovery
		recoveryModal.Visible = rec ~= nil
		if rec ~= nil and recoveryDescLbl ~= nil then
			recoveryDescLbl.Text =
				string.format("Chapter %d - Round %d (%d Hearts)", rec.chapterId, rec.round, rec.hearts)
		end
	end
end

function LobbyUI.SetState(state: { [string]: any })
	currentState = state
	StagePrepScreen.Sync(state)
	LobbyUI.Render()
end

function LobbyUI.Init(safeViewport: Frame, onAction: (string, any?) -> ())
	LobbyUI.Destroy()
	sendActionFn = onAction

	local root = Instance.new("Frame")
	root.Name = "LobbyRoot"
	root.Size = UDim2.fromOffset(Constants.VIRTUAL_WIDTH, Constants.VIRTUAL_HEIGHT)
	root.BackgroundColor3 = Colors.BgDeep
	root.BorderSizePixel = 0
	root.Parent = safeViewport
	rootFrame = root

	-- Top Header matching ref 03: Avatar + Name + purple CP pill (left) | EN / GEM / GLD (right)
	local top = UITheme.makePanel(root, "TopBar", 0, 0, 360, TOP_H, Colors.Line, Colors.Panel, 15)
	local avatar = UITheme.makePanel(top, "HeroAvatar", 6, 6, 32, 32, Colors.Gold, Color3.fromRGB(48, 34, 82), 16)
	local aBody = Instance.new("Frame")
	aBody.Position = UDim2.fromOffset(9, 12)
	aBody.Size = UDim2.fromOffset(14, 16)
	aBody.BackgroundColor3 = Color3.fromRGB(56, 189, 248)
	aBody.BorderSizePixel = 0
	aBody.ZIndex = 17
	aBody.Parent = avatar
	local aHelm = Instance.new("Frame")
	aHelm.Position = UDim2.fromOffset(8, 5)
	aHelm.Size = UDim2.fromOffset(16, 8)
	aHelm.BackgroundColor3 = Colors.Gold
	aHelm.BorderSizePixel = 0
	aHelm.ZIndex = 17
	aHelm.Parent = avatar

	playerNameLbl = UITheme.makeLabel(
		top,
		"PlayerName",
		"Hero",
		44,
		4,
		102,
		16,
		10,
		Colors.Text,
		Enum.TextXAlignment.Left,
		16,
		true
	)
	local cpPill = UITheme.makePanel(top, "CpPill", 44, 21, 78, 17, Colors.Purple, Color3.fromRGB(46, 22, 86), 16)
	cpLbl = UITheme.makeLabel(cpPill, "CP", "CP 0", 2, 0, 74, 17, 8, Colors.Gold, Enum.TextXAlignment.Center, 17, true)

	local enPill = UITheme.makePanel(top, "EnPill", 150, 9, 72, 26, Colors.Cyan, Colors.BgDeep, 16)
	energyLbl =
		UITheme.makeLabel(enPill, "EN", "EN 50/50", 2, 0, 68, 26, 8, Colors.Cyan, Enum.TextXAlignment.Center, 17, true)

	local gemPill = UITheme.makePanel(top, "GemPill", 226, 9, 62, 26, Colors.Green, Colors.BgDeep, 16)
	gemsLbl =
		UITheme.makeLabel(gemPill, "GEM", "G 500", 2, 0, 58, 26, 8, Colors.Green, Enum.TextXAlignment.Center, 17, true)

	local gldPill = UITheme.makePanel(top, "GldPill", 292, 9, 62, 26, Colors.Gold, Colors.BgDeep, 16)
	coinsLbl =
		UITheme.makeLabel(gldPill, "GLD", "C 1000", 2, 0, 58, 26, 8, Colors.Gold, Enum.TextXAlignment.Center, 17, true)

	safeBadgeLbl =
		UITheme.makeLabel(top, "SafeBadge", "RO", 336, 0, 22, 12, 8, Colors.Red, Enum.TextXAlignment.Right, 18, true)
	safeBadgeLbl.Visible = false

	-- Content Frame (540 px)
	local content = Instance.new("Frame")
	content.Name = "Content"
	content.Position = UDim2.fromOffset(0, CONTENT_Y)
	content.Size = UDim2.fromOffset(360, CONTENT_H)
	content.BackgroundColor3 = Colors.BgDeep
	content.BorderSizePixel = 0
	content.Parent = root

	local dyn = Instance.new("Frame")
	dyn.Name = "DynamicLayer"
	dyn.Size = UDim2.fromOffset(360, CONTENT_H - 18)
	dyn.BackgroundTransparency = 1
	dyn.BorderSizePixel = 0
	dyn.Parent = content
	dynamicLayer = dyn

	-- Compact Notice Toast Bar right above BottomNav
	local toast = UITheme.makePanel(content, "NoticePill", 6, CONTENT_H - 19, 348, 17, Colors.Line, Colors.Panel, 12)
	noticeLbl =
		UITheme.makeLabel(toast, "Notice", "Ready", 4, 0, 340, 17, 8, Colors.Green, Enum.TextXAlignment.Center, 13)

	-- 5-Tab Bottom Nav (56 px) with Gold active bar
	local nav = UITheme.makePanel(
		root,
		"BottomNav",
		0,
		Constants.VIRTUAL_HEIGHT - NAV_H,
		360,
		NAV_H,
		Colors.Line,
		Colors.Panel,
		20
	)
	local tabs: { TabId } = { "SHOP", "ITEM", "ADVENTURE", "TRAIN", "MODES" }
	for i = 1, #tabs do
		local tab = tabs[i]
		local btn = UITheme.makeButton(
			nav,
			"Tab_" .. tab,
			tab,
			(i - 1) * 72,
			0,
			72,
			NAV_H,
			if tab == activeTab then "TabActive" else "TabIdle",
			9,
			function()
				activeTab = tab
				activeAdvPopup = nil
				LobbyUI.Render()
			end,
			21
		)
		navButtons[tab] = btn

		local ind = Instance.new("Frame")
		ind.Name = "_ActiveBar"
		ind.Position = UDim2.fromOffset(6, 0)
		ind.Size = UDim2.fromOffset(60, 3)
		ind.BackgroundColor3 = Colors.Gold
		ind.BorderSizePixel = 0
		ind.ZIndex = 23
		ind.Visible = tab == activeTab
		ind.Parent = btn
		navIndicators[tab] = ind
	end

	-- Resume / Abandon Run Recovery Modal
	local modal = UITheme.makePanel(root, "RecoveryModal", 36, 210, 288, 170, Colors.Gold, Colors.Panel, 40)
	modal.Visible = false
	recoveryModal = modal
	UITheme.makeLabel(
		modal,
		"Title",
		"UNFINISHED RUN",
		12,
		16,
		264,
		28,
		14,
		Colors.Gold,
		Enum.TextXAlignment.Center,
		41,
		true
	)
	recoveryDescLbl =
		UITheme.makeLabel(modal, "Desc", "", 12, 50, 264, 26, 10, Colors.Text, Enum.TextXAlignment.Center, 41)
	UITheme.makeButton(modal, "ResumeBtn", "RESUME", 18, 102, 118, 42, "PrimaryGold", 11, function()
		emit("ResumeRecoveryRun")
	end, 42)
	UITheme.makeButton(modal, "AbandonBtn", "ABANDON", 152, 102, 118, 42, "DangerRed", 11, function()
		emit("AbandonRecoveryRun")
	end, 42)
end

function LobbyUI.Destroy()
	StagePrepScreen.Close()
	table.clear(navButtons)
	table.clear(navIndicators)
	if rootFrame ~= nil then
		rootFrame:Destroy()
	end
	rootFrame = nil
	dynamicLayer = nil
	recoveryModal = nil
	chatLogLbl = nil
	sendActionFn = nil
end

return LobbyUI
