--!strict
-- Lobby SHOP Tab matching ref 06-gacha-shop-special-treasure-chest.jpg:
-- Dark shopkeeper banner + bottom sub-tabs (CHESTS | BAGS | ROBUX) + featured crimson chest card.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MetaCatalog = require(Shared.Configs.MetaCatalog)
local UITheme = require(Shared.UI.UITheme)

local Colors = UITheme.Colors

export type ShopSubTab = "CHESTS" | "BAGS" | "ROBUX"

export type ShopTabCallbacks = {
	emit: (action: string, arg: any?) -> (),
	rerender: () -> (),
	getSubTab: () -> ShopSubTab,
	setSubTab: (sub: ShopSubTab) -> (),
}

local LobbyShopTab = {}

function LobbyShopTab.Render(container: Frame, state: { [string]: any }, cb: ShopTabCallbacks)
	local profile = state.profile
	local activeSub = cb.getSubTab()

	-- Warm Dark Shopkeeper Header Strip
	local banner =
		UITheme.makePanel(container, "ShopHeader", 10, 6, 340, 38, Colors.Gold, Color3.fromRGB(54, 28, 38), 2)
	UITheme.makeLabel(
		banner,
		"T",
		"ARCANE BAZAAR  |  DROP RATES SHOWN",
		10,
		0,
		320,
		38,
		11,
		Colors.Gold,
		Enum.TextXAlignment.Center,
		3,
		true
	)

	if activeSub == "CHESTS" then
		-- Featured Special Treasure Chest card (crimson header matching ref 06)
		local feat = MetaCatalog.GachaChests[4] -- Special Treasure
		local featCard = UITheme.makePanel(
			container,
			"FeaturedChest",
			10,
			52,
			340,
			152,
			Color3.fromRGB(225, 29, 72),
			Color3.fromRGB(48, 20, 42),
			2
		)
		local ribbon = Instance.new("Frame")
		ribbon.Size = UDim2.fromOffset(336, 26)
		ribbon.Position = UDim2.fromOffset(2, 2)
		ribbon.BackgroundColor3 = Color3.fromRGB(190, 18, 60)
		ribbon.BorderSizePixel = 0
		ribbon.ZIndex = 3
		ribbon.Parent = featCard
		UITheme.makeLabel(
			ribbon,
			"RT",
			"FEATURED: " .. string.upper(feat.name),
			8,
			0,
			320,
			26,
			10,
			Colors.Text,
			Enum.TextXAlignment.Center,
			4,
			true
		)

		local pity = profile.gachaPity[feat.id] or { pullsToEpic = 0, pullsToSEpic = 0, cumulativeSpecial = 0 }
		local featRates = "Rare 55.00%  |  Epic 43.80%  |  S-Epic 1.20%"
		UITheme.makeLabel(featCard, "R", featRates, 10, 34, 320, 18, 8, Colors.Gold, Enum.TextXAlignment.Center, 4)
		UITheme.makeLabel(
			featCard,
			"P",
			string.format(
				"Epic Pity: %d/10  |  S-Epic Pity: %d/40  |  Bonus: %d/180",
				pity.pullsToEpic,
				pity.pullsToSEpic,
				pity.cumulativeSpecial
			),
			10,
			56,
			320,
			18,
			8,
			Colors.Cyan,
			Enum.TextXAlignment.Center,
			4
		)
		local fKeys = profile.keys[feat.keyType] or 0
		UITheme.makeButton(
			featCard,
			"PullFeat",
			if fKeys > 0 then string.format("OPEN x1 (KEY:%d)", fKeys) else "OPEN x1 (300 GEM)",
			54,
			86,
			232,
			38,
			"PrimaryGold",
			11,
			function()
				cb.emit("PullGacha", feat.id)
			end,
			4
		)
		local barBg = UITheme.makePanel(featCard, "PityBar", 20, 130, 300, 12, Colors.Line, Colors.BgDeep, 4)
		local barFill = Instance.new("Frame")
		barFill.Size = UDim2.fromScale(math.clamp(pity.cumulativeSpecial / 180, 0.03, 1), 1)
		barFill.BackgroundColor3 = Colors.Cyan
		barFill.BorderSizePixel = 0
		barFill.ZIndex = 5
		barFill.Parent = barBg

		-- Remaining 4 Chests
		local y = 212
		for i = 1, #MetaCatalog.GachaChests do
			local c = MetaCatalog.GachaChests[i]
			if c.id ~= feat.id then
				local keysOwned = profile.keys[c.keyType] or 0
				local parts: { string } = {}
				for r = 1, #c.rates do
					table.insert(parts, string.format("%s %.2f%%", c.rates[r].tier, c.rates[r].ratePct))
				end
				local card = UITheme.makePanel(container, "Chest_" .. c.id, 10, y, 340, 62, Colors.Line, Colors.Card, 2)
				UITheme.makeLabel(
					card,
					"Name",
					string.format("%s (Key:%d)", c.name, keysOwned),
					8,
					4,
					236,
					16,
					9,
					Colors.Gold,
					Enum.TextXAlignment.Left,
					3,
					true
				)
				UITheme.makeLabel(
					card,
					"Rates",
					table.concat(parts, " | "),
					8,
					22,
					236,
					34,
					7,
					Colors.Muted,
					Enum.TextXAlignment.Left,
					3
				)
				local pullLabel = if keysOwned > 0
					then "PULL\n1 KEY"
					elseif c.costGems ~= nil then string.format("PULL\n%d GEM", c.costGems)
					else "KEY\nONLY"
				UITheme.makeButton(card, "Pull", pullLabel, 250, 10, 82, 42, "AccentPurple", 8, function()
					cb.emit("PullGacha", c.id)
				end, 4)
				y += 66
			end
		end
	elseif activeSub == "BAGS" then
		local preset = profile.presets[profile.activePresetIndex]
		local heroDef = if preset ~= nil then MetaCatalog.HeroById[preset.heroId] else nil
		local heroClass = if heroDef ~= nil then heroDef.heroClass else "Warrior"
		local curTier = profile.unlockedBackpackTiers[heroClass] or "Base"
		UITheme.makeLabel(
			container,
			"BT",
			string.format("%s BACKPACK TIER: %s", string.upper(heroClass), string.upper(curTier)),
			10,
			56,
			340,
			22,
			11,
			Colors.Gold,
			Enum.TextXAlignment.Center,
			3,
			true
		)

		local tiers = {
			{ id = "Base", slots = "24 Slots", desc = "Starter pack", cost = "FREE", variant = "SecondaryStone" },
			{
				id = "Rare",
				slots = "36 Slots",
				desc = "Full width and two center pockets",
				cost = "1,500 COINS",
				variant = "AccentPurple",
			},
			{
				id = "Legendary",
				slots = "48 Slots (FULL 8x6)",
				desc = "Unlocks maximum build power",
				cost = "900 GEMS",
				variant = "PrimaryGold",
			},
		}
		for i = 1, #tiers do
			local t = tiers[i]
			local owned = i == 1 or curTier == "Legendary" or curTier == t.id
			local card = UITheme.makePanel(
				container,
				"Bag_" .. t.id,
				10,
				92 + (i - 1) * 114,
				340,
				102,
				Colors.Gold,
				Colors.Card,
				2
			)
			UITheme.makeLabel(
				card,
				"N",
				string.format("%s BACKPACK — %s", string.upper(t.id), t.slots),
				14,
				14,
				312,
				22,
				12,
				Colors.Text,
				Enum.TextXAlignment.Left,
				3,
				true
			)
			UITheme.makeLabel(card, "D", t.desc, 14, 38, 312, 20, 9, Colors.Muted, Enum.TextXAlignment.Left, 3)
			UITheme.makeButton(
				card,
				"Buy_" .. t.id,
				if owned then "OWNED" else "UNLOCK  (" .. t.cost .. ")",
				14,
				62,
				312,
				30,
				t.variant :: any,
				10,
				function()
					if not owned then
						cb.emit("BuyBackpackTier", t.id)
					end
				end,
				4
			)
		end
	else
		UITheme.makeLabel(
			container,
			"RL",
			"ROBUX STORE (Gamepasses & DevProducts)",
			10,
			54,
			340,
			20,
			10,
			Colors.Green,
			Enum.TextXAlignment.Center,
			3,
			true
		)
		for i = 1, math.min(6, #MetaCatalog.RobuxCatalog) do
			local p = MetaCatalog.RobuxCatalog[i]
			local card =
				UITheme.makePanel(container, "RP_" .. p.id, 10, 80 + (i - 1) * 64, 340, 56, Colors.Line, Colors.Card, 2)
			UITheme.makeLabel(
				card,
				"N",
				string.format("[%s] %s", if p.kind == "Gamepass" then "PASS" else "PROD", p.name),
				10,
				8,
				226,
				18,
				10,
				Colors.Gold,
				Enum.TextXAlignment.Left,
				3,
				true
			)
			UITheme.makeLabel(card, "D", p.desc, 10, 28, 226, 18, 8, Colors.Muted, Enum.TextXAlignment.Left, 3)
			UITheme.makeButton(
				card,
				"Price",
				string.format("%d R$", p.robuxPrice),
				244,
				12,
				86,
				32,
				"SuccessGreen",
				10,
				function()
					-- Placeholder until published productId is configured in MetaCatalog
				end,
				4
			)
		end
	end

	-- Bottom Sub-Tabs (CHESTS | BAGS | ROBUX) matching ref 06
	local subs: { ShopSubTab } = { "CHESTS", "BAGS", "ROBUX" }
	for i = 1, #subs do
		local sub = subs[i]
		local active = activeSub == sub
		UITheme.makeButton(
			container,
			"SSub_" .. sub,
			sub,
			10 + (i - 1) * 116,
			484,
			108,
			30,
			if active then "TabActive" else "SecondaryStone",
			9,
			function()
				cb.setSubTab(sub)
				cb.rerender()
			end,
			6
		)
	end
end

return LobbyShopTab
