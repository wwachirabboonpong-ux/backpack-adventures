--!strict
-- Lobby ITEM Tab matching ref 07 (4-col Hero Portrait Grid) & ref 09 (Paper-Doll Gear Stage + 5-col Grid).
-- Slim top Preset bar + 5 Sub-tabs (HERO | GEAR | PET | BLESS | END) anchored at bottom y=486.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MetaCatalog = require(Shared.Configs.MetaCatalog)
local Phase5Catalog = require(Shared.Configs.Phase5Catalog)
local Phase5Engine = require(Shared.Engine.Phase5Engine)
local Phase6Catalog = require(Shared.Configs.Phase6Catalog)
local Phase6Engine = require(Shared.Engine.Phase6Engine)
local UITheme = require(Shared.UI.UITheme)

local Colors = UITheme.Colors

export type ItemSubTab = "HERO" | "GEAR" | "PET" | "BLESS" | "END"
export type EndSubTab = "ART" | "CRAFT" | "AURA" | "SKIN"

export type ItemTabCallbacks = {
	emit: (action: string, arg: any?) -> (),
	rerender: () -> (),
	getSubTab: () -> ItemSubTab,
	setSubTab: (sub: ItemSubTab) -> (),
	getEndSubTab: () -> EndSubTab,
	setEndSubTab: (sub: EndSubTab) -> (),
	getSelectedHero: () -> string,
	setSelectedHero: (heroId: string) -> (),
}

local STAT_DISPLAY: { [string]: string } = {
	atk = "ATK",
	hp = "HP",
	block = "BLK",
	pctAtk = "%ATK",
	pctHp = "%HP",
	critChance = "%CRIT",
}

local CLASS_COLORS = {
	Warrior = Color3.fromRGB(56, 189, 248),
	Ranger = Color3.fromRGB(74, 222, 128),
	Wizard = Color3.fromRGB(192, 132, 252),
}

local GRADE_COLORS: { [string]: Color3 } = {
	Common = Color3.fromRGB(148, 163, 184),
	Uncommon = Color3.fromRGB(34, 197, 94),
	Rare = Color3.fromRGB(56, 189, 248),
	Epic = Color3.fromRGB(192, 38, 211),
	Legendary = Color3.fromRGB(245, 158, 11),
	Mythic = Color3.fromRGB(244, 63, 94),
}

local LobbyItemTab = {}

