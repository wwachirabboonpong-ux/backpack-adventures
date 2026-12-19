--!strict
-- Lobby 5-Tab UI (Virtual 360x640, English-Only, crisp Enum.Font.Code text).
-- NO UIGridLayout, NO CanvasGroup. Uses TextChatService for compliant Adventure chat.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextChatService = game:GetService("TextChatService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared.Constants)
local MetaCatalog = require(Shared.Configs.MetaCatalog)
local Phase5Catalog = require(Shared.Configs.Phase5Catalog)
local Phase5Engine = require(Shared.Engine.Phase5Engine)
local BiomeCatalog = require(Shared.Configs.BiomeCatalog)
local Phase6Catalog = require(Shared.Configs.Phase6Catalog)
local Phase6Engine = require(Shared.Engine.Phase6Engine)

type TabId = "SHOP" | "ITEM" | "ADVENTURE" | "TRAIN" | "MODES"
type ItemSubTab = "HERO" | "GEAR" | "PET" | "BLESS" | "END"
type EndSubTab = "ART" | "CRAFT" | "AURA" | "SKIN"
type ModeSubTab = "ARENA" | "TOWER" | "DUNG" | "RANK"

local function hexToColor3(hex: string): Color3
	local clean = string.gsub(hex, "#", "")
	local r = tonumber(string.sub(clean, 1, 2), 16) or 0
	local g = tonumber(string.sub(clean, 3, 4), 16) or 0
	local b = tonumber(string.sub(clean, 5, 6), 16) or 0
	return Color3.fromRGB(r, g, b)
end

local COLOR_BG_DEEP = hexToColor3(Constants.PALETTE_HEX.BackgroundDeep)
local COLOR_PANEL = hexToColor3(Constants.PALETTE_HEX.PanelFill)
local COLOR_CARD = Color3.fromRGB(36, 29, 58)
local COLOR_CARD_ALT = Color3.fromRGB(46, 38, 74)
local COLOR_LINE = hexToColor3(Constants.PALETTE_HEX.GridLine)
local COLOR_GOLD = hexToColor3(Constants.PALETTE_HEX.SocketGold)
local COLOR_GREEN = hexToColor3(Constants.PALETTE_HEX.BuffGreen)
local COLOR_CYAN = hexToColor3(Constants.PALETTE_HEX.MergeCyan)
local COLOR_RED = hexToColor3(Constants.PALETTE_HEX.InvalidRed)
local COLOR_ACCENT = Color3.fromRGB(180, 118, 22)
local COLOR_PURPLE = Color3.fromRGB(91, 33, 182)
local COLOR_TEXT = Color3.fromRGB(241, 245, 249)
local COLOR_MUTED = Color3.fromRGB(148, 163, 184)

local TOP_H = 42
local NAV_H = 56
local CONTENT_Y = TOP_H
local CONTENT_H = Constants.VIRTUAL_HEIGHT - TOP_H - NAV_H -- 542

local LobbyUI = {}

local rootFrame: Frame? = nil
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
local dynamicLayer: Frame? = nil
local activeTab: TabId = "ADVENTURE"
local activeItemSub: ItemSubTab = "HERO"
local activeEndSub: EndSubTab = "ART"
local activeModeSub: ModeSubTab = "ARENA"
local currentState: { [string]: any }? = nil
local sendActionFn: ((string, any?) -> ())? = nil
local chatHistory: { string } = {}

local function formatCompact(n: number): string
	local v = math.floor(n)
	if v >= 1000000 then
		return string.format("%.1fM", v / 1000000)
	elseif v >= 10000 then
		return string.format("%.1fK", v / 1000)
	end
	return tostring(v)
end

local function makeBox(
	parent: Instance,
	name: string,
	x: number,
	y: number,
	w: number,
	h: number,
	bg: Color3,
	strokeColor: Color3,
	z: number?
): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.Position = UDim2.fromOffset(math.round(x), math.round(y))
	f.Size = UDim2.fromOffset(math.round(w), math.round(h))
	f.BackgroundColor3 = bg
	f.BorderSizePixel = 0
	f.ZIndex = z or 2
	f.Parent = parent

	local s = Instance.new("UIStroke")
	s.Color = strokeColor
	s.Thickness = 1
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = f
	return f
end

local function makeLabel(
	parent: Instance,
	name: string,
	text: string,
	x: number,
	y: number,
	w: number,
	h: number,
	textSize: number,
	color: Color3,
	alignX: Enum.TextXAlignment?,
	z: number?
): TextLabel
	local lbl = Instance.new("TextLabel")
	lbl.Name = name
	lbl.BackgroundTransparency = 1
	lbl.Position = UDim2.fromOffset(math.round(x), math.round(y))
	lbl.Size = UDim2.fromOffset(math.round(w), math.round(h))
	lbl.Font = Enum.Font.Code
	lbl.TextSize = textSize
	lbl.TextColor3 = color
	lbl.TextXAlignment = alignX or Enum.TextXAlignment.Left
	lbl.TextYAlignment = Enum.TextYAlignment.Center
	lbl.TextWrapped = true
	lbl.Text = text
	lbl.ZIndex = z or 3
	lbl.Parent = parent
	return lbl
end

local function makeBtn(
	parent: Instance,
	name: string,
	text: string,
	x: number,
	y: number,
	w: number,
	h: number,
	bg: Color3,
	textColor: Color3,
	textSize: number,
	onClick: () -> (),
	z: number?
): TextButton
	local btn = Instance.new("TextButton")
	btn.Name = name
	btn.Position = UDim2.fromOffset(math.round(x), math.round(y))
	btn.Size = UDim2.fromOffset(math.round(w), math.round(h))
	btn.BackgroundColor3 = bg
	btn.BorderSizePixel = 0
	btn.Font = Enum.Font.Code
	btn.TextSize = textSize
	btn.TextColor3 = textColor
	btn.Text = text
	btn.ZIndex = z or 4
	btn.Parent = parent

	local s = Instance.new("UIStroke")
	s.Color = COLOR_LINE
	s.Thickness = 1
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = btn

	btn.Activated:Connect(onClick)
	return btn
end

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

local function updateChatDisplay()
	if chatLogLbl == nil then
		return
	end
	if #chatHistory == 0 then
		chatLogLbl.Text = "[Chat] Connected via TextChatService."
	else
		chatLogLbl.Text = table.concat(chatHistory, "\n")
	end
end

function LobbyUI.AppendChatLine(sender: string, text: string)
	local clean = string.gsub(text, "<[^>]->", "")
	local line = string.format("%s: %s", sender, clean)
	table.insert(chatHistory, line)
	while #chatHistory > 3 do
		table.remove(chatHistory, 1)
	end
	updateChatDisplay()
end

local function renderAdventure(container: Frame, state: { [string]: any })
	local profile = state.profile
	local exp = state.expeditionPreview
	local maxEn = state.maxEnergy or 50
	local monthlyTag = if state.monthlyActive then " [MONTHLY]" else ""

	-- Chapter Hero Banner (dynamic Biome from BiomeCatalog)
	local biome = BiomeCatalog.getBiomeForChapter(profile.bestChapter)
	local banner = makeBox(container, "ChapterBanner", 10, 8, 340, 128, COLOR_CARD, COLOR_GOLD, 2)
	makeLabel(
		banner,
		"ChTitle",
		string.format("CHAPTER %d: %s", profile.bestChapter, string.upper(biome.name)),
		10,
		6,
		320,
		22,
		12,
		COLOR_GOLD,
		Enum.TextXAlignment.Center,
		3
	)
	makeLabel(
		banner,
		"ChBest",
		string.format(
			"Best Round: %d/12  |  Hero: %s%s",
			profile.bestRound,
			profile.presets[profile.activePresetIndex].heroId,
			monthlyTag
		),
		10,
		28,
		320,
		18,
		9,
		COLOR_TEXT,
		Enum.TextXAlignment.Center,
		3
	)
	local isPractice = profile.energy < 5
	local startText = if isPractice then "PRACTICE RUN (0 EN)" else "START CHAPTER 1 (5 EN)"
	makeBtn(
		banner,
		"StartRunBtn",
		startText,
		50,
		54,
		240,
		42,
		if isPractice then COLOR_PURPLE else COLOR_ACCENT,
		COLOR_TEXT,
		12,
		function()
			emit("StartRun", 1)
		end,
		4
	)
	makeLabel(
		banner,
		"EnergyHint",
		string.format("EN %d/%d  |  Next +1 in %ds", profile.energy, maxEn, state.nextEnergySec or 0),
		10,
		100,
		320,
		18,
		9,
		COLOR_CYAN,
		Enum.TextXAlignment.Center,
		3
	)

	-- Expedition 24h Card
	local expBox = makeBox(container, "ExpeditionBox", 10, 144, 340, 74, COLOR_CARD, COLOR_LINE, 2)
	makeLabel(expBox, "ExpTitle", "EXPEDITION (24H CAP)", 10, 6, 200, 18, 10, COLOR_GOLD, Enum.TextXAlignment.Left, 3)
	makeLabel(
		expBox,
		"ExpVal",
		string.format("+%d Coins  +%d Stones  +%d Gems", exp.coins, exp.enhanceStones, exp.gems),
		10,
		26,
		320,
		16,
		9,
		COLOR_GREEN,
		Enum.TextXAlignment.Left,
		3
	)
	makeBtn(expBox, "ClaimExpBtn", "CLAIM", 10, 44, 150, 24, COLOR_CARD_ALT, COLOR_GOLD, 10, function()
		emit("ClaimExpedition")
	end, 4)
	makeBtn(expBox, "QuickExpBtn", "QUICK 10 EN", 174, 44, 156, 24, COLOR_PURPLE, COLOR_TEXT, 10, function()
		emit("QuickExpedition")
	end, 4)

	-- Daily Actions Row (7-Day Attendance + Mailbox)
	local actRow = makeBox(container, "DailyRow", 10, 226, 340, 48, COLOR_CARD, COLOR_LINE, 2)
	makeBtn(
		actRow,
		"CheckInBtn",
		string.format("7-DAY CHECKIN (%d/7)", profile.attendance.claimedDays),
		8,
		10,
		162,
		28,
		COLOR_CARD_ALT,
		COLOR_GREEN,
		9,
		function()
			emit("ClaimAttendance")
		end,
		4
	)
	local mailCount = 0
	for i = 1, #profile.mailbox do
		if not profile.mailbox[i].claimed then
			mailCount += 1
		end
	end
	makeBtn(
		actRow,
		"MailBtn",
		string.format("MAILBOX (%d)", mailCount),
		178,
		10,
		154,
		28,
		COLOR_CARD_ALT,
		COLOR_GOLD,
		9,
		function()
			for i = 1, #profile.mailbox do
				if not profile.mailbox[i].claimed then
					emit("ClaimMailbox", profile.mailbox[i].id)
					return
				end
			end
			emit("ClaimMailbox", "")
		end,
		4
	)

	-- Quests Box
	local qBox = makeBox(container, "QuestsBox", 10, 282, 340, 90, COLOR_CARD, COLOR_LINE, 2)
	makeLabel(
		qBox,
		"QTitle",
		string.format("QUESTS  |  Daily: %d  Weekly: %d", profile.dailyPoints, profile.weeklyPoints),
		10,
		4,
		320,
		18,
		9,
		COLOR_GOLD,
		Enum.TextXAlignment.Left,
		3
	)
	for i = 1, #MetaCatalog.Quests do
		local q = MetaCatalog.Quests[i]
		local claimed = profile.claimedQuests[q.id] == true
		local yOff = 24 + (i - 1) * 21
		makeLabel(qBox, "QLbl_" .. q.id, q.title, 10, yOff, 210, 18, 9, COLOR_TEXT, Enum.TextXAlignment.Left, 3)
		makeBtn(
			qBox,
			"QBtn_" .. q.id,
			if claimed then "CLAIMED" else "CLAIM",
			230,
			yOff,
			100,
			18,
			if claimed then COLOR_BG_DEEP else COLOR_ACCENT,
			if claimed then COLOR_MUTED else COLOR_TEXT,
			8,
			function()
				if not claimed then
					emit("ClaimQuest", q.id)
				end
			end,
			4
		)
	end

	-- Promo Code Box
	local promoBox = makeBox(container, "PromoBox", 10, 380, 340, 46, COLOR_CARD, COLOR_LINE, 2)
	local codeInput = Instance.new("TextBox")
	codeInput.Name = "PromoInput"
	codeInput.Position = UDim2.fromOffset(10, 10)
	codeInput.Size = UDim2.fromOffset(220, 26)
	codeInput.BackgroundColor3 = COLOR_BG_DEEP
	codeInput.BorderSizePixel = 0
	codeInput.Font = Enum.Font.Code
	codeInput.TextSize = 10
	codeInput.TextColor3 = COLOR_TEXT
	codeInput.PlaceholderText = "Code: OVERGEARED"
	codeInput.PlaceholderColor3 = COLOR_MUTED
	codeInput.ClearTextOnFocus = false
	codeInput.Text = ""
	codeInput.ZIndex = 4
	codeInput.Parent = promoBox
	makeBtn(promoBox, "RedeemBtn", "REDEEM", 238, 10, 92, 26, COLOR_ACCENT, COLOR_TEXT, 9, function()
		emit("RedeemPromoCode", codeInput.Text)
		codeInput.Text = ""
	end, 4)

	-- Compliant TextChatService Bar
	local chatBox = makeBox(container, "ChatBox", 10, 434, 340, 82, COLOR_BG_DEEP, COLOR_LINE, 2)
	chatLogLbl = makeLabel(chatBox, "ChatLog", "", 8, 4, 324, 44, 8, COLOR_MUTED, Enum.TextXAlignment.Left, 3)
	chatLogLbl.TextYAlignment = Enum.TextYAlignment.Top
	updateChatDisplay()

	local chatInput = Instance.new("TextBox")
	chatInput.Name = "ChatInput"
	chatInput.Position = UDim2.fromOffset(8, 52)
	chatInput.Size = UDim2.fromOffset(244, 24)
	chatInput.BackgroundColor3 = COLOR_CARD
	chatInput.BorderSizePixel = 0
	chatInput.Font = Enum.Font.Code
	chatInput.TextSize = 9
	chatInput.TextColor3 = COLOR_TEXT
	chatInput.PlaceholderText = "Say hi (TextChatService)..."
	chatInput.PlaceholderColor3 = COLOR_MUTED
	chatInput.Text = ""
	chatInput.ZIndex = 4
	chatInput.Parent = chatBox

	makeBtn(chatBox, "SendChatBtn", "SEND", 258, 52, 74, 24, COLOR_PURPLE, COLOR_TEXT, 9, function()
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
				LobbyUI.AppendChatLine("You", msg)
			end
		end)
	end, 4)
