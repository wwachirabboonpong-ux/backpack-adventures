--!strict
-- Lobby TRAIN Tab matching ref 12-training-progression.jpg:
-- Upper vertical glowing purple Milestone Spine + 3-stat strip + 3 side-by-side upgrade cards.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MetaCatalog = require(Shared.Configs.MetaCatalog)
local UITheme = require(Shared.UI.UITheme)

local Colors = UITheme.Colors

local LobbyTrainTab = {}

function LobbyTrainTab.Render(container: Frame, state: { [string]: any }, emit: (action: string, arg: any?) -> ())
	local profile = state.profile
	local stats = state.metaStats
	local totalLv = profile.trainingLevels.hp + profile.trainingLevels.atk + profile.trainingLevels.block - 3

	-- Upper Vertical Glowing Milestone Spine (y=8..278)
	local spineBg =
		UITheme.makePanel(container, "TrainSpine", 10, 8, 340, 268, Colors.Purple, Color3.fromRGB(20, 10, 34), 2)
	UITheme.makeLabel(
		spineBg,
		"Hdr",
		string.format("TRAINING ROAD  |  CP %s", UITheme.formatCompact(stats.cp)),
		10,
		6,
		320,
		20,
		11,
		Colors.Gold,
		Enum.TextXAlignment.Center,
		4,
		true
	)

	local spineTrack = Instance.new("Frame")
	spineTrack.Position = UDim2.fromOffset(164, 34)
	spineTrack.Size = UDim2.fromOffset(12, 222)
	spineTrack.BackgroundColor3 = Color3.fromRGB(52, 26, 86)
	spineTrack.BorderSizePixel = 0
	spineTrack.ZIndex = 3
	spineTrack.Parent = spineBg

	local baseMilestone = math.floor(totalLv / 10) * 10
	local fillRatio = math.clamp((totalLv - baseMilestone) / 30, 0.12, 1.0)
	local spineFill = Instance.new("Frame")
	spineFill.AnchorPoint = Vector2.new(0, 1)
	spineFill.Position = UDim2.fromOffset(164, 256)
	spineFill.Size = UDim2.fromOffset(12, math.round(222 * fillRatio))
	spineFill.BackgroundColor3 = Color3.fromRGB(192, 132, 252)
	spineFill.BorderSizePixel = 0
	spineFill.ZIndex = 4
	spineFill.Parent = spineBg

	for m = 0, 3 do
		local lvMark = baseMilestone + m * 10
		local my = 236 - m * 64
		local reached = totalLv >= lvMark
		UITheme.makeLabel(
			spineBg,
			"ML_" .. tostring(m),
			"LV." .. tostring(lvMark),
			44,
			my - 8,
			96,
			20,
			10,
			if reached then Colors.Gold else Colors.Muted,
			Enum.TextXAlignment.Right,
			5,
			true
		)
		local node = UITheme.makePanel(
			spineBg,
			"MN_" .. tostring(m),
			156,
			my - 12,
			28,
			28,
			if reached then Colors.Gold else Colors.Line,
			if reached then Colors.Purple else Colors.Card,
			5
		)
		local nCorner = Instance.new("UICorner")
		nCorner.CornerRadius = UDim.new(1, 0)
		nCorner.Parent = node
		local badgeText = if m == 0 then "NOW" elseif m % 2 == 1 then "+C" else "ELITE"
		local flag = UITheme.makePanel(
			spineBg,
			"MF_" .. tostring(m),
			196,
			my - 10,
			96,
			22,
			if reached then Colors.Green else Colors.Line,
			Colors.Card,
			5
		)
		UITheme.makeLabel(
			flag,
			"T",
			if m == 0 then string.format("TOTAL %d", totalLv) else badgeText .. " MILESTONE",
			2,
			0,
			92,
			22,
			8,
			if reached then Colors.Green else Colors.Muted,
			Enum.TextXAlignment.Center,
			6
		)
	end

	-- Middle 3-Stat Summary Strip (y=284..314)
	local statBar = UITheme.makePanel(container, "StatStrip", 10, 284, 340, 30, Colors.Line, Colors.Panel, 4)
	UITheme.makeLabel(
		statBar,
		"HP",
		"HP " .. UITheme.formatCompact(stats.maxHp),
		6,
		0,
		106,
		30,
		10,
		Colors.Red,
		Enum.TextXAlignment.Center,
		5,
		true
	)
	UITheme.makeLabel(
		statBar,
		"ATK",
		"ATK " .. UITheme.formatCompact(stats.totalAtk),
		117,
		0,
		106,
		30,
		10,
		Colors.Gold,
		Enum.TextXAlignment.Center,
		5,
		true
	)
	UITheme.makeLabel(
		statBar,
		"BLK",
		"BLK " .. UITheme.formatCompact(stats.initialBlock),
		228,
		0,
		106,
		30,
		10,
		Colors.Cyan,
		Enum.TextXAlignment.Center,
		5,
		true
	)

	-- Lower 3 Vertical Upgrade Cards Side-by-Side (matches ref 12!)
	local entries = {
		{
			key = "hp",
			label = "MAX HP",
			lv = profile.trainingLevels.hp,
			gain = "+28 HP",
			color = Colors.Red,
			glyph = "HP",
		},
		{
			key = "atk",
			label = "ATTACK",
			lv = profile.trainingLevels.atk,
			gain = "+5 ATK",
			color = Colors.Gold,
			glyph = "ATK",
		},
		{
			key = "block",
			label = "BLOCK",
			lv = profile.trainingLevels.block,
			gain = "+8 BLK",
			color = Colors.Cyan,
			glyph = "BLK",
		},
	}
	for i = 1, #entries do
		local e = entries[i]
		local cost = MetaCatalog.getTrainingCoinCost(e.lv)
		local cx = 10 + (i - 1) * 116
		local card = UITheme.makePanel(container, "Tr_" .. e.key, cx, 326, 108, 174, e.color, Colors.Card, 4)
		local lvPill = UITheme.makePanel(card, "LvPill", 20, 8, 68, 20, e.color, Colors.BgDeep, 5)
		UITheme.makeLabel(
			lvPill,
			"L",
			"LV." .. tostring(e.lv),
			0,
			0,
			68,
			20,
			9,
			e.color,
			Enum.TextXAlignment.Center,
			6,
			true
		)

		local orb = UITheme.makePanel(card, "Orb", 28, 38, 52, 46, e.color, Colors.CardAlt, 5)
		UITheme.makeLabel(orb, "G", e.glyph, 0, 0, 52, 46, 12, e.color, Enum.TextXAlignment.Center, 6, true)

		UITheme.makeLabel(card, "Name", e.label, 4, 90, 100, 18, 9, Colors.Text, Enum.TextXAlignment.Center, 5, true)
		UITheme.makeLabel(card, "Gain", e.gain, 4, 108, 100, 16, 9, Colors.Green, Enum.TextXAlignment.Center, 5)

		UITheme.makeButton(card, "UpBtn", string.format("%d C", cost), 10, 130, 88, 34, "PrimaryGold", 9, function()
			emit("UpgradeTraining", e.key)
		end, 6)
	end
end

return LobbyTrainTab