function LobbyItemTab.Render(container: Frame, state: { [string]: any }, cb: ItemTabCallbacks)
	local profile = state.profile
	local stats = state.metaStats
	local activeItemSub = cb.getSubTab()
	local activeEndSub = cb.getEndSubTab()
	local preset = profile.presets[profile.activePresetIndex] or profile.presets[1]

	-- Slim Top Preset Bar (y=4, h=26) matching ref 07 & 09
	local presetBar = UITheme.makePanel(container, "PresetBar", 8, 4, 344, 26, Colors.Line, Colors.Panel, 4)
	UITheme.makeLabel(
		presetBar,
		"Title",
		string.format("PRESET %d", profile.activePresetIndex),
		8,
		0,
		120,
		26,
		9,
		Colors.Gold,
		Enum.TextXAlignment.Left,
		5,
		true
	)
	UITheme.makeButton(
		presetBar,
		"Preset1",
		"P1",
		232,
		3,
		50,
		20,
		if profile.activePresetIndex == 1 then "TabActive" else "SecondaryStone",
		8,
		function()
			cb.emit("SelectPreset", 1)
		end,
		5
	)
	UITheme.makeButton(
		presetBar,
		"Preset2",
		"P2",
		286,
		3,
		50,
		20,
		if profile.activePresetIndex == 2 then "TabActive" else "SecondaryStone",
		8,
		function()
			cb.emit("SelectPreset", 2)
		end,
		5
	)

	if activeItemSub == "HERO" then
		-- 4-Column Hero Portrait Grid grouped by Class (matches ref 07!)
		local classes = { "Warrior", "Ranger", "Wizard" }
		local y = 36
		local selId = cb.getSelectedHero()

		for cIdx = 1, #classes do
			local cls = classes[cIdx]
			local cColor = CLASS_COLORS[cls]
			UITheme.makeLabel(
				container,
				"Cls_" .. cls,
				string.upper(cls),
				12,
				y,
				80,
				16,
				9,
				cColor,
				Enum.TextXAlignment.Left,
				4,
				true
			)
			local divider = Instance.new("Frame")
			divider.Position = UDim2.fromOffset(82, y + 8)
			divider.Size = UDim2.fromOffset(266, 2)
			divider.BackgroundColor3 = cColor
			divider.BackgroundTransparency = 0.65
			divider.BorderSizePixel = 0
			divider.ZIndex = 3
			divider.Parent = container
			y += 18

			local shown = 0
			for i = 1, #MetaCatalog.Heroes do
				local h = MetaCatalog.Heroes[i]
				if h.heroClass == cls and shown < 4 then
					local col = shown
					local cx = 10 + col * 86
					local owned = profile.ownedHeroes[h.id]
					local isEq = preset ~= nil and preset.heroId == h.id
					local isSel = selId == h.id
					local border = if isEq
						then Colors.Gold
						elseif isSel then Colors.Cyan
						elseif owned ~= nil then cColor
						else Colors.Line

					local card = UITheme.makePanel(
						container,
						"H_" .. h.id,
						cx,
						y,
						80,
						86,
						border,
						if owned ~= nil then Colors.Card else Color3.fromRGB(22, 18, 34),
						3
					)
					local port = Instance.new("Frame")
					port.Position = UDim2.fromOffset(18, 12)
					port.Size = UDim2.fromOffset(44, 38)
					port.BackgroundColor3 = if owned ~= nil then cColor else Color3.fromRGB(48, 42, 66)
					port.BorderSizePixel = 0
					port.ZIndex = 4
					port.Parent = card
					local head = Instance.new("Frame")
					head.Position = UDim2.fromOffset(12, 4)
					head.Size = UDim2.fromOffset(20, 16)
					head.BackgroundColor3 = if owned ~= nil then Colors.Gold else Color3.fromRGB(72, 64, 96)
					head.BorderSizePixel = 0
					head.ZIndex = 5
					head.Parent = port

					if isEq then
						local eqTag =
							UITheme.makePanel(card, "EQTag", 8, 2, 64, 14, Colors.Gold, Color3.fromRGB(16, 48, 92), 6)
						UITheme.makeLabel(
							eqTag,
							"L",
							"EQUIPPED",
							0,
							0,
							64,
							14,
							7,
							Colors.Text,
							Enum.TextXAlignment.Center,
							7,
							true
						)
					elseif owned ~= nil and owned.stars > 0 then
						UITheme.makeLabel(
							card,
							"St",
							string.format("%d*", owned.stars),
							4,
							2,
							26,
							14,
							8,
							Colors.Gold,
							Enum.TextXAlignment.Left,
							6,
							true
						)
					end

					local barBg = Instance.new("Frame")
					barBg.Position = UDim2.fromOffset(6, 54)
					barBg.Size = UDim2.fromOffset(68, 12)
					barBg.BackgroundColor3 = Colors.BgDeep
					barBg.BorderSizePixel = 0
					barBg.ZIndex = 5
					barBg.Parent = card
					local shardCur = if owned ~= nil then owned.shards else 0
					local shardReq = if owned ~= nil then (MetaCatalog.getHeroShardCost(owned.stars) or 50) else 50
					local fill = Instance.new("Frame")
					fill.Size = UDim2.fromScale(math.clamp(shardCur / math.max(1, shardReq), 0, 1), 1)
					fill.BackgroundColor3 = if shardCur >= shardReq then Colors.Green else cColor
					fill.BorderSizePixel = 0
					fill.ZIndex = 5
					fill.Parent = barBg
					UITheme.makeLabel(
						barBg,
						"SL",
						string.format("%d/%d", shardCur, shardReq),
						0,
						0,
						68,
						12,
						7,
						Colors.Text,
						Enum.TextXAlignment.Center,
						6
					)

					UITheme.makeLabel(
						card,
						"Name",
						h.name,
						2,
						67,
						76,
						16,
						8,
						if owned ~= nil then Colors.Text else Colors.Muted,
						Enum.TextXAlignment.Center,
						5
					)

					local hit = Instance.new("TextButton")
					hit.Name = "Select_" .. h.id
					hit.Size = UDim2.fromScale(1, 1)
					hit.BackgroundTransparency = 1
					hit.Text = ""
					hit.ZIndex = 8
					hit.Parent = card
					hit.Activated:Connect(function()
						cb.setSelectedHero(h.id)
						cb.rerender()
					end)

					shown += 1
				end
			end
			y += 94
		end

		-- Bottom Selected Hero Action Strip (y=378..476)
		local selDef = MetaCatalog.HeroById[selId] or MetaCatalog.Heroes[1]
		local selOwned = profile.ownedHeroes[selDef.id]
		local selBox = UITheme.makePanel(container, "SelectedHeroBar", 10, 380, 340, 96, Colors.Gold, Colors.Panel, 5)
		local unlockedLinks = (if selOwned ~= nil and selOwned.stars >= 4 then 1 else 0)
			+ (if selOwned ~= nil and selOwned.stars >= 8 then 1 else 0)
		local linkedCnt = if selOwned ~= nil and selOwned.skillLinks ~= nil then #selOwned.skillLinks else 0
		UITheme.makeLabel(
			selBox,
			"N",
			string.format("%s  [%s %s]", selDef.name, selDef.heroClass, selDef.rarity),
			10,
			8,
			220,
			20,
			11,
			Colors.Gold,
			Enum.TextXAlignment.Left,
			6,
			true
		)
		local statTxt = if selOwned ~= nil
			then string.format(
				"%d* | Shards: %d | +%d%% Own | Lnk:%d/%d\nLink Skill: %s",
				selOwned.stars,
				selOwned.shards,
				selDef.ownershipBonusPct,
				linkedCnt,
				unlockedLinks,
				selDef.skillLinkDesc
			)
			else string.format("Locked (Collect 50 Shards)\nLink Skill: %s", selDef.skillLinkDesc)
		UITheme.makeLabel(selBox, "I", statTxt, 10, 30, 210, 54, 8, Colors.Text, Enum.TextXAlignment.Left, 6)
		if selOwned ~= nil then
			local eqNow = preset ~= nil and preset.heroId == selDef.id
			UITheme.makeButton(
				selBox,
				"EqHero",
				if eqNow then "EQUIPPED" else "EQUIP",
				228,
				8,
				102,
				26,
				if eqNow then "SuccessGreen" else "SecondaryStone",
				9,
				function()
					cb.emit("EquipHero", selDef.id)
				end,
				6
			)
			UITheme.makeButton(selBox, "RankHero", "RANK UP ★", 228, 37, 102, 26, "PrimaryGold", 9, function()
				cb.emit("RankUpHero", selDef.id)
			end, 6)
			UITheme.makeButton(
				selBox,
				"LinkHero",
				"LINK SKILL",
				228,
				66,
				102,
				24,
				if unlockedLinks > 0 then "AccentPurple" else "SecondaryStone",
				8,
				function()
					if not selOwned or unlockedLinks == 0 then
						return
					end
					local slot = if unlockedLinks == 2
							and selOwned.skillLinks[1]
							and not selOwned.skillLinks[2]
						then 2
						else 1
					local partnerId = selDef.id
					for i = 1, #MetaCatalog.Heroes do
						local cand = MetaCatalog.Heroes[i]
						if cand.heroClass == selDef.heroClass and cand.id ~= selDef.id then
							if profile.ownedHeroes[cand.id] ~= nil and not table.find(selOwned.skillLinks, cand.id) then
								partnerId = cand.id
								break
							end
						end
					end
					cb.emit("SetHeroSkillLink", { heroId = selDef.id, donorHeroId = partnerId, slotIndex = slot })
				end,
				6
			)
		end
	elseif activeItemSub == "GEAR" then
		-- Paper-Doll Equipment Stage (matches ref 09!)
		local stage =
			UITheme.makePanel(container, "GearStage", 10, 34, 340, 186, Colors.Line, Color3.fromRGB(24, 18, 42), 2)
		-- Center Hero Pedestal
		local hPed = UITheme.makePanel(stage, "HeroDoll", 126, 22, 88, 112, Colors.Gold, Color3.fromRGB(48, 32, 80), 4)
		local torso = Instance.new("Frame")
		torso.Position = UDim2.fromOffset(28, 34)
		torso.Size = UDim2.fromOffset(32, 46)
		torso.BackgroundColor3 = Color3.fromRGB(56, 189, 248)
		torso.BorderSizePixel = 0
		torso.ZIndex = 5
		torso.Parent = hPed
		local head = Instance.new("Frame")
		head.Position = UDim2.fromOffset(24, 14)
		head.Size = UDim2.fromOffset(40, 22)
		head.BackgroundColor3 = Colors.Gold
		head.BorderSizePixel = 0
		head.ZIndex = 5
		head.Parent = hPed
		local heroId = if preset ~= nil then preset.heroId else "fighter"
		local heroDef = MetaCatalog.HeroById[heroId]
		UITheme.makeLabel(
			hPed,
			"HN",
			if heroDef ~= nil then heroDef.name else heroId,
			2,
			90,
			84,
			18,
			9,
			Colors.Text,
			Enum.TextXAlignment.Center,
			6,
			true
		)

		-- 3 Left & 3 Right Permanent Gear Slots (click slot to upgrade LV.1-100!)
		local leftSlots = { "Weapon", "Ring1", "Glove1" }
		local rightSlots = { "Shield", "Ring2", "Glove2" }
		local function drawSlot(slotName: string, sx: number, sy: number)
			local lv = profile.gearSlotLevels[slotName] or 1
			local stoneCost = MetaCatalog.getGearSlotStoneCost(lv)
			local sBtn = UITheme.makeButton(
				stage,
				"Slot_" .. slotName,
				string.format("%s\nLV.%d\n(%dS)", slotName, lv, stoneCost),
				sx,
				sy,
				92,
				44,
				"SecondaryStone",
				8,
				function()
					cb.emit("UpgradeGearSlot", slotName)
				end,
				5
			)
			local st = sBtn:FindFirstChildOfClass("UIStroke")
			if st ~= nil then
				st.Color = Colors.Gold
			end
		end
		for i = 1, 3 do
			drawSlot(leftSlots[i], 14, 10 + (i - 1) * 48)
			drawSlot(rightSlots[i], 234, 10 + (i - 1) * 48)
		end

		-- 3-Stat Strip under Hero
		local sBar = UITheme.makePanel(stage, "StatStrip", 12, 156, 316, 24, Colors.Line, Colors.BgDeep, 5)
		UITheme.makeLabel(
			sBar,
			"HP",
			"HP " .. UITheme.formatCompact(stats.maxHp),
			4,
			0,
			102,
			24,
			9,
			Colors.Red,
			Enum.TextXAlignment.Center,
			6,
			true
		)
		UITheme.makeLabel(
			sBar,
			"ATK",
			"ATK " .. UITheme.formatCompact(stats.totalAtk),
			108,
			0,
			102,
			24,
			9,
			Colors.Gold,
			Enum.TextXAlignment.Center,
			6,
			true
		)
		UITheme.makeLabel(
			sBar,
			"BLK",
			"BLK " .. UITheme.formatCompact(stats.initialBlock),
			212,
			0,
			102,
			24,
			9,
			Colors.Cyan,
			Enum.TextXAlignment.Center,
			6,
			true
		)

		-- Materials + Merge (Fuse 3) Bar
		local mBar = UITheme.makePanel(container, "MergeBar", 10, 226, 340, 32, Colors.Line, Colors.Panel, 4)
		UITheme.makeLabel(
			mBar,
			"M",
			string.format(
				"Stones:%d  BP:%d  Items:%d",
				profile.enhanceStones,
				profile.blueprints,
				#profile.gearInventory
			),
			8,
			0,
			210,
			32,
			8,
			Colors.Cyan,
			Enum.TextXAlignment.Left,
			5
		)
		UITheme.makeButton(mBar, "FuseBtn", "MERGE (FUSE 3)", 218, 4, 114, 24, "SuccessGreen", 8, function()
			local inv = profile.gearInventory
			for a = 1, #inv do
				local matches = { inv[a].uid }
				for b = a + 1, #inv do
					if inv[b].slot == inv[a].slot and inv[b].grade == inv[a].grade then
						table.insert(matches, inv[b].uid)
						if #matches == 3 then
							cb.emit("FuseGear", { uid1 = matches[1], uid2 = matches[2], uid3 = matches[3] })
							return
						end
					end
				end
			end
			cb.emit("FuseGear", { uid1 = "", uid2 = "", uid3 = "" })
		end, 5)

		-- 5-Column Gear Inventory Grid (matches ref 09!)
		local invFrame = UITheme.makePanel(container, "GearInv", 10, 264, 340, 214, Colors.Line, Colors.BgDeep, 2)
		UITheme.makeLabel(
			invFrame,
			"Hint",
			"Tap gear to equip or remove  |  RESET returns upgrades",
			8,
			4,
			324,
			16,
			8,
			Colors.Muted,
			Enum.TextXAlignment.Center,
			3
		)
		for i = 1, math.min(15, #profile.gearInventory) do
			local g = profile.gearInventory[i]
			local col = (i - 1) % 5
			local row = math.floor((i - 1) / 5)
			local gx = 10 + col * 65
			local gy = 24 + row * 62
			local gColor = GRADE_COLORS[g.grade] or Colors.Line
			local tile = UITheme.makePanel(invFrame, "GI_" .. g.uid, gx, gy, 60, 56, gColor, Colors.Card, 4)
			if g.isSEpic then
				UITheme.makeLabel(tile, "S", "S", 2, 2, 14, 14, 9, Colors.Gold, Enum.TextXAlignment.Center, 6, true)
			end
			UITheme.makeLabel(
				tile,
				"Slot",
				string.upper(string.sub(g.slot, 1, 3)),
				4,
				12,
				52,
				18,
				10,
				gColor,
				Enum.TextXAlignment.Center,
				5,
				true
			)
			UITheme.makeLabel(
				tile,
				"Enh",
				string.format("+%d", g.enhance),
				4,
				34,
				52,
				16,
				8,
				Colors.Text,
				Enum.TextXAlignment.Center,
				5
			)
			local hit = Instance.new("TextButton")
			hit.Name = "Equip_" .. g.uid
			hit.Size = UDim2.fromScale(1, if g.enhance > 0 then 0.6 else 1)
			hit.BackgroundTransparency = 1
			hit.Text = ""
			hit.ZIndex = 7
			hit.Parent = tile
			if preset.gearUids[g.slot] == g.uid then
				UITheme.makeLabel(
					tile,
					"Active",
					"ON",
					34,
					1,
					24,
					12,
					8,
					Colors.Green,
					Enum.TextXAlignment.Right,
					6,
					true
				)
			end
			hit.Activated:Connect(function()
				cb.emit("EquipGear", g.uid)
			end)
			if g.enhance > 0 then
				UITheme.makeButton(tile, "Reset", "RST +" .. g.enhance, 2, 34, 56, 20, "SecondaryStone", 8, function()
					cb.emit("GearReset", g.uid)
				end, 8)
			end
		end
	elseif activeItemSub == "PET" then
		UITheme.makeLabel(
			container,
			"TreatsLbl",
			string.format("Pet Treats: %d  |  Owned Pets: %d", profile.petTreats, #profile.ownedPets),
			10,
			36,
			340,
			18,
			9,
			Colors.Green,
			Enum.TextXAlignment.Center,
			4,
			true
		)
		local y = 60
		for i = 1, math.min(6, #profile.ownedPets) do
			local p = profile.ownedPets[i]
			local def = MetaCatalog.PetById[p.petId]
			local name = if def ~= nil then def.name else p.petId
			local desc = if def ~= nil then def.activeDesc else ""
			local cost = MetaCatalog.getPetTreatCost(p.level)
			local card = UITheme.makePanel(container, "P_" .. p.uid, 10, y, 340, 56, Colors.Line, Colors.Card, 2)
			UITheme.makeLabel(
				card,
				"T",
				string.format("%s  LV.%d/%d", name, p.level, MetaCatalog.MAX_PET_LEVEL),
				8,
				6,
				210,
				18,
				10,
				Colors.Text,
				Enum.TextXAlignment.Left,
				3,
				true
			)
			UITheme.makeButton(
				card,
				"Equip",
				if table.find(preset.petUids, p.uid) then "REMOVE" else "EQUIP",
				148,
				14,
				68,
				28,
				"SecondaryStone",
				8,
				function()
					cb.emit("TogglePet", p.uid)
				end,
				5
			)
			UITheme.makeLabel(card, "D", desc, 8, 28, 138, 20, 8, Colors.Muted, Enum.TextXAlignment.Left, 3)
			UITheme.makeButton(
				card,
				"Up",
				string.format("+LV (%d)", cost),
				220,
				14,
				62,
				28,
				"PrimaryGold",
				8,
				function()
					cb.emit("LevelUpPet", p.uid)
				end,
				4
			)
			UITheme.makeButton(card, "Rst", "RST", 286, 14, 46, 28, "SecondaryStone", 8, function()
				cb.emit("ResetPetLevel", p.uid)
			end, 4)
			y += 62
		end
	elseif activeItemSub == "BLESS" then
		local heroId = if preset ~= nil then preset.heroId else "fighter"
		local bState = Phase5Engine.getOrCreateHeroBlessing(profile, heroId)
		local bPreset = bState.presets[bState.activePreset]
		local gemCost, sealCost, lockedCount = Phase5Engine.getBlessingRollCost(bPreset)

		UITheme.makeLabel(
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
			36,
			340,
			18,
			10,
			Colors.Gold,
			Enum.TextXAlignment.Center,
			3,
			true
		)
		UITheme.makeLabel(
			container,
			"BlessRes",
			string.format(
				"Hero: %s  |  Class Gems: %d  |  Seal Stones: %d",
				heroId,
				profile.classGems,
				profile.sealStones
			),
			10,
			56,
			340,
			16,
			9,
			Colors.Cyan,
			Enum.TextXAlignment.Center
		)

		for pIdx = 1, 3 do
			local active = bState.activePreset == pIdx
			UITheme.makeButton(
				container,
				"BP_" .. tostring(pIdx),
				"BLESS P" .. tostring(pIdx),
				10 + (pIdx - 1) * 116,
				78,
				108,
				28,
				if active then "TabActive" else "SecondaryStone",
				9,
				function()
					cb.emit("SelectBlessingPreset", pIdx)
				end
			)
		end

		local sy = 114
		for sIdx = 1, Phase5Catalog.BLESSING_SLOT_COUNT do
			local s = bPreset.slots[sIdx]
			local card = UITheme.makePanel(
				container,
				"BSlot_" .. tostring(sIdx),
				10,
				sy,
				340,
				50,
				if s.locked then Colors.Gold else Colors.Line,
				Colors.Card,
				2
			)
			local prettyStat = STAT_DISPLAY[s.stat] or string.upper(s.stat)
			local valText = if s.value > 0
				then string.format("Slot %d [%s]  +%d %s", sIdx, s.rarity, s.value, prettyStat)
				else string.format("Slot %d  (Empty - Roll to unlock)", sIdx)
			local textColor = if s.rarity == "Legendary"
				then Colors.Gold
				elseif s.rarity == "Epic" then Color3.fromRGB(192, 132, 252)
				elseif s.rarity == "Rare" then Colors.Cyan
				else Colors.Text
			UITheme.makeLabel(card, "V", valText, 10, 14, 232, 22, 9, textColor, Enum.TextXAlignment.Left, 3)
			UITheme.makeButton(
				card,
				"Lck",
				if s.locked then "LOCKED" else "OPEN",
				250,
				11,
				80,
				28,
				if s.locked then "PrimaryGold" else "SecondaryStone",
				8,
				function()
					cb.emit("ToggleBlessingLock", sIdx)
				end,
				4
			)
			sy += 56
		end

		local rollLabel = if lockedCount >= 5
			then "ALL SLOTS LOCKED"
			else string.format("ROLL (%d CG + %d SEAL)", gemCost, sealCost)
		UITheme.makeButton(
			container,
			"RollBlessBtn",
			rollLabel,
			10,
			404,
			340,
			44,
			if lockedCount >= 5 then "SecondaryStone" else "AccentPurple",
			11,
			function()
				cb.emit("RollBlessing")
			end,
			4
		)
		UITheme.makeLabel(
			container,
			"BlessHint",
			"Locked slots stay unchanged. Each roll grants +10 Blessing XP.",
			10,
			454,
			340,
			18,
			8,
			Colors.Muted,
			Enum.TextXAlignment.Center
		)
	else
		-- Phase 6 END Sub-tab: ART | CRAFT | AURA | SKIN
		local endSubs: { EndSubTab } = { "ART", "CRAFT", "AURA", "SKIN" }
		for i = 1, #endSubs do
			local es = endSubs[i]
			local active = activeEndSub == es
			UITheme.makeButton(
				container,
				"ESub_" .. es,
				es,
				10 + (i - 1) * 87,
				36,
				80,
				24,
				if active then "TabActive" else "SecondaryStone",
				8,
				function()
					cb.setEndSubTab(es)
					cb.rerender()
				end
			)
		end

		if activeEndSub == "ART" then
			local hdr = UITheme.makePanel(container, "ArtHdr", 10, 66, 340, 82, Colors.Gold, Colors.Card, 2)
			UITheme.makeLabel(
				hdr,
				"Info",
				string.format(
					"ARTIFACT & PRAY  |  Holy Fire: %d  |  Pity: %d/%d",
					profile.holyFire,
					profile.artifactPity,
					Phase6Catalog.PRAY_PITY
				),
				8,
				4,
				324,
				18,
				9,
				Colors.Gold,
				Enum.TextXAlignment.Center,
				3,
				true
			)
			UITheme.makeButton(hdr, "PrayF", "PRAY (1 FIRE)", 10, 26, 102, 28, "AccentPurple", 8, function()
				cb.emit("PrayArtifact", false)
			end, 4)
			UITheme.makeButton(hdr, "PrayG", "PRAY (1.5K G)", 119, 26, 102, 28, "SecondaryStone", 8, function()
				cb.emit("PrayArtifact", true)
			end, 4)
			local rushLabel = if profile.artifactRushClaimed
				then "RUSH DONE"
				else string.format("RUSH %d/%d", profile.artifactRushPulls, Phase6Catalog.ARTIFACT_RUSH_TARGET)
			UITheme.makeButton(hdr, "RushA", rushLabel, 228, 26, 102, 28, "PrimaryGold", 8, function()
				cb.emit("ClaimArtifactRush")
			end, 4)
			UITheme.makeLabel(
				hdr,
				"Rates",
				"Rates: Shards 70.00% | Enh 20.00% | Fire 8.00% | Full 2.00%",
				8,
				60,
				324,
				16,
				7,
				Colors.Muted,
				Enum.TextXAlignment.Center,
				3
			)

			local ay = 156
			for i = 1, math.min(6, #Phase6Catalog.Artifacts) do
				local a = Phase6Catalog.Artifacts[i]
				local owned = Phase6Engine.getOrCreateArtifact(profile, a.id)
				local isEq = profile.equippedArtifactId == a.id
				local card = UITheme.makePanel(
					container,
					"Art_" .. a.id,
					10,
					ay,
					340,
					48,
					if isEq then Colors.Gold else Colors.Line,
					Colors.Card,
					2
				)
				UITheme.makeLabel(
					card,
					"N",
					string.format("%s [%s] %d*", a.name, a.rarity, owned.stars),
					8,
					4,
					210,
					18,
					9,
					if owned.unlocked then Colors.Text else Colors.Muted,
					Enum.TextXAlignment.Left,
					3
				)
				UITheme.makeLabel(
					card,
					"S",
					string.format("Shards: %d  |  %s", owned.shards, a.synergyDesc),
					8,
					24,
					210,
					18,
					7,
					Colors.Muted,
					Enum.TextXAlignment.Left,
					3
				)
				if not owned.unlocked then
					UITheme.makeButton(card, "Res", "RESTORE\n50 SHD", 238, 7, 92, 34, "AccentPurple", 8, function()
						cb.emit("RestoreArtifact", a.id)
					end, 4)
				else
					UITheme.makeButton(
						card,
						"Eq",
						if isEq then "EQ" else "USE",
						220,
						10,
						46,
						28,
						if isEq then "SuccessGreen" else "SecondaryStone",
						8,
						function()
							cb.emit("EquipArtifact", a.id)
						end,
						4
					)
					UITheme.makeButton(card, "Up", "STAR+", 272, 10, 58, 28, "PrimaryGold", 8, function()
						cb.emit("UpgradeArtifact", a.id)
					end, 4)
				end
				ay += 53
			end
		elseif activeEndSub == "CRAFT" then
			local cBox = UITheme.makePanel(container, "CraftHdr", 10, 68, 340, 118, Colors.Gold, Colors.Card, 2)
			UITheme.makeLabel(
				cBox,
				"T",
				"GEAR DISASSEMBLY & CRAFTING (Ch.50+)",
				10,
				8,
				320,
				20,
				10,
				Colors.Gold,
				Enum.TextXAlignment.Center,
				3,
				true
			)
			UITheme.makeLabel(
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
				Colors.Cyan,
				Enum.TextXAlignment.Center,
				3
			)
			UITheme.makeButton(
				cBox,
				"CraftBtn",
				"CRAFT 1 LEGENDARY PROTOTYPE (12 SCRAP)",
				20,
				64,
				300,
				38,
				"AccentPurple",
				9,
				function()
					cb.emit("CraftLegendaryPrototype")
				end,
				4
			)
			local cy = 196
			UITheme.makeLabel(
				container,
				"DLbl",
				"UN-EQUIPPED EPIC GEAR (Disassemble -> +1 Scrap)",
				10,
				cy,
				340,
				18,
				8,
				Colors.Muted,
				Enum.TextXAlignment.Left
			)
			cy += 22
			local shown = 0
			for i = 1, #profile.gearInventory do
				local g = profile.gearInventory[i]
				if g.grade == "Epic" and shown < 5 then
					shown += 1
					local card =
						UITheme.makePanel(container, "Dis_" .. g.uid, 10, cy, 340, 40, Colors.Line, Colors.Card, 2)
					UITheme.makeLabel(
						card,
						"N",
						string.format("%s [Epic]", g.name),
						8,
						10,
						210,
						20,
						9,
						Colors.Text,
						Enum.TextXAlignment.Left,
						3
					)
					UITheme.makeButton(card, "D", "DISASSEMBLE", 232, 6, 98, 28, "DangerRed", 8, function()
						cb.emit("DisassembleEpicGear", g.uid)
					end, 4)
					cy += 44
				end
			end
			if shown == 0 then
				UITheme.makeLabel(
					container,
					"NoEpic",
					"No Epic gear in inventory.",
					10,
					cy + 16,
					340,
					24,
					9,
					Colors.Muted,
					Enum.TextXAlignment.Center
				)
			end
		elseif activeEndSub == "AURA" then
			UITheme.makeLabel(
				container,
				"ALbl",
				"AURAS (MAX LV.80)",
				10,
				68,
				340,
				20,
				11,
				Colors.Gold,
				Enum.TextXAlignment.Center,
				3,
				true
			)
			local y = 98
			for i = 1, #Phase6Catalog.Auras do
				local a = Phase6Catalog.Auras[i]
				local lv = profile.auraLevels[a.id] or 1
				local coinCost, stoneCost = Phase6Catalog.getAuraUpgradeCost(lv)
				local bonus = (lv - 1) * a.perLevelValue
				local card = UITheme.makePanel(container, "Aura_" .. a.id, 10, y, 340, 74, Colors.Line, Colors.Card, 2)
				UITheme.makeLabel(
					card,
					"N",
					string.format("%s  LV.%d/%d", a.name, lv, Phase6Catalog.AURA_MAX_LEVEL),
					10,
					10,
					210,
					20,
					11,
					Colors.Text,
					Enum.TextXAlignment.Left,
					3
				)
				UITheme.makeLabel(
					card,
					"B",
					string.format("Bonus: +%.2f%% %s", bonus, string.upper(a.stat)),
					10,
					36,
					210,
					20,
					9,
					Colors.Green,
					Enum.TextXAlignment.Left,
					3
				)
				UITheme.makeButton(
					card,
					"Up",
					string.format("UP\n%dC / %dS", coinCost, stoneCost),
					228,
					15,
					102,
					44,
					"PrimaryGold",
					8,
					function()
						cb.emit("UpgradeAura", a.id)
					end,
					4
				)
				y += 84
			end
		else
			UITheme.makeLabel(
				container,
				"SLbl",
				string.format("SKINS (0*-5*)  |  Tokens: %d", profile.skinTokens),
				10,
				68,
				340,
				20,
				10,
				Colors.Gold,
				Enum.TextXAlignment.Center,
				3,
				true
			)
			local y = 94
			for i = 1, #Phase6Catalog.Skins do
				local s = Phase6Catalog.Skins[i]
				local owned = Phase6Engine.getOrCreateSkin(profile, s.id)
				local isEq = profile.equippedSkinId == s.id
				local cost = Phase6Catalog.getSkinStarCost(owned.stars)
				local card = UITheme.makePanel(
					container,
					"Sk_" .. s.id,
					10,
					y,
					340,
					86,
					if isEq then Colors.Gold else Colors.Line,
					Colors.Card,
					2
				)
				UITheme.makeLabel(
					card,
					"N",
					string.format("%s  (%d*/5*)", s.name, owned.stars),
					8,
					6,
					216,
					18,
					10,
					if owned.unlocked then Colors.Text else Colors.Muted,
					Enum.TextXAlignment.Left,
					3
				)
				UITheme.makeLabel(
					card,
					"Sk",
					string.format("Skill: %s", s.skillDesc),
					8,
					24,
					324,
					18,
					8,
					Colors.Cyan,
					Enum.TextXAlignment.Left,
					3
				)
				UITheme.makeLabel(
					card,
					"Q",
					string.format("Quest: %s (%d/%d)", s.questTitle, owned.questProgress, s.questTarget),
					8,
					44,
					220,
					18,
					8,
					Colors.Muted,
					Enum.TextXAlignment.Left,
					3
				)
				UITheme.makeLabel(
					card,
					"B",
					string.format("+%d%% ATK / +%d%% HP", s.bonusPctAtk, s.bonusPctHp),
					8,
					62,
					220,
					18,
					8,
					Colors.Green,
					Enum.TextXAlignment.Left,
					3
				)
				if owned.unlocked then
					UITheme.makeButton(
						card,
						"Eq",
						if isEq then "EQ" else "USE",
						232,
						44,
						46,
						30,
						if isEq then "SuccessGreen" else "SecondaryStone",
						8,
						function()
							cb.emit("EquipSkin", s.id)
						end,
						4
					)
					UITheme.makeButton(
						card,
						"Up",
						string.format("+\n%dT", cost),
						282,
						44,
						48,
						30,
						"PrimaryGold",
						7,
						function()
							cb.emit("UpgradeSkin", s.id)
						end,
						4
					)
				else
					UITheme.makeButton(
						card,
						"Buy",
						string.format("UNLOCK\n%d TOK", cost),
						232,
						44,
						98,
						30,
						"AccentPurple",
						8,
						function()
							cb.emit("UpgradeSkin", s.id)
						end,
						4
					)
				end
				y += 94
			end
		end
	end

	-- 5 Sub-tabs anchored at the BOTTOM right above BottomNav (matches ref 07 & 09!)
	local subs: { ItemSubTab } = { "HERO", "GEAR", "PET", "BLESS", "END" }
	for i = 1, #subs do
		local sub = subs[i]
		local active = activeItemSub == sub
		UITheme.makeButton(
			container,
			"Sub_" .. sub,
			sub,
			8 + (i - 1) * 69,
			486,
			66,
			30,
			if active then "TabActive" else "SecondaryStone",
			8,
			function()
				cb.setSubTab(sub)
				cb.rerender()
			end,
			10
		)
	end
end

return LobbyItemTab