end

local function renderItemTab(container: Frame, state: { [string]: any })
	local profile = state.profile

	-- Preset bar + 5 Sub-tabs (HERO | GEAR | PET | BLESS | END)
	makeBtn(
		container,
		"Preset1",
		"P1",
		8,
		8,
		36,
		26,
		if profile.activePresetIndex == 1 then COLOR_PURPLE else COLOR_CARD,
		if profile.activePresetIndex == 1 then COLOR_GOLD else COLOR_MUTED,
		8,
		function()
			emit("SelectPreset", 1)
		end
	)
	makeBtn(
		container,
		"Preset2",
		"P2",
		48,
		8,
		36,
		26,
		if profile.activePresetIndex == 2 then COLOR_PURPLE else COLOR_CARD,
		if profile.activePresetIndex == 2 then COLOR_GOLD else COLOR_MUTED,
		8,
		function()
			emit("SelectPreset", 2)
		end
	)

	local subs: { ItemSubTab } = { "HERO", "GEAR", "PET", "BLESS", "END" }
	for i = 1, #subs do
		local sub = subs[i]
		local active = activeItemSub == sub
		makeBtn(
			container,
			"Sub_" .. sub,
			sub,
			92 + (i - 1) * 52,
			8,
			48,
			26,
			if active then COLOR_ACCENT else COLOR_CARD,
			COLOR_TEXT,
			8,
			function()
				activeItemSub = sub
				LobbyUI.Render()
			end
		)
	end

	if activeItemSub == "HERO" then
		local preset = profile.presets[profile.activePresetIndex]
		local y = 44
		for i = 1, math.min(9, #MetaCatalog.Heroes) do
			local h = MetaCatalog.Heroes[i]
			local owned = profile.ownedHeroes[h.id]
			local isEq = preset ~= nil and preset.heroId == h.id
			local card =
				makeBox(container, "H_" .. h.id, 10, y, 340, 46, COLOR_CARD, if isEq then COLOR_GOLD else COLOR_LINE, 2)
			local title = string.format("%s [%s %s]", h.name, h.heroClass, h.rarity)
			makeLabel(
				card,
				"T",
				title,
				8,
				4,
				210,
				18,
				9,
				if owned ~= nil then COLOR_TEXT else COLOR_MUTED,
				Enum.TextXAlignment.Left,
				3
			)
			local unlockedSlots = (if owned ~= nil and owned.stars >= 4 then 1 else 0)
				+ (if owned ~= nil and owned.stars >= 8 then 1 else 0)
			local linkedCount = if owned ~= nil and owned.skillLinks ~= nil then #owned.skillLinks else 0
			local info = if owned ~= nil
				then string.format(
					"%d* | Shd:%d | +%d%% | Lnk:%d/%d",
					owned.stars,
					owned.shards,
					h.ownershipBonusPct,
					linkedCount,
					unlockedSlots
				)
				else string.format("Locked | Link: %s", h.skillLinkDesc)
			makeLabel(card, "I", info, 8, 22, 210, 18, 8, COLOR_MUTED, Enum.TextXAlignment.Left, 3)
			if owned ~= nil then
				makeBtn(
					card,
					"Eq",
					if isEq then "EQ" else "USE",
					224,
					10,
					46,
					26,
					if isEq then COLOR_GREEN else COLOR_CARD_ALT,
					if isEq then COLOR_BG_DEEP else COLOR_TEXT,
					8,
					function()
						emit("EquipHero", h.id)
					end,
					4
				)
				makeBtn(card, "Up", "STAR+", 276, 10, 56, 26, COLOR_ACCENT, COLOR_TEXT, 8, function()
					emit("RankUpHero", h.id)
				end, 4)
			end
			y += 51
		end
	elseif activeItemSub == "GEAR" then
		makeLabel(
			container,
			"MatsLbl",
			string.format(
				"Stones: %d  |  Blueprints: %d  |  Items: %d",
				profile.enhanceStones,
				profile.blueprints,
				#profile.gearInventory
			),
			10,
			42,
			340,
			18,
			9,
			COLOR_CYAN,
			Enum.TextXAlignment.Center
		)
		local y = 64
		for i = 1, #MetaCatalog.GearSlots do
			local slot = MetaCatalog.GearSlots[i]
			local lv = profile.gearSlotLevels[slot] or 1
			local stoneCost = MetaCatalog.getGearSlotStoneCost(lv)
			local card = makeBox(container, "Slot_" .. slot, 10, y, 340, 38, COLOR_CARD, COLOR_LINE, 2)
			makeLabel(
				card,
				"S",
				string.format("%s Slot  LV.%d/%d", slot, lv, MetaCatalog.MAX_GEAR_SLOT_LEVEL),
				8,
				8,
				200,
				22,
				9,
				COLOR_TEXT,
				Enum.TextXAlignment.Left,
				3
			)
			makeBtn(
				card,
				"Up",
				string.format("UP (%dS)", stoneCost),
				224,
				6,
				106,
				26,
				COLOR_ACCENT,
				COLOR_TEXT,
				9,
				function()
					emit("UpgradeGearSlot", slot)
				end,
				4
			)
			y += 42
		end

		-- Fuse 3 matching distinct items button + inventory preview
		local invBox = makeBox(container, "GearInv", 10, 322, 340, 190, COLOR_BG_DEEP, COLOR_LINE, 2)
		makeLabel(
			invBox,
			"Title",
			"INVENTORY (Distinct UID Fuse / Scroll Reset)",
			8,
			4,
			324,
			18,
			8,
			COLOR_GOLD,
			Enum.TextXAlignment.Left,
			3
		)
		for i = 1, math.min(5, #profile.gearInventory) do
			local g = profile.gearInventory[i]
			local ry = 26 + (i - 1) * 28
			makeLabel(
				invBox,
				"GI_" .. g.uid,
				string.format("%s [%s] +%d", g.name, g.grade, g.enhance),
				8,
				ry,
				220,
				22,
				9,
				COLOR_TEXT,
				Enum.TextXAlignment.Left,
				3
			)
			makeBtn(invBox, "RST_" .. g.uid, "RESET", 252, ry, 78, 22, COLOR_CARD_ALT, COLOR_CYAN, 8, function()
				emit("GearReset", g.uid)
			end, 4)
		end
		makeBtn(invBox, "FuseBtn", "FUSE 3 MATCHING GEAR", 10, 158, 320, 26, COLOR_PURPLE, COLOR_TEXT, 9, function()
			-- Client suggests first 3 distinct matching items; Server strictly validates Distinct UIDs
			local inv = profile.gearInventory
			for a = 1, #inv do
				local matches = { inv[a].uid }
				for b = a + 1, #inv do
					if inv[b].slot == inv[a].slot and inv[b].grade == inv[a].grade then
						table.insert(matches, inv[b].uid)
						if #matches == 3 then
							emit("FuseGear", { uid1 = matches[1], uid2 = matches[2], uid3 = matches[3] })
							return
						end
					end
				end
			end
			emit("FuseGear", { uid1 = "", uid2 = "", uid3 = "" })
		end, 4)
	elseif activeItemSub == "PET" then
		makeLabel(
			container,
			"TreatsLbl",
			string.format("Pet Treats: %d  |  Owned Pets: %d", profile.petTreats, #profile.ownedPets),
			10,
			42,
			340,
			18,
			9,
			COLOR_GREEN,
			Enum.TextXAlignment.Center
		)
		local y = 66
		for i = 1, math.min(7, #profile.ownedPets) do
			local p = profile.ownedPets[i]
			local def = MetaCatalog.PetById[p.petId]
			local name = if def ~= nil then def.name else p.petId
			local desc = if def ~= nil then def.activeDesc else ""
			local cost = MetaCatalog.getPetTreatCost(p.level)
			local card = makeBox(container, "P_" .. p.uid, 10, y, 340, 52, COLOR_CARD, COLOR_LINE, 2)
			makeLabel(
				card,
				"T",
				string.format("%s  LV.%d/%d", name, p.level, MetaCatalog.MAX_PET_LEVEL),
				8,
				4,
				210,
				18,
				10,
				COLOR_TEXT,
				Enum.TextXAlignment.Left,
				3
			)
			makeLabel(card, "D", desc, 8, 24, 210, 20, 8, COLOR_MUTED, Enum.TextXAlignment.Left, 3)
			makeBtn(
				card,
				"Up",
				string.format("+LV (%d)", cost),
				220,
				12,
				62,
				28,
				COLOR_ACCENT,
				COLOR_TEXT,
				8,
				function()
					emit("LevelUpPet", p.uid)
				end,
				4
			)
			makeBtn(card, "Rst", "RST", 286, 12, 46, 28, COLOR_CARD_ALT, COLOR_CYAN, 8, function()
				emit("ResetPetLevel", p.uid)
			end, 4)
			y += 58
		end
	elseif activeItemSub == "BLESS" then
		-- Dragon's Blessing (LV.1-9, 5 slots, 3 presets/hero)
		local preset = profile.presets[profile.activePresetIndex] or profile.presets[1]
		local heroId = if preset ~= nil then preset.heroId else "fighter"
		local bState = Phase5Engine.getOrCreateHeroBlessing(profile, heroId)
		local bPreset = bState.presets[bState.activePreset]
		local gemCost, sealCost, lockedCount = Phase5Engine.getBlessingRollCost(bPreset)

		makeLabel(
			container,
			"BlessHdr",
			string.format(
				"DRAGON BLESSING LV.%d/%d  |  XP %d/%d",
				profile.blessingLevel,
				Phase5Catalog.BLESSING_MAX_LEVEL,
				profile.blessingXp,
				Phase5Catalog.BLESSING_XP_PER_LEVEL
			),
			10,
			42,
			340,
			18,
			10,
			COLOR_GOLD,
			Enum.TextXAlignment.Center
		)
		makeLabel(
			container,
			"BlessRes",
			string.format(
				"Hero: %s  |  Class Gems: %d  |  Seal Stones: %d",
				heroId,
				profile.classGems,
				profile.sealStones
			),
			10,
			62,
			340,
			16,
			9,
			COLOR_CYAN,
			Enum.TextXAlignment.Center
		)

		-- 3 per-hero Blessing Presets
		for pIdx = 1, 3 do
			local active = bState.activePreset == pIdx
			makeBtn(
				container,
				"BP_" .. tostring(pIdx),
				"BLESS P" .. tostring(pIdx),
				10 + (pIdx - 1) * 116,
				84,
				108,
				28,
				if active then COLOR_PURPLE else COLOR_CARD,
				if active then COLOR_GOLD else COLOR_MUTED,
				9,
				function()
					emit("SelectBlessingPreset", pIdx)
				end
			)
		end

		local statDisplay: { [string]: string } = {
			atk = "ATK",
			hp = "HP",
			block = "BLK",
			pctAtk = "%ATK",
			pctHp = "%HP",
			critChance = "%CRIT",
		}
		-- 5 Blessing Slots with LOCK / OPEN toggle
		local sy = 122
		for sIdx = 1, Phase5Catalog.BLESSING_SLOT_COUNT do
			local s = bPreset.slots[sIdx]
			local card = makeBox(
				container,
				"BSlot_" .. tostring(sIdx),
				10,
				sy,
				340,
				50,
				COLOR_CARD,
				if s.locked then COLOR_GOLD else COLOR_LINE,
				2
			)
			local prettyStat = statDisplay[s.stat] or string.upper(s.stat)
			local valText = if s.value > 0
				then string.format("Slot %d [%s]  +%d %s", sIdx, s.rarity, s.value, prettyStat)
				else string.format("Slot %d  (Empty - Roll to unlock)", sIdx)
			local textColor = if s.rarity == "Legendary"
				then COLOR_GOLD
				elseif s.rarity == "Epic" then Color3.fromRGB(192, 132, 252)
				elseif s.rarity == "Rare" then COLOR_CYAN
				else COLOR_TEXT
			makeLabel(card, "V", valText, 10, 14, 232, 22, 9, textColor, Enum.TextXAlignment.Left, 3)
			makeBtn(
				card,
				"Lck",
				if s.locked then "LOCKED" else "OPEN",
				250,
				11,
				80,
				28,
				if s.locked then COLOR_ACCENT else COLOR_CARD_ALT,
				COLOR_TEXT,
				8,
				function()
					emit("ToggleBlessingLock", sIdx)
				end,
				4
			)
			sy += 56
		end

		local rollLabel = if lockedCount >= 5
			then "ALL SLOTS LOCKED"
			else string.format("ROLL (%d CG + %d SEAL)", gemCost, sealCost)
		makeBtn(
			container,
			"RollBlessBtn",
			rollLabel,
			10,
			414,
			340,
			44,
			if lockedCount >= 5 then COLOR_CARD else COLOR_PURPLE,
			COLOR_GOLD,
			11,
			function()
				emit("RollBlessing")
			end,
			4
		)
		makeLabel(
			container,
			"BlessHint",
			"Locked slots stay unchanged. Each roll grants +10 Blessing XP.",
			10,
			466,
			340,
			18,
			8,
			COLOR_MUTED,
			Enum.TextXAlignment.Center
		)
	else
		-- Phase 6 END Sub-tab: ART | CRAFT | AURA | SKIN
		local endSubs: { EndSubTab } = { "ART", "CRAFT", "AURA", "SKIN" }
		for i = 1, #endSubs do
			local es = endSubs[i]
			local active = activeEndSub == es
			makeBtn(
				container,
				"ESub_" .. es,
				es,
				10 + (i - 1) * 87,
				42,
				80,
				24,
				if active then COLOR_PURPLE else COLOR_CARD,
				if active then COLOR_GOLD else COLOR_MUTED,
				8,
				function()
					activeEndSub = es
					LobbyUI.Render()
				end
			)
		end

		if activeEndSub == "ART" then
			local hdr = makeBox(container, "ArtHdr", 10, 72, 340, 86, COLOR_CARD, COLOR_GOLD, 2)
			makeLabel(
				hdr,
				"Info",
				string.format(
					"ARTIFACT & PRAY  |  Holy Fire: %d  |  Pity: %d/%d",
					profile.holyFire,
					profile.artifactPity,
					Phase6Catalog.PRAY_PITY
				),
				8,
				6,
				324,
				18,
				9,
				COLOR_GOLD,
				Enum.TextXAlignment.Center,
				3
			)
			makeBtn(hdr, "PrayF", "PRAY (1 FIRE)", 10, 30, 102, 28, COLOR_PURPLE, COLOR_GOLD, 8, function()
				emit("PrayArtifact", false)
			end, 4)
			makeBtn(hdr, "PrayG", "PRAY (1.5K G)", 119, 30, 102, 28, COLOR_CARD_ALT, COLOR_CYAN, 8, function()
				emit("PrayArtifact", true)
			end, 4)
			local rushLabel = if profile.artifactRushClaimed
				then "RUSH DONE"
				else string.format("RUSH %d/%d", profile.artifactRushPulls, Phase6Catalog.ARTIFACT_RUSH_TARGET)
			makeBtn(hdr, "RushA", rushLabel, 228, 30, 102, 28, COLOR_ACCENT, COLOR_TEXT, 8, function()
				emit("ClaimArtifactRush")
			end, 4)
			makeLabel(
				hdr,
				"Rates",
				"Rates: Shards 70.00% | Enh 20.00% | Fire 8.00% | Full 2.00%",
				8,
				64,
				324,
				16,
				7,
				COLOR_MUTED,
				Enum.TextXAlignment.Center,
				3
			)

			local ay = 166
			for i = 1, math.min(6, #Phase6Catalog.Artifacts) do
				local a = Phase6Catalog.Artifacts[i]
				local owned = Phase6Engine.getOrCreateArtifact(profile, a.id)
				local isEq = profile.equippedArtifactId == a.id
				local card = makeBox(
					container,
					"Art_" .. a.id,
					10,
					ay,
					340,
					52,
					COLOR_CARD,
					if isEq then COLOR_GOLD else COLOR_LINE,
					2
				)
				makeLabel(
					card,
					"N",
					string.format("%s [%s] %d*", a.name, a.rarity, owned.stars),
					8,
					4,
					210,
					18,
					9,
					if owned.unlocked then COLOR_TEXT else COLOR_MUTED,
					Enum.TextXAlignment.Left,
					3
				)
				makeLabel(
					card,
					"S",
					string.format("Shards: %d  |  %s", owned.shards, a.synergyDesc),
					8,
					24,
					210,
					20,
					7,
					COLOR_MUTED,
					Enum.TextXAlignment.Left,
					3
				)
				if not owned.unlocked then
					makeBtn(card, "Res", "RESTORE\n50 SHD", 238, 8, 92, 36, COLOR_PURPLE, COLOR_TEXT, 8, function()
						emit("RestoreArtifact", a.id)
					end, 4)
				else
					makeBtn(
						card,
						"Eq",
						if isEq then "EQ" else "USE",
						220,
						12,
						46,
						28,
						if isEq then COLOR_GREEN else COLOR_CARD_ALT,
						if isEq then COLOR_BG_DEEP else COLOR_TEXT,
						8,
						function()
							emit("EquipArtifact", a.id)
						end,
						4
					)
					makeBtn(card, "Up", "STAR+", 272, 12, 58, 28, COLOR_ACCENT, COLOR_TEXT, 8, function()
						emit("UpgradeArtifact", a.id)
					end, 4)
				end
				ay += 56
			end
		elseif activeEndSub == "CRAFT" then
			local cBox = makeBox(container, "CraftHdr", 10, 72, 340, 118, COLOR_CARD, COLOR_GOLD, 2)
			makeLabel(
				cBox,
				"T",
				"GEAR DISASSEMBLY & CRAFTING (Ch.50+)",
				10,
				8,
				320,
				20,
				10,
				COLOR_GOLD,
				Enum.TextXAlignment.Center,
				3
			)
			makeLabel(
				cBox,
				"S",
				string.format(
					"Best Chapter: %d/%d  |  Epic Scrap: %d/%d  |  Leg. Proto: %d",
					profile.bestChapter,
					Phase6Catalog.CRAFT_UNLOCK_CHAPTER,
					profile.epicScrap,
					Phase6Catalog.EPIC_PER_LEGENDARY_PROTO,
					profile.legendaryPrototypes
				),
				10,
				32,
				320,
				22,
				8,
				COLOR_CYAN,
				Enum.TextXAlignment.Center,
				3
			)
			makeBtn(
				cBox,
				"CraftBtn",
				"CRAFT 1 LEGENDARY PROTOTYPE (12 SCRAP)",
				20,
				64,
				300,
				38,
				COLOR_PURPLE,
				COLOR_GOLD,
				9,
				function()
					emit("CraftLegendaryPrototype")
				end,
				4
			)
			local cy = 200
			makeLabel(
				container,
				"DLbl",
				"UN-EQUIPPED EPIC GEAR (Disassemble -> +1 Scrap)",
				10,
				cy,
				340,
				18,
				8,
				COLOR_MUTED,
				Enum.TextXAlignment.Left
			)
			cy += 22
			local shown = 0
			for i = 1, #profile.gearInventory do
				local g = profile.gearInventory[i]
				if g.grade == "Epic" and shown < 5 then
					shown += 1
					local card = makeBox(container, "Dis_" .. g.uid, 10, cy, 340, 40, COLOR_CARD, COLOR_LINE, 2)
					makeLabel(
						card,
						"N",
						string.format("%s [Epic]", g.name),
						8,
						10,
						210,
						20,
						9,
						COLOR_TEXT,
						Enum.TextXAlignment.Left,
						3
					)
					makeBtn(card, "D", "DISASSEMBLE", 232, 6, 98, 28, COLOR_RED, COLOR_TEXT, 8, function()
						emit("DisassembleEpicGear", g.uid)
					end, 4)
					cy += 44
				end
			end
			if shown == 0 then
				makeLabel(
					container,
					"NoEpic",
					"No Epic gear in inventory.",
					10,
					cy + 16,
					340,
					24,
					9,
					COLOR_MUTED,
					Enum.TextXAlignment.Center
				)
			end
		elseif activeEndSub == "AURA" then
			makeLabel(
				container,
				"ALbl",
				"AURAS (MAX LV.80)",
				10,
				74,
				340,
				20,
				11,
				COLOR_GOLD,
				Enum.TextXAlignment.Center
			)
			local y = 104
			for i = 1, #Phase6Catalog.Auras do
				local a = Phase6Catalog.Auras[i]
				local lv = profile.auraLevels[a.id] or 1
				local coinCost, stoneCost = Phase6Catalog.getAuraUpgradeCost(lv)
				local bonus = (lv - 1) * a.perLevelValue
				local card = makeBox(container, "Aura_" .. a.id, 10, y, 340, 74, COLOR_CARD, COLOR_LINE, 2)
				makeLabel(
					card,
					"N",
					string.format("%s  LV.%d/%d", a.name, lv, Phase6Catalog.AURA_MAX_LEVEL),
					10,
					10,
					210,
					20,
					11,
					COLOR_TEXT,
					Enum.TextXAlignment.Left,
					3
				)
				makeLabel(
					card,
					"B",
					string.format("Bonus: +%.2f%% %s", bonus, string.upper(a.stat)),
					10,
					36,
					210,
					20,
					9,
					COLOR_GREEN,
					Enum.TextXAlignment.Left,
					3
				)
				makeBtn(
					card,
					"Up",
					string.format("UP\n%dC / %dS", coinCost, stoneCost),
					228,
					15,
					102,
					44,
					COLOR_ACCENT,
					COLOR_TEXT,
					8,
					function()
						emit("UpgradeAura", a.id)
					end,
					4
				)
				y += 84
			end
		else
			makeLabel(
				container,
				"SLbl",
				string.format("SKINS (0*-5*)  |  Tokens: %d", profile.skinTokens),
				10,
				74,
				340,
				20,
				10,
				COLOR_GOLD,
				Enum.TextXAlignment.Center
			)
			local y = 100
			for i = 1, #Phase6Catalog.Skins do
				local s = Phase6Catalog.Skins[i]
				local owned = Phase6Engine.getOrCreateSkin(profile, s.id)
				local isEq = profile.equippedSkinId == s.id
				local cost = Phase6Catalog.getSkinStarCost(owned.stars)
				local card = makeBox(
					container,
					"Sk_" .. s.id,
					10,
					y,
					340,
					88,
					COLOR_CARD,
					if isEq then COLOR_GOLD else COLOR_LINE,
					2
				)
				makeLabel(
					card,
					"N",
					string.format("%s  (%d*/5*)", s.name, owned.stars),
					8,
					6,
					216,
					18,
					10,
					if owned.unlocked then COLOR_TEXT else COLOR_MUTED,
					Enum.TextXAlignment.Left,
					3
				)
				makeLabel(
					card,
					"Sk",
					string.format("Skill: %s", s.skillDesc),
					8,
					26,
					324,
					18,
					8,
					COLOR_CYAN,
					Enum.TextXAlignment.Left,
					3
				)
				makeLabel(
					card,
					"Q",
					string.format("Quest: %s (%d/%d)", s.questTitle, owned.questProgress, s.questTarget),
					8,
					46,
					220,
					18,
					8,
					COLOR_MUTED,
					Enum.TextXAlignment.Left,
					3
				)
				makeLabel(
					card,
					"B",
					string.format("+%d%% ATK / +%d%% HP", s.bonusPctAtk, s.bonusPctHp),
					8,
					64,
					220,
					18,
					8,
					COLOR_GREEN,
					Enum.TextXAlignment.Left,
					3
				)
				if owned.unlocked then
					makeBtn(
						card,
						"Eq",
						if isEq then "EQ" else "USE",
						232,
						46,
						46,
						30,
						if isEq then COLOR_GREEN else COLOR_CARD_ALT,
						if isEq then COLOR_BG_DEEP else COLOR_TEXT,
						8,
						function()
							emit("EquipSkin", s.id)
						end,
						4
					)
					makeBtn(
						card,
						"Up",
						string.format("+\n%dT", cost),
						282,
						46,
						48,
						30,
						COLOR_ACCENT,
						COLOR_TEXT,
						7,
						function()
							emit("UpgradeSkin", s.id)
						end,
						4
					)
				else
					makeBtn(
						card,
						"Buy",
						string.format("UNLOCK\n%d TOK", cost),
						232,
						46,
						98,
						30,
						COLOR_PURPLE,
						COLOR_GOLD,
						8,
						function()
							emit("UpgradeSkin", s.id)
						end,
						4
					)
				end
				y += 96
			end
		end
	end
end

local function renderTrainTab(container: Frame, state: { [string]: any })
	local profile = state.profile
	local stats = state.metaStats
	makeLabel(
		container,
		"TrainHdr",
		string.format("TRAINING (LV.1-1500)  |  CP %s", formatCompact(stats.cp)),
		10,
		10,
		340,
		24,
		12,
		COLOR_GOLD,
		Enum.TextXAlignment.Center
	)

	local entries = {
		{ key = "hp", label = "MAX HP", lv = profile.trainingLevels.hp, val = stats.maxHp, color = COLOR_RED },
		{ key = "atk", label = "TOTAL ATK", lv = profile.trainingLevels.atk, val = stats.totalAtk, color = COLOR_GOLD },
		{
			key = "block",
			label = "START BLOCK",
			lv = profile.trainingLevels.block,
			val = stats.initialBlock,
			color = COLOR_CYAN,
		},
	}
	for i = 1, #entries do
		local e = entries[i]
		local cost = MetaCatalog.getTrainingCoinCost(e.lv)
		local card = makeBox(container, "Tr_" .. e.key, 10, 48 + (i - 1) * 96, 340, 84, COLOR_CARD, COLOR_LINE, 2)
		makeLabel(
			card,
			"Lbl",
			string.format("%s  LV.%d/%d", e.label, e.lv, MetaCatalog.MAX_TRAINING_LEVEL),
			12,
			10,
			316,
			22,
			12,
			e.color,
			Enum.TextXAlignment.Left,
			3
		)
		makeLabel(
			card,
			"Val",
			string.format("Total Stat: %s", formatCompact(e.val)),
			12,
			34,
			200,
			22,
			10,
			COLOR_TEXT,
			Enum.TextXAlignment.Left,
			3
		)
		makeBtn(
			card,
			"UpBtn",
			string.format("UPGRADE\n%d Coins", cost),
			206,
			22,
			122,
			46,
			COLOR_ACCENT,
			COLOR_TEXT,
			10,
			function()
				emit("UpgradeTraining", e.key)
			end,
			4
		)
	end
end

local function renderShopTab(container: Frame, state: { [string]: any })
	local profile = state.profile
	local preset = profile.presets[profile.activePresetIndex]
	local heroDef = if preset ~= nil then MetaCatalog.HeroById[preset.heroId] else nil
	local heroClass = if heroDef ~= nil then heroDef.heroClass else "Warrior"
	local curTier = profile.unlockedBackpackTiers[heroClass] or "Base"

	-- Backpack Tier Unlock Row
	local bagBox = makeBox(container, "BagTiers", 10, 8, 340, 56, COLOR_CARD, COLOR_GOLD, 2)
	makeLabel(
		bagBox,
		"BT",
		string.format("BACKPACKS (%s: %s)", heroClass, curTier),
		8,
		4,
		324,
		16,
		9,
		COLOR_GOLD,
		Enum.TextXAlignment.Left,
		3
	)
	makeBtn(bagBox, "BuyRare", "RARE 1.5K C", 8, 24, 104, 26, COLOR_CARD_ALT, COLOR_CYAN, 8, function()
		emit("BuyBackpackTier", "Rare")
	end, 4)
	makeBtn(bagBox, "BuyEpic", "EPIC 4K C", 118, 24, 104, 26, COLOR_CARD_ALT, COLOR_TEXT, 8, function()
		emit("BuyBackpackTier", "Epic")
	end, 4)
	makeBtn(bagBox, "BuyLeg", "LEG 900 G", 228, 24, 104, 26, COLOR_ACCENT, COLOR_TEXT, 8, function()
		emit("BuyBackpackTier", "Legendary")
	end, 4)

	-- 5 Gacha Chests with explicit decimal % Drop Rate tables
	local y = 70
	for i = 1, #MetaCatalog.GachaChests do
		local c = MetaCatalog.GachaChests[i]
		local keysOwned = profile.keys[c.keyType] or 0
		local rateParts: { string } = {}
		for r = 1, #c.rates do
			table.insert(rateParts, string.format("%s %.2f%%", c.rates[r].tier, c.rates[r].ratePct))
		end
		local rateStr = table.concat(rateParts, " | ")
		local card = makeBox(container, "Chest_" .. c.id, 10, y, 340, 62, COLOR_CARD, COLOR_LINE, 2)
		makeLabel(
			card,
			"Name",
			string.format("%s (Key:%d)", c.name, keysOwned),
			8,
			4,
			236,
			16,
			9,
			COLOR_GOLD,
			Enum.TextXAlignment.Left,
			3
		)
		makeLabel(card, "Rates", rateStr, 8, 20, 236, 36, 7, COLOR_MUTED, Enum.TextXAlignment.Left, 3)
		local pullLabel = if keysOwned > 0
			then "PULL\n1 KEY"
			elseif c.costGems ~= nil then string.format("PULL\n%d GEM", c.costGems)
			else "KEY\nONLY"
		makeBtn(card, "Pull", pullLabel, 250, 10, 82, 42, COLOR_PURPLE, COLOR_TEXT, 8, function()
			emit("PullGacha", c.id)
		end, 4)
		y += 66
	end

	-- Robux Catalog Summary (Gamepasses + DevProducts)
	local rBox = makeBox(container, "RobuxBox", 10, 404, 340, 110, COLOR_BG_DEEP, COLOR_LINE, 2)
	makeLabel(
		rBox,
		"RT",
		"ROBUX SHOP (Gamepasses & DevProducts)",
		8,
		4,
		324,
		16,
		9,
		COLOR_GREEN,
		Enum.TextXAlignment.Left,
		3
	)
	for i = 1, math.min(4, #MetaCatalog.RobuxCatalog) do
		local p = MetaCatalog.RobuxCatalog[i]
		makeLabel(
			rBox,
			"RP_" .. p.id,
			string.format("[%s] %s - %d R$", if p.kind == "Gamepass" then "PASS" else "PROD", p.name, p.robuxPrice),
			8,
			24 + (i - 1) * 20,
			324,
			18,
			8,
			COLOR_TEXT,
			Enum.TextXAlignment.Left,
			3
		)
	end
end

local function renderModesTab(container: Frame, state: { [string]: any })
	local profile = state.profile
	local p5 = state.phase5 or {}

	-- 4 Sub-tabs across 360px
	local subs: { ModeSubTab } = { "ARENA", "TOWER", "DUNG", "RANK" }
	for i = 1, #subs do
		local sub = subs[i]
		local active = activeModeSub == sub
		makeBtn(
			container,
			"MSub_" .. sub,
			sub,
			10 + (i - 1) * 87,
			8,
			80,
			28,
			if active then COLOR_PURPLE else COLOR_CARD,
			if active then COLOR_GOLD else COLOR_MUTED,
			9,
			function()
				activeModeSub = sub
				LobbyUI.Render()
			end
		)
	end

	if activeModeSub == "ARENA" then
		local hdr = makeBox(container, "ArenaHdr", 10, 44, 340, 44, COLOR_CARD, COLOR_GOLD, 2)
		makeLabel(
			hdr,
			"Info",
			string.format(
				"ELO: %d  |  Tokens: %d  |  Tickets: %d",
				profile.arenaRating,
				profile.arenaTokens,
				profile.arenaTickets
			),
			8,
			4,
			324,
			18,
			9,
			COLOR_GOLD,
			Enum.TextXAlignment.Center,
			3
		)
		local lastMsg = p5.arenaLastResult or "Server-Minted Snapshots (Packed 15-20/key)"
		makeLabel(hdr, "Sub", lastMsg, 8, 22, 324, 18, 8, COLOR_CYAN, Enum.TextXAlignment.Center, 3)

		local opps = p5.arenaOpponents or {}
		for i = 1, math.min(3, #opps) do
			local opp = opps[i]
			local card =
				makeBox(container, "Opp_" .. tostring(i), 10, 96 + (i - 1) * 64, 340, 56, COLOR_CARD, COLOR_LINE, 2)
			makeLabel(
				card,
				"N",
				string.format("%s [%s]", opp.displayName, opp.heroId),
				8,
				8,
				220,
				18,
				10,
				COLOR_TEXT,
				Enum.TextXAlignment.Left,
				3
			)
			makeLabel(
				card,
				"S",
				string.format("ELO %d  |  CP %s", opp.rating, formatCompact(opp.cp)),
				8,
				28,
				220,
				18,
				9,
				COLOR_MUTED,
				Enum.TextXAlignment.Left,
				3
			)
			makeBtn(card, "Fight", "FIGHT", 244, 12, 86, 32, COLOR_ACCENT, COLOR_TEXT, 10, function()
				emit("FightArena", opp.snapshotId)
			end, 4)
		end

		local shopBox = makeBox(container, "ArenaShop", 10, 294, 340, 212, COLOR_BG_DEEP, COLOR_LINE, 2)
		makeLabel(shopBox, "T", "ARENA SHOP", 8, 4, 324, 18, 9, COLOR_GOLD, Enum.TextXAlignment.Left, 3)
		for i = 1, #Phase5Catalog.ArenaShop do
			local item = Phase5Catalog.ArenaShop[i]
			local ry = 26 + (i - 1) * 36
			makeLabel(
				shopBox,
				"L_" .. item.id,
				item.name,
				8,
				ry + 6,
				190,
				20,
				9,
				COLOR_TEXT,
				Enum.TextXAlignment.Left,
				3
			)
			makeBtn(
				shopBox,
				"B_" .. item.id,
				string.format("%d TOK", item.costTokens),
				224,
				ry + 2,
				106,
				28,
				COLOR_CARD_ALT,
				COLOR_GREEN,
				8,
				function()
					emit("BuyArenaShop", item.id)
				end,
				4
			)
		end
	elseif activeModeSub == "TOWER" then
		local curFloor = math.min(profile.towerFloor, Phase5Catalog.TOWER_TOTAL_FLOORS)
		local floorCfg = Phase5Catalog.getFloorConfig(curFloor)
		local banner = makeBox(container, "TowerCard", 10, 44, 340, 178, COLOR_CARD, COLOR_GOLD, 2)
		makeLabel(
			banner,
			"Title",
			string.format("TOWER OF TRIALS  F%d / %d", profile.towerFloor - 1, Phase5Catalog.TOWER_TOTAL_FLOORS),
			10,
			8,
			320,
			22,
			12,
			COLOR_GOLD,
			Enum.TextXAlignment.Center,
			3
		)
		makeLabel(
			banner,
			"Rules",
			"RULES: NO SHOP  |  NO PET ACTIVE  |  BOSS x-10 = +10 TIX",
			10,
			32,
			320,
			16,
			8,
			COLOR_RED,
			Enum.TextXAlignment.Center,
			3
		)
		makeLabel(
			banner,
			"Foe",
			string.format(
				"Next: %s%s\nHP %s | ATK %s | BLK %s",
				floorCfg.enemyName,
				if floorCfg.isBoss then " [BOSS]" else "",
				formatCompact(floorCfg.maxHp),
				formatCompact(floorCfg.totalAtk),
				formatCompact(floorCfg.initialBlock)
			),
			10,
			54,
			320,
			38,
			9,
			COLOR_TEXT,
			Enum.TextXAlignment.Center,
			3
		)
		makeLabel(
			banner,
			"Tix",
			string.format("Tickets: %d (Daily cap 10, overflow allowed)", profile.towerTickets),
			10,
			96,
			320,
			18,
			9,
			COLOR_CYAN,
			Enum.TextXAlignment.Center,
			3
		)
		makeBtn(banner, "GoTower", "CHALLENGE FLOOR", 16, 122, 152, 42, COLOR_ACCENT, COLOR_TEXT, 10, function()
			emit("ChallengeTower")
		end, 4)
		makeBtn(
			banner,
			"GoEndless",
			string.format("ENDLESS F%d", profile.endlessFloor or 1),
			176,
			122,
			148,
			42,
			COLOR_PURPLE,
			COLOR_GOLD,
			10,
			function()
				emit("ChallengeEndless")
			end,
			4
		)

		-- Limited Rush Milestones
		local rushBox = makeBox(container, "RushBox", 10, 234, 340, 190, COLOR_BG_DEEP, COLOR_LINE, 2)
		makeLabel(rushBox, "RH", "LIMITED RUSH EVENTS", 10, 6, 320, 18, 10, COLOR_GREEN, Enum.TextXAlignment.Left, 3)
		for i = 1, #Phase5Catalog.RushMilestones do
			local ms = Phase5Catalog.RushMilestones[i]
			local pts = profile.rushPoints[ms.rushId] or 0
			local claimed = profile.claimedRushMilestones[ms.id] == true
			local ry = 32 + (i - 1) * 50
			local card = makeBox(rushBox, "RM_" .. ms.id, 8, ry, 324, 42, COLOR_CARD, COLOR_LINE, 3)
			makeLabel(
				card,
				"L",
				string.format(
					"%s (%d/%d)\n+%dG +%dCG +%d Seal",
					ms.name,
					pts,
					ms.pointsRequired,
					ms.gems,
					ms.classGems,
					ms.sealStones
				),
				8,
				4,
				212,
				34,
				8,
				COLOR_TEXT,
				Enum.TextXAlignment.Left,
				4
			)
			makeBtn(
				card,
				"C",
				if claimed then "CLAIMED" else "CLAIM",
				230,
				9,
				86,
				24,
				if claimed then COLOR_BG_DEEP else COLOR_PURPLE,
				if claimed then COLOR_MUTED else COLOR_GOLD,
				8,
				function()
					if not claimed then
						emit("ClaimRushMilestone", ms.id)
					end
				end,
				4
			)
		end
	elseif activeModeSub == "DUNG" then
		makeLabel(
			container,
			"DH",
			"DAILY DUNGEONS (2/DAY)",
			10,
			42,
			340,
			18,
			10,
			COLOR_GOLD,
			Enum.TextXAlignment.Center
		)
		for i = 1, #Phase5Catalog.DailyDungeons do
			local d = Phase5Catalog.DailyDungeons[i]
			local left = profile.dungeonEntries[d.id] or 0
			local cleared = profile.dungeonCleared[d.id] or 0
			local card = makeBox(container, "DG_" .. d.id, 10, 64 + (i - 1) * 54, 340, 48, COLOR_CARD, COLOR_LINE, 2)
			makeLabel(
				card,
				"T",
				string.format("%s (S%d)  |  Left: %d/%d", d.name, cleared, left, d.dailyAttempts),
				8,
				4,
				230,
				18,
				9,
				COLOR_TEXT,
				Enum.TextXAlignment.Left,
				3
			)
			makeLabel(card, "D", d.desc, 8, 24, 230, 18, 8, COLOR_MUTED, Enum.TextXAlignment.Left, 3)
			makeBtn(
				card,
				"Run",
				"RUN",
				252,
				10,
				78,
				28,
				if left > 0 then COLOR_ACCENT else COLOR_BG_DEEP,
				COLOR_TEXT,
				9,
				function()
					emit("RunDungeon", d.id)
				end,
				4
			)
		end

		local codexBox = makeBox(container, "CodexSets", 10, 234, 340, 274, COLOR_BG_DEEP, COLOR_LINE, 2)
		makeLabel(codexBox, "CT", "CODEX SET REWARDS", 8, 6, 324, 18, 10, COLOR_CYAN, Enum.TextXAlignment.Left, 3)
		for i = 1, #Phase5Catalog.CodexSets do
			local s = Phase5Catalog.CodexSets[i]
			local found = 0
			for k = 1, #s.itemIds do
				if profile.discoveredCodexIds[s.itemIds[k]] then
					found += 1
				end
			end
			local claimed = profile.claimedCodexSets[s.id] == true
			local ready = found >= #s.itemIds and not claimed
			local ry = 28 + (i - 1) * 48
			local card = makeBox(
				codexBox,
				"CS_" .. s.id,
				8,
				ry,
				324,
				42,
				COLOR_CARD,
				if ready then COLOR_GOLD else COLOR_LINE,
				3
			)
			makeLabel(
				card,
				"L",
				string.format(
					"%s (%d/%d)\n+%d Gems | +%d%% ATK +%d%% HP",
					s.name,
					found,
					#s.itemIds,
					s.rewardGems,
					s.bonusPctAtk,
					s.bonusPctHp
				),
				8,
				4,
				220,
				34,
				8,
				COLOR_TEXT,
				Enum.TextXAlignment.Left,
				4
			)
			makeBtn(
				card,
				"Claim",
				if claimed then "CLAIMED" elseif ready then "CLAIM" else "LOCKED",
				234,
				9,
				82,
				24,
				if ready then COLOR_ACCENT else COLOR_CARD_ALT,
				if ready then COLOR_TEXT else COLOR_MUTED,
				8,
				function()
					if ready then
						emit("ClaimCodexSet", s.id)
					end
				end,
				4
			)
		end
	else
		-- RANK (First Clear Rankings + Top 100 Inspect + Shadow-Ban filtered)
		makeLabel(
			container,
			"RH",
			"FIRST CLEAR RANKINGS (Top 100 Inspect)",
			10,
			42,
			340,
			18,
			10,
			COLOR_GOLD,
			Enum.TextXAlignment.Center
		)
		local list = p5.rankings or {}
		local y = 66
		for i = 1, math.min(6, #list) do
			local r = list[i]
			local card = makeBox(container, "Rk_" .. tostring(r.userId), 10, y, 340, 44, COLOR_CARD, COLOR_LINE, 2)
			makeLabel(
				card,
				"L",
				string.format(
					"#%d %s  [%s]\nCh.%d R%d | Tower F%d | CP %s",
					i,
					r.displayName,
					r.heroId,
					r.bestChapter,
					r.bestRound,
					r.towerFloor,
					formatCompact(r.cp)
				),
				8,
				4,
				238,
				36,
				8,
				COLOR_TEXT,
				Enum.TextXAlignment.Left,
				3
			)
			makeBtn(card, "Insp", "INSPECT", 252, 8, 78, 28, COLOR_CARD_ALT, COLOR_CYAN, 8, function()
				emit("InspectRanker", r.userId)
			end, 4)
			y += 48
		end

		local insp = p5.inspectedRanker
		local iBox = makeBox(
			container,
			"InspectPanel",
			10,
			366,
			340,
			120,
			COLOR_BG_DEEP,
			if insp ~= nil then COLOR_GOLD else COLOR_LINE,
			2
		)
		if insp == nil then
			makeLabel(
				iBox,
				"Empty",
				"Tap INSPECT on any ranked player.",
				10,
				46,
				320,
				28,
				9,
				COLOR_MUTED,
				Enum.TextXAlignment.Center,
				3
			)
		else
			makeLabel(
				iBox,
				"Name",
				string.format("INSPECT: %s", insp.displayName),
				10,
				10,
				320,
				22,
				11,
				COLOR_GOLD,
				Enum.TextXAlignment.Center,
				3
			)
			makeLabel(
				iBox,
				"Detail",
				string.format(
					"Hero: %s\nBest Clear: Chapter %d - Round %d\nTower Floor: %d  |  CP: %s\n(Read-Only Snapshot)",
					insp.heroId,
					insp.bestChapter,
					insp.bestRound,
					insp.towerFloor,
					formatCompact(insp.cp)
				),
				10,
				38,
				320,
				70,
				9,
				COLOR_TEXT,
				Enum.TextXAlignment.Center,
				3
			)
		end
	end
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
		cpLbl.Text = string.format("CP %s", formatCompact(stats.cp))
	end
	if energyLbl ~= nil then
		energyLbl.Text = string.format("EN %d/%d", profile.energy, state.maxEnergy or 50)
	end
	if gemsLbl ~= nil then
		gemsLbl.Text = string.format("GEM %s", formatCompact(profile.gems))
	end
	if coinsLbl ~= nil then
		coinsLbl.Text = string.format("GLD %s", formatCompact(profile.coins))
	end
	if safeBadgeLbl ~= nil then
		safeBadgeLbl.Visible = state.readOnly == true
	end
	if noticeLbl ~= nil and typeof(state.notice) == "string" and state.notice ~= "" then
		noticeLbl.Text = state.notice
	end

	for tabId, btn in navButtons do
		local active = tabId == activeTab
		btn.BackgroundColor3 = if active then COLOR_PURPLE else COLOR_PANEL
		btn.TextColor3 = if active then COLOR_GOLD else COLOR_MUTED
	end

	clearChildren(layer)
	if activeTab == "ADVENTURE" then
		renderAdventure(layer, state)
	elseif activeTab == "ITEM" then
		renderItemTab(layer, state)
	elseif activeTab == "TRAIN" then
		renderTrainTab(layer, state)
	elseif activeTab == "SHOP" then
		renderShopTab(layer, state)
	elseif activeTab == "MODES" then
		renderModesTab(layer, state)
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
	LobbyUI.Render()
end

function LobbyUI.Init(safeViewport: Frame, onAction: (string, any?) -> ())
	LobbyUI.Destroy()
	sendActionFn = onAction

	local root = Instance.new("Frame")
	root.Name = "LobbyRoot"
	root.Size = UDim2.fromOffset(Constants.VIRTUAL_WIDTH, Constants.VIRTUAL_HEIGHT)
	root.BackgroundColor3 = COLOR_BG_DEEP
	root.BorderSizePixel = 0
	root.Parent = safeViewport
	rootFrame = root

	-- Top Currency Bar (42 px)
	local top = makeBox(root, "TopBar", 0, 0, 360, TOP_H, COLOR_PANEL, COLOR_LINE, 5)
	cpLbl = makeLabel(top, "CP", "CP 0", 8, 6, 80, 30, 10, COLOR_GOLD, Enum.TextXAlignment.Left, 6)
	energyLbl = makeLabel(top, "EN", "EN 50/50", 88, 6, 92, 30, 10, COLOR_CYAN, Enum.TextXAlignment.Center, 6)
	gemsLbl = makeLabel(top, "GEM", "GEM 0", 184, 6, 82, 30, 10, COLOR_GREEN, Enum.TextXAlignment.Right, 6)
	coinsLbl = makeLabel(top, "GLD", "GLD 0", 270, 6, 82, 30, 10, COLOR_GOLD, Enum.TextXAlignment.Right, 6)
	safeBadgeLbl = makeLabel(top, "SafeBadge", "RO", 336, 0, 22, 14, 8, COLOR_RED, Enum.TextXAlignment.Right, 7)
	safeBadgeLbl.Visible = false

	-- Content Frame (542 px)
	local content = Instance.new("Frame")
	content.Name = "Content"
	content.Position = UDim2.fromOffset(0, CONTENT_Y)
	content.Size = UDim2.fromOffset(360, CONTENT_H)
	content.BackgroundColor3 = COLOR_BG_DEEP
	content.BorderSizePixel = 0
	content.Parent = root

	local dyn = Instance.new("Frame")
	dyn.Name = "DynamicLayer"
	dyn.Size = UDim2.fromOffset(360, CONTENT_H - 20)
	dyn.BackgroundTransparency = 1
	dyn.BorderSizePixel = 0
	dyn.Parent = content
	dynamicLayer = dyn

	-- Notice Toast Strip (20 px above BottomNav)
	noticeLbl =
		makeLabel(content, "Notice", "Ready", 8, CONTENT_H - 20, 344, 18, 9, COLOR_GREEN, Enum.TextXAlignment.Center, 6)

	-- 5-Tab Bottom Nav (56 px)
	local nav = makeBox(root, "BottomNav", 0, Constants.VIRTUAL_HEIGHT - NAV_H, 360, NAV_H, COLOR_PANEL, COLOR_LINE, 10)
	local tabs: { TabId } = { "SHOP", "ITEM", "ADVENTURE", "TRAIN", "MODES" }
	for i = 1, #tabs do
		local tab = tabs[i]
		local btn = makeBtn(
			nav,
			"Tab_" .. tab,
			tab,
			(i - 1) * 72,
			0,
			72,
			NAV_H,
			if tab == activeTab then COLOR_PURPLE else COLOR_PANEL,
			if tab == activeTab then COLOR_GOLD else COLOR_MUTED,
			9,
			function()
				activeTab = tab
				LobbyUI.Render()
			end,
			11
		)
		navButtons[tab] = btn
	end

	-- Resume / Abandon Run Recovery Modal
	local modal = makeBox(root, "RecoveryModal", 36, 210, 288, 170, COLOR_PANEL, COLOR_GOLD, 40)
	modal.Visible = false
	recoveryModal = modal
	makeLabel(modal, "Title", "UNFINISHED RUN", 12, 16, 264, 28, 14, COLOR_GOLD, Enum.TextXAlignment.Center, 41)
	recoveryDescLbl = makeLabel(modal, "Desc", "", 12, 50, 264, 26, 10, COLOR_TEXT, Enum.TextXAlignment.Center, 41)
	makeBtn(modal, "ResumeBtn", "RESUME", 18, 102, 118, 42, COLOR_ACCENT, COLOR_TEXT, 11, function()
		emit("StartRun", 1)
	end, 42)
	makeBtn(modal, "AbandonBtn", "ABANDON", 152, 102, 118, 42, COLOR_RED, COLOR_TEXT, 11, function()
		emit("AbandonRecoveryRun")
	end, 42)
end

function LobbyUI.Destroy()
	table.clear(navButtons)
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
