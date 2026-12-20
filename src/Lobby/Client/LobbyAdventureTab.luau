--!strict
-- Lobby ADVENTURE Hub matching ref 03-adventure-hub.jpg:
-- Atmospheric Dark Forest stage + central stone Hero Pedestal island, floating left/right
-- icon rails (7-DAY/MAIL/CODE & QUEST/RANK/TOWER), bottom EXPEDITION pill, big gold START
-- flanked by ARENA shortcut, sleek 1-line TextChatService ticker, and modal popups.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextChatService = game:GetService("TextChatService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BiomeCatalog = require(Shared.Configs.BiomeCatalog)
local MetaCatalog = require(Shared.Configs.MetaCatalog)
local UITheme = require(Shared.UI.UITheme)

local Colors = UITheme.Colors

export type AdventureCallbacks = {
	openPrep: () -> (),
	emit: (action: string, arg: any?) -> (),
	appendChat: (sender: string, text: string) -> (),
	getChatText: () -> string,
	bindChatLabel: (lbl: TextLabel) -> (),
	getPopup: () -> string?,
	setPopup: (popup: string?) -> (),
	switchTab: (tabId: string, modeSub: string?) -> (),
}

local LobbyAdventureTab = {}

function LobbyAdventureTab.Render(container: Frame, state: { [string]: any }, cb: AdventureCallbacks)
	local profile = state.profile
	local exp = state.expeditionPreview
	local biome = BiomeCatalog.getBiomeForChapter(profile.bestChapter)

	-- Full-screen Atmospheric Dark Forest Stage Backdrop
	local stage = Instance.new("Frame")
	stage.Name = "AdventureStage"
	stage.Size = UDim2.fromOffset(360, 522)
	stage.BackgroundColor3 = Color3.fromRGB(16, 18, 34)
	stage.BorderSizePixel = 0
	stage.ClipsDescendants = true
	stage.ZIndex = 1
	stage.Parent = container

	local trees = {
		{ -8, 40, 52, 420, Color3.fromRGB(22, 32, 38) },
		{ 62, 70, 34, 360, Color3.fromRGB(18, 26, 36) },
		{ 146, 28, 72, 380, Color3.fromRGB(24, 38, 44) },
		{ 258, 66, 40, 370, Color3.fromRGB(18, 26, 36) },
		{ 312, 34, 58, 420, Color3.fromRGB(22, 32, 38) },
	}
	for i = 1, #trees do
		local t = trees[i]
		local trunk = Instance.new("Frame")
		trunk.Position = UDim2.fromOffset(t[1], t[2])
		trunk.Size = UDim2.fromOffset(t[3], t[4])
		trunk.BackgroundColor3 = t[5]
		trunk.BorderSizePixel = 0
		trunk.ZIndex = 1
		trunk.Parent = stage
	end
	local hill = Instance.new("Frame")
	hill.Position = UDim2.fromOffset(0, 290)
	hill.Size = UDim2.fromOffset(360, 232)
	hill.BackgroundColor3 = Color3.fromRGB(24, 42, 36)
	hill.BorderSizePixel = 0
	hill.ZIndex = 2
	hill.Parent = stage

	-- Central Stone Pedestal Island
	local islShadow = Instance.new("Frame")
	islShadow.Position = UDim2.fromOffset(52, 288)
	islShadow.Size = UDim2.fromOffset(256, 86)
	islShadow.BackgroundColor3 = Color3.fromRGB(18, 20, 38)
	islShadow.BorderSizePixel = 0
	islShadow.ZIndex = 3
	islShadow.Parent = stage
	local isc = Instance.new("UICorner")
	isc.CornerRadius = UDim.new(1, 0)
	isc.Parent = islShadow

	local island = Instance.new("Frame")
	island.Position = UDim2.fromOffset(58, 272)
	island.Size = UDim2.fromOffset(244, 82)
	island.BackgroundColor3 = Color3.fromRGB(64, 72, 122)
	island.BorderSizePixel = 0
	island.ZIndex = 3
	island.Parent = stage
	local ic = Instance.new("UICorner")
	ic.CornerRadius = UDim.new(1, 0)
	ic.Parent = island

	-- Central Hero Figure + Pet + Chest on Island
	local heroStand =
		UITheme.makePanel(stage, "HeroFigure", 136, 152, 88, 128, Colors.Gold, Color3.fromRGB(52, 32, 84), 4)
	local cape = Instance.new("Frame")
	cape.Position = UDim2.fromOffset(18, 38)
	cape.Size = UDim2.fromOffset(52, 62)
	cape.BackgroundColor3 = Color3.fromRGB(185, 28, 28)
	cape.BorderSizePixel = 0
	cape.ZIndex = 5
	cape.Parent = heroStand
	local torso = Instance.new("Frame")
	torso.Position = UDim2.fromOffset(28, 36)
	torso.Size = UDim2.fromOffset(32, 54)
	torso.BackgroundColor3 = Color3.fromRGB(56, 189, 248)
	torso.BorderSizePixel = 0
	torso.ZIndex = 6
	torso.Parent = heroStand
	local helm = Instance.new("Frame")
	helm.Position = UDim2.fromOffset(24, 14)
	helm.Size = UDim2.fromOffset(40, 24)
	helm.BackgroundColor3 = Colors.Gold
	helm.BorderSizePixel = 0
	helm.ZIndex = 6
	helm.Parent = heroStand
	local visor = Instance.new("Frame")
	visor.Position = UDim2.fromOffset(32, 22)
	visor.Size = UDim2.fromOffset(24, 8)
	visor.BackgroundColor3 = Colors.PixelOutline
	visor.BorderSizePixel = 0
	visor.ZIndex = 7
	visor.Parent = heroStand
	local heroName = profile.presets[profile.activePresetIndex].heroId or "fighter"
	UITheme.makeLabel(
		heroStand,
		"HL",
		string.upper(heroName),
		2,
		106,
		84,
		18,
		8,
		Colors.Gold,
		Enum.TextXAlignment.Center,
		7,
		true
	)

	local chest = UITheme.makePanel(stage, "StageChest", 78, 266, 46, 38, Colors.Gold, Color3.fromRGB(108, 72, 42), 5)
	UITheme.makeLabel(chest, "L", "LOOT", 0, 10, 46, 18, 8, Colors.Gold, Enum.TextXAlignment.Center, 6, true)

	local pet = UITheme.makePanel(stage, "StagePet", 232, 268, 44, 38, Colors.Cyan, Color3.fromRGB(92, 48, 136), 5)
	UITheme.makeLabel(pet, "L", "PET", 0, 10, 44, 18, 8, Colors.Cyan, Enum.TextXAlignment.Center, 6, true)

	-- Floating Top-Center Chapter & Best Round Header (no heavy box!)
	local bestPill = UITheme.makePanel(stage, "BestPill", 118, 10, 124, 22, Colors.Line, Colors.Panel, 6)
	UITheme.makeLabel(
		bestPill,
		"Best",
		string.format("Best Round %d/12", profile.bestRound),
		2,
		0,
		120,
		22,
		9,
		Colors.Text,
		Enum.TextXAlignment.Center,
		7,
		true
	)
	UITheme.makeLabel(
		stage,
		"ChTitle",
		string.format("%d %s", profile.bestChapter, biome.name),
		30,
		34,
		300,
		28,
		16,
		Colors.Text,
		Enum.TextXAlignment.Center,
		7,
		true
	)

	-- Left Floating Vertical Rail (7-DAY / MAIL / CODE)
	local mailCount = 0
	for i = 1, #profile.mailbox do
		if not profile.mailbox[i].claimed then
			mailCount += 1
		end
	end
	UITheme.makeButton(
		stage,
		"RailCheckIn",
		string.format("7-DAY\n%d/7", profile.attendance.claimedDays),
		8,
		72,
		54,
		48,
		"SuccessGreen",
		8,
		function()
			cb.emit("ClaimAttendance")
		end,
		8
	)
	UITheme.makeButton(
		stage,
		"RailMail",
		string.format("MAIL\n(%d)", mailCount),
		8,
		128,
		54,
		48,
		"SecondaryStone",
		8,
		function()
			for i = 1, #profile.mailbox do
				if not profile.mailbox[i].claimed then
					cb.emit("ClaimMailbox", profile.mailbox[i].id)
					return
				end
			end
			cb.emit("ClaimMailbox", "")
		end,
		8
	)
	UITheme.makeButton(stage, "RailCode", "PROMO\nCODE", 8, 184, 54, 48, "AccentPurple", 8, function()
		cb.setPopup(if cb.getPopup() == "CODE" then nil else "CODE")
	end, 8)

	-- Right Floating Vertical Rail (QUEST / RANK / TOWER)
	UITheme.makeButton(stage, "RailQuest", "QUESTS", 298, 72, 54, 48, "PrimaryGold", 8, function()
		cb.setPopup(if cb.getPopup() == "QUEST" then nil else "QUEST")
	end, 8)
	UITheme.makeButton(stage, "RailRank", "RANK", 298, 128, 54, 48, "SecondaryStone", 8, function()
		cb.switchTab("MODES", "RANK")
	end, 8)
	UITheme.makeButton(stage, "RailTower", "TOWER", 298, 184, 54, 48, "AccentPurple", 8, function()
		cb.switchTab("MODES", "TOWER")
	end, 8)

	-- Bottom Expedition Pill Strip (above Start button)
	local expPill = UITheme.makePanel(stage, "ExpeditionBox", 18, 368, 324, 34, Colors.Line, Colors.Panel, 8)
	UITheme.makeLabel(
		expPill,
		"ExpVal",
		string.format("EXP: +%dC +%dS +%dG", exp.coins, exp.enhanceStones, exp.gems),
		8,
		0,
		154,
		34,
		8,
		Colors.Green,
		Enum.TextXAlignment.Left,
		9
	)
	UITheme.makeButton(expPill, "ClaimExpBtn", "CLAIM", 166, 5, 72, 24, "PrimaryGold", 8, function()
		cb.emit("ClaimExpedition")
	end, 9)
	UITheme.makeButton(expPill, "QuickExpBtn", "QUICK 10", 242, 5, 76, 24, "AccentPurple", 8, function()
		cb.emit("QuickExpedition")
	end, 9)

	-- Heroic Bottom Action Row (preserving ChapterBanner.StartRunBtn path!)
	local isPractice = profile.energy < 5
	local startText = if isPractice then "PREP PRACTICE" else "STAGE PREP"
	local actionRow = Instance.new("Frame")
	actionRow.Name = "ChapterBanner"
	actionRow.Position = UDim2.fromOffset(0, 410)
	actionRow.Size = UDim2.fromOffset(360, 62)
	actionRow.BackgroundTransparency = 1
	actionRow.ZIndex = 8
	actionRow.Parent = container

	UITheme.makeButton(actionRow, "ShopShortcut", "SHOP\nCHEST", 16, 8, 76, 46, "SecondaryStone", 8, function()
		cb.switchTab("SHOP", nil)
	end, 9)
	UITheme.makeButton(
		actionRow,
		"StartRunBtn",
		startText,
		100,
		2,
		160,
		56,
		if isPractice then "AccentPurple" else "PrimaryGold",
		13,
		function()
			cb.openPrep()
		end,
		9
	)
	UITheme.makeButton(actionRow, "ArenaShortcut", "ENTER\nARENA", 268, 8, 76, 46, "SecondaryStone", 8, function()
		cb.switchTab("MODES", "ARENA")
	end, 9)

	-- Sleek 1-Line TextChatService Ticker at bottom (ref 03)
	local chatBox = UITheme.makePanel(container, "ChatBox", 8, 478, 344, 34, Colors.Line, Colors.BgDeep, 10)
	local logLbl = UITheme.makeLabel(
		chatBox,
		"ChatLog",
		cb.getChatText(),
		8,
		2,
		184,
		30,
		8,
		Colors.Muted,
		Enum.TextXAlignment.Left,
		11
	)
	cb.bindChatLabel(logLbl)

	local chatInput = Instance.new("TextBox")
	chatInput.Name = "ChatInput"
	chatInput.Position = UDim2.fromOffset(196, 6)
	chatInput.Size = UDim2.fromOffset(92, 22)
	chatInput.BackgroundColor3 = Colors.Card
	chatInput.BorderSizePixel = 0
	chatInput.Font = Enum.Font.Code
	chatInput.TextSize = 8
	chatInput.TextColor3 = Colors.Text
	chatInput.PlaceholderText = "Chat..."
	chatInput.PlaceholderColor3 = Colors.Muted
	chatInput.Text = ""
	chatInput.ZIndex = 11
	chatInput.Parent = chatBox
	UITheme.makeButton(chatBox, "SendChatBtn", "SEND", 292, 6, 46, 22, "AccentPurple", 8, function()
		local msg = chatInput.Text
		if msg == "" then
			return
		end
		chatInput.Text = ""
		pcall(function()
			local channels = TextChatService:FindFirstChild("TextChannels")
			local general = if channels ~= nil then channels:FindFirstChild("RBXGeneral") else nil
			if general ~= nil and general:IsA("TextChannel") then
				general:SendAsync(msg)
			else
				cb.appendChat("You", msg)
			end
		end)
	end, 11)

	-- Optional Popup Overlays (CODE / QUEST)
	local popup = cb.getPopup()
	if popup == "CODE" then
		local modal = UITheme.makePanel(container, "PromoModal", 30, 140, 300, 128, Colors.Gold, Colors.Panel, 30)
		UITheme.makeLabel(
			modal,
			"T",
			"REDEEM PROMO CODE",
			10,
			10,
			240,
			22,
			11,
			Colors.Gold,
			Enum.TextXAlignment.Left,
			31,
			true
		)
		UITheme.makeButton(modal, "X", "X", 262, 8, 28, 24, "DangerRed", 9, function()
			cb.setPopup(nil)
		end, 31)
		local codeInput = Instance.new("TextBox")
		codeInput.Name = "PromoInput"
		codeInput.Position = UDim2.fromOffset(14, 48)
		codeInput.Size = UDim2.fromOffset(180, 32)
		codeInput.BackgroundColor3 = Colors.BgDeep
		codeInput.BorderSizePixel = 0
		codeInput.Font = Enum.Font.Code
		codeInput.TextSize = 10
		codeInput.TextColor3 = Colors.Text
		codeInput.PlaceholderText = "OVERGEARED"
		codeInput.PlaceholderColor3 = Colors.Muted
		codeInput.Text = ""
		codeInput.ZIndex = 31
		codeInput.Parent = modal
		UITheme.makeButton(modal, "RedeemBtn", "REDEEM", 202, 48, 84, 32, "PrimaryGold", 9, function()
			cb.emit("RedeemPromoCode", codeInput.Text)
			codeInput.Text = ""
			cb.setPopup(nil)
		end, 31)
		UITheme.makeLabel(
			modal,
			"Hint",
			"Try: OVERGEARED / HERO2026 / BAGMASTER",
			14,
			92,
			272,
			20,
			8,
			Colors.Muted,
			Enum.TextXAlignment.Center,
			31
		)
	elseif popup == "QUEST" then
		local modal = UITheme.makePanel(container, "QuestsModal", 20, 110, 320, 210, Colors.Gold, Colors.Panel, 30)
		UITheme.makeLabel(
			modal,
			"T",
			string.format("QUESTS  (D:%d  W:%d)", profile.dailyPoints, profile.weeklyPoints),
			12,
			10,
			256,
			22,
			11,
			Colors.Gold,
			Enum.TextXAlignment.Left,
			31,
			true
		)
		UITheme.makeButton(modal, "X", "X", 282, 8, 28, 24, "DangerRed", 9, function()
			cb.setPopup(nil)
		end, 31)
		for i = 1, #MetaCatalog.Quests do
			local q = MetaCatalog.Quests[i]
			local claimed = profile.claimedQuests[q.id] == true
			local qCard =
				UITheme.makePanel(modal, "Q_" .. q.id, 12, 44 + (i - 1) * 50, 296, 42, Colors.Line, Colors.Card, 31)
			UITheme.makeLabel(
				qCard,
				"L",
				string.format("%s\n+%dG +%dS", q.title, q.gems, q.enhanceStones),
				8,
				4,
				190,
				34,
				8,
				Colors.Text,
				Enum.TextXAlignment.Left,
				32
			)
			UITheme.makeButton(
				qCard,
				"C",
				if claimed then "DONE" else "CLAIM",
				206,
				9,
				80,
				24,
				if claimed then "TabIdle" else "PrimaryGold",
				8,
				function()
					if not claimed then
						cb.emit("ClaimQuest", q.id)
					end
				end,
				32
			)
		end
	end
end

return LobbyAdventureTab
