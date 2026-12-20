--!strict
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Pixels = require(Shared.UI.ItemPixels)
local Theme = require(Shared.UI.UITheme)
local C = Theme.Colors
local Prep = require(Shared.Engine.StagePrep)
local Loadout = require(Shared.Engine.CombatLoadout)
local Stats = require(Shared.Engine.StaminaMath)
local Board = require(Shared.Engine.BoardCompiler)
local Grid = require(Shared.Engine.GridMath)
local Bags = require(Shared.Configs.BackpackTiers)
local Chapter = require(Shared.Configs.Chapter1Config)
local Meta = require(Shared.Configs.MetaCatalog)
local Items = require(Shared.Configs.ItemCatalog)
local Screen = {}
local root: Frame? = nil
local state: any
local emit: (string, any) -> ()
local drafts: { any } = {}
local index, round = 1, 1
local tab = "Hero"
local pending = false
local submitId = 0
local scroll = 0
local msg = ""
local draw: () -> ()
local rgb = Color3.fromRGB

local function box(parent: Instance, x: number, y: number, w: number, h: number, color: Color3, z: number?): Frame
	local f = Instance.new("Frame")
	f.Size = UDim2.fromOffset(w, h)
	f.Position = UDim2.fromOffset(x, y)
	f.BorderSizePixel = 0
	f.BackgroundColor3 = color
	f.ZIndex = z or 1
	f.Parent = parent
	return f
end
local function label(
	parent: Instance,
	t: string,
	x: number,
	y: number,
	w: number,
	h: number,
	size: number,
	color: Color3
)
	local l = Theme.makeLabel(parent, "Caption", t, x, y, w, h, size, color, Enum.TextXAlignment.Center, 5, true)
	l.TextWrapped = false
	l.TextScaled = true
	local cap = Instance.new("UITextSizeConstraint")
	cap.MaxTextSize = size
	cap.MinTextSize = 7
	cap.Parent = l
end
local function button(
	parent: Instance,
	t: string,
	x: number,
	y: number,
	w: number,
	h: number,
	style: any,
	cb: () -> (),
	size: number?
): TextButton
	local b = Theme.makeButton(parent, "Action", t, x, y, w, h, style, size or 12, function()
		if not pending then
			cb()
		end
	end, 3)
	b.TextWrapped = true
	return b
end
local function portrait(parent: Instance, class: string, x: number, y: number, u: number)
	local accent = if class == "Wizard"
		then rgb(191, 127, 250)
		elseif class == "Ranger" then C.Green
		else rgb(255, 100, 60)
	local ink: { [string]: Color3 } = {
		a = accent,
		d = C.PixelOutline,
		b = rgb(83, 110, 159),
		w = rgb(206, 235, 246),
		g = C.Gold,
		s = rgb(252, 191, 141),
	}
	for row, line in
		{
			"....aaaa.....",
			"...aa.aaa....",
			"...a.ddddd...",
			"....dwwwbbd.w",
			"...dwwwbbbbdw",
			"...dbbdddddbw",
			"...dbdsdsdd.w",
			"....dsssssdbb",
			"..aaabgggbdg.",
			"..aggbwwbbdd.",
			".aagwgwbgbd..",
			".aagggbbbd...",
			"aa.ddd..ddd..",
			"...bbb..bbb..",
		}
	do
		for col, code in string.split(line, "") do
			if ink[code] then
				box(parent, x + (col - 1) * u, y + (row - 1) * u, u, u, ink[code], 2)
			end
		end
	end
end

local function stage(parent: Frame, d: any, cp: number, compact: boolean)
	local hero = Meta.HeroById[d.heroId]
	local h = if compact then 105 else 242
	local scene = box(parent, 0, 64, 360, h, rgb(24, 55, 65))
	for i = 0, 14 do
		local x = i * 24
		local height = math.floor(h * (0.46 + (i * 7 % 11) * 0.045))
		box(scene, x, h - height, 24, height, rgb(26, 76, 76))
		box(scene, x + 6, h - height - 7, 12, 7, rgb(26, 76, 76))
		box(scene, x + 9, h - math.floor(height * 0.8), 8, math.floor(height * 0.8), rgb(18, 46, 53))
	end
	box(scene, 0, h - 23, 360, 23, rgb(16, 32, 42))
	box(scene, 0, h - 26, 360, 3, rgb(81, 159, 107))
	if tab == "Gear" then
		portrait(scene, hero.heroClass, 30, 9, 6)
	else
		portrait(scene, hero.heroClass, if compact then 48 else 29, if compact then 5 else 50, if compact then 4 else 7)
	end
	label(
		scene,
		hero.name .. "  " .. state.profile.ownedHeroes[d.heroId].stars .. "★",
		4,
		h - 47,
		136,
		20,
		14,
		C.Text
	)
	label(scene, "CP  " .. cp, 6, h - 22, 132, 21, 16, C.Gold)
	if tab == "Gear" then
		for i, slot in Meta.GearSlots do
			local equipped = d.gearUids[slot] ~= nil
			button(
				scene,
				slot .. "\n" .. (if equipped then "LV " .. (state.profile.gearSlotLevels[slot] or 1) else "+"),
				6 + ((i - 1) % 3) * 46,
				101 + math.floor((i - 1) / 3) * 46,
				42,
				42,
				if equipped then "AccentPurple" else "SecondaryStone",
				function()
					if equipped then
						d.gearUids[slot] = nil
						msg = ""
					else
						msg = "Select a " .. slot .. " below"
					end
					draw()
				end,
				10
			)
		end
	end
	local lastX, lastY = 0, 0
	for i = 1, 12 do
		local row = math.floor((i - 1) / 4)
		local col = (i - 1) % 4
		local x = 158 + (if row == 1 then 3 - col else col) * 55
		local y = if compact then 72 - row * 31 else 145 - row * 56
		if i > 1 then
			box(
				scene,
				math.min(x, lastX),
				math.min(y, lastY),
				math.abs(x - lastX) + 3,
				math.abs(y - lastY) + 3,
				rgb(178, 179, 123)
			)
		end
		lastX, lastY = x, y
		local cfg = Chapter.getRound(i)
		local boss = cfg.isBoss or cfg.isMiniBoss
		local size = if compact then 24 else 36
		local off = math.floor(size / 2)
		button(
			scene,
			tostring(i),
			x - off,
			y - off,
			size,
			size,
			if round == i
				then "PrimaryGold"
				elseif boss then "DangerRed"
				elseif i <= state.profile.bestRound then "SuccessGreen"
				else "SecondaryStone",
			function()
				round = i
				msg = ""
				draw()
			end,
			if compact then 11 else 15
		)
		if i == state.profile.bestRound then
			box(scene, x + off - 3, y - off - 4, 2, 14, C.Text, 4)
			box(scene, x + off - 1, y - off - 4, 10, 7, C.Gold, 4)
		end
		if boss and not compact then
			label(scene, if cfg.isBoss then "BOSS" else "ELITE", x - 25, y - 33, 50, 14, 10, C.Gold)
		end
	end
	local cfg = Chapter.getRound(round)
	label(scene, "R" .. round .. "  " .. cfg.enemyName, 140, h - 22, 217, 20, 13, C.Text)
	if not compact then
		label(
			scene,
			"CP "
				.. Board.computeCP(cfg.stats)
				.. "  •  "
				.. (if cfg.timeoutPolicy == "SurviveToWin" then "Survive 30s" else "Sudden death"),
			140,
			h - 49,
			216,
			21,
			11,
			C.Cyan
		)
	end
end

local function pack(parent: Frame, d: any, kit: any)
	local tier = Bags.getTier(d.tier)
	local tiers = Bags.getAllTierIds()
	local max = table.find(tiers, Prep.unlocked(state.profile, d.heroId)) or 1
	local card = box(parent, 8, 178, 103, 172, C.Card)
	label(card, "BACKPACK", 2, 5, 99, 20, 13, C.Gold)
	label(card, Meta.HeroById[d.heroId].heroClass .. "  •  " .. tier.unlockedCount, 2, 25, 99, 18, 11, C.Text)
	for i, id in tiers do
		button(
			card,
			id .. " " .. Bags.getTier(id).unlockedCount .. (if i > max then " 🔒" else ""),
			6,
			48 + (i - 1) * 40,
			91,
			33,
			if id == d.tier then "AccentPurple" else "SecondaryStone",
			function()
				if i <= max then
					d.tier = id
					msg = ""
				else
					msg = id .. " backpack locked"
				end
				draw()
			end,
			10
		)
	end
	for i = 1, 3 do
		local pet = Meta.PetById[kit.pets[i]]
		button(
			parent,
			if pet then pet.name .. " ×" else "+ Pet " .. i,
			118 + (i - 1) * 79,
			174,
			74,
			26,
			if pet then "AccentPurple" else "SecondaryStone",
			function()
				if pet then
					table.remove(d.petUids, i)
				else
					tab = "Pet"
					scroll = 0
				end
				msg = ""
				draw()
			end,
			11
		)
	end
	local startX = 124
	local startY = 203
	local function cell(c: number, r: number, color: Color3, z: number): Frame
		return box(parent, startX + (c - 1) * 28, startY + (r - 1) * 28, 26, 26, color, z)
	end
	for i = 1, 48 do
		local c, r = Grid.fromRowMajorIndex(i)
		if tier.mask[i] then
			cell(c, r, C.Line, 1)
		end
	end
	local tray = 0
	for i, item in Prep.pack(kit, d.tier) do
		if item.inHoldingTray then
			tray += 1
			continue
		end
		local cfg = Items.get(item.configId)
		local color = if i > 6 and not item.isPermanentGear
			then rgb(18, 129, 114)
			elseif item.isPermanentGear then rgb(155, 94, 47)
			else C.Purple
		for j, pos in Grid.getOccupiedCells(cfg.footprint, 0, item.gridCol, item.gridRow) do
			local f = cell(pos.col, pos.row, color, 2)
			if j == 1 then
				Pixels.icon(f, cfg.id)
			end
		end
	end
	label(parent, "Tray +" .. tray, 8, 350, 103, 19, 11, C.Muted)
end

local function supplies(parent: Frame, d: any)
	local count = { 0, 0 }
	for k = 1, 2 do
		local x = 6 + (k - 1) * 176
		box(parent, x, 438, 171, 127, C.Card)
		box(parent, x, 546, 171, 19, C.Line, 2)
		label(parent, "COST  " .. (k + 1), x, 546, 171, 19, 11, C.Gold)
	end
	for _, opt in Prep.options do
		local k = opt.cost - 1
		local n = count[k]
		count[k] += 1
		local cfg = Items.get(opt.id)
		local pos = table.find(d.supplies, opt.id)
		local locked = state.profile.ownedHeroes[d.heroId].stars < opt.stars
		local b = button(
			parent,
			"",
			11 + (k - 1) * 176 + n % 2 * 82,
			442 + math.floor(n / 2) * 52,
			78,
			47,
			if pos then "SuccessGreen" else "SecondaryStone",
			function()
				if locked then
					msg = "Requires " .. opt.stars .. "★ " .. Meta.HeroById[d.heroId].name
				elseif pos then
					table.remove(d.supplies, pos)
					msg = ""
				elseif Prep.used(d.supplies) + opt.cost > Prep.limit(state.profile, d.heroId) then
					msg = "Supply limit reached"
				else
					table.insert(d.supplies, opt.id)
					msg = cfg.name .. " selected"
				end
				draw()
			end
		)
		local cells = Grid.getOccupiedCells(cfg.footprint, 0, 1, 1)
		local w, h = 1, 1
		for _, v in cells do
			w = math.max(w, v.col)
			h = math.max(h, v.row)
		end
		local u = math.min(11, math.floor(25 / h))
		for _, v in cells do
			box(
				b,
				math.floor((78 - u * w) / 2) + (v.col - 1) * u,
				4 + (v.row - 1) * u,
				u - 1,
				u - 1,
				if locked then C.Muted elseif pos then C.Gold else C.Cyan,
				4
			)
		end
		if locked then
			label(b, opt.stars .. "★", 3, 4, 21, 16, 11, C.Gold)
		end
		label(b, cfg.name, 2, 30, 74, 14, 10, if locked then C.Muted else C.Text)
	end
end

local function inventory(parent: Frame, d: any, top: number)
	local list = Instance.new("ScrollingFrame")
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.Position = UDim2.fromOffset(4, top)
	list.Size = UDim2.fromOffset(352, 565 - top)
	list.ScrollBarThickness = 3
	list.Parent = parent
	local n = 0
	local function card(title: string, detail: string, active: boolean, locked: boolean, cb: () -> ())
		local b = button(
			list,
			"",
			5 + n % 3 * 115,
			5 + math.floor(n / 3) * 61,
			108,
			54,
			if active then "SuccessGreen" elseif locked then "TabIdle" else "AccentPurple",
			function()
				scroll = list.CanvasPosition.Y
				msg = ""
				if locked then
					msg = title .. " locked"
				else
					cb()
				end
				draw()
			end
		)
		label(b, title, 3, 4, 102, 22, 14, if locked then C.Muted else C.Text)
		label(
			b,
			if locked then "LOCKED" elseif active then "✓ " .. detail else detail,
			3,
			27,
			102,
			20,
			11,
			if active then C.Gold else C.Text
		)
		n += 1
	end
	local profile = state.profile
	if tab == "Hero" then
		for _, hero in Meta.Heroes do
			local owned = profile.ownedHeroes[hero.id]
			card(
				hero.name,
				hero.heroClass .. " " .. (if owned then owned.stars else 0) .. "★",
				hero.id == d.heroId,
				not owned,
				function()
					if d.heroId ~= hero.id then
						d.heroId = hero.id
						d.tier = Prep.unlocked(profile, hero.id)
						if not Prep.validate(profile, d) then
							d.supplies = {}
							msg = "Reselect supplies for this hero"
						end
					end
				end
			)
		end
	elseif tab == "Gear" then
		for _, g in profile.gearInventory do
			local equipped = d.gearUids[g.slot] == g.uid
			card(
				g.slot .. " +" .. g.enhance,
				g.grade .. " Lv." .. (profile.gearSlotLevels[g.slot] or 1),
				equipped,
				false,
				function()
					d.gearUids[g.slot] = if equipped then nil else g.uid
				end
			)
		end
	else
		for _, pet in profile.ownedPets do
			local pos = table.find(d.petUids, pet.uid)
			card(
				Meta.PetById[pet.petId].name,
				"Lv." .. pet.level .. "  " .. pet.stars .. "★",
				pos ~= nil,
				false,
				function()
					if pos then
						table.remove(d.petUids, pos)
					elseif #d.petUids < 3 then
						table.insert(d.petUids, pet.uid)
					else
						msg = "Remove a pet first"
					end
				end
			)
		end
	end
	if n == 0 then
		label(parent, "No " .. string.lower(tab) .. " available", 0, top, 360, 64, 14, C.Muted)
	end
	list.CanvasSize = UDim2.fromOffset(0, math.ceil(n / 3) * 61 + 5)
	list.CanvasPosition = Vector2.new(0, scroll)
end

function Screen.Close()
	if root then
		root:Destroy()
		root = nil
	end
	pending = false
	drafts = {}
end

draw = function()
	local f = root
	if not f then
		return
	end
	f:ClearAllChildren()
	local d = drafts[index]
	local p = table.clone(state.profile)
	p.activePresetIndex = index
	p.presets = table.clone(p.presets)
	p.presets[index] = d
	local compact = tab == "Pet" or tab == "Supplies"
	local y = if compact then 371 else 307
	box(f, 0, 0, 360, 64, C.Card)
	box(f, 93, 0, 174, 27, C.Purple)
	label(f, "BEST ROUND  " .. p.bestRound .. "/12", 93, 2, 174, 24, 14, C.Gold)
	label(f, "EN " .. p.energy .. "/" .. state.maxEnergy, 270, 2, 88, 24, 12, C.Green)
	label(f, "STAGE PREP", 0, 2, 93, 24, 12, C.Cyan)
	label(f, "1  " .. Chapter.ChapterName, 6, 29, 222, 32, 18, C.Text)
	button(f, "◆ R9", 234, 31, 55, 26, "SuccessGreen", function()
		round = 9
		msg = "Survive for 30 seconds"
		draw()
	end)
	button(f, "☠ R12", 295, 31, 58, 26, "DangerRed", function()
		round = 12
		msg = "Final boss • Sudden death"
		draw()
	end)
	stage(f, d, Stats.computeMetaStats(p).cp, compact)
	if compact then
		pack(f, d, Loadout.build(p))
	end
	local used, max = Prep.used(d.supplies), Prep.limit(p, d.heroId)
	label(f, "Supply Ability  " .. used .. "/" .. max, 4, y, 151, 26, 12, C.Gold)
	local width = math.floor(193 / max)
	for i = 1, max do
		box(f, 159 + (i - 1) * width, y + 7, width - 2, 12, if i <= used then C.Green else C.Line)
	end
	for i, name in { "Hero", "Gear", "Pet", "Supplies" } do
		button(
			f,
			string.upper(name),
			6 + (i - 1) * 88,
			y + 29,
			84,
			33,
			if tab == name then "TabActive" else "TabIdle",
			function()
				tab = name
				scroll = 0
				msg = ""
				draw()
			end,
			13
		)
	end
	if tab == "Supplies" then
		supplies(f, d)
	else
		inventory(f, d, y + 65)
	end
	local practice = p.energy < Stats.CHAPTER_COST
	local blocked = if state.readOnly
		then "Read-only profile"
		elseif state.activeRunRecovery then "Resolve unfinished run first"
		elseif state.killSwitch and state.killSwitch.matchmakingDisabled then "Matchmaking offline"
		else nil
	local hint = if pending
		then "Starting adventure..."
		elseif blocked then blocked
		elseif msg ~= "" then msg
		elseif practice then "Practice • No rewards"
		else "Tap to equip • Changes saved on start"
	label(f, hint, 6, 565, 348, 21, 11, C.Text)
	button(f, "← Back", 7, 589, 73, 43, "SecondaryStone", Screen.Close, 14)
	button(
		f,
		if pending then "..." elseif practice then "PRACTICE  0 EN" else "START  ⚡5",
		87,
		587,
		165,
		46,
		if blocked then "SecondaryStone" else "PrimaryGold",
		function()
			if blocked then
				return
			end
			local valid, err = Prep.validate(state.profile, d)
			if not valid then
				msg = err or "Check loadout"
				draw()
				return
			end
			pending = true
			submitId += 1
			local request = submitId
			draw()
			emit("ConfirmStage", d)
			task.delay(10, function()
				if request == submitId and root == f and pending and not state.departing then
					pending = false
					msg = "No response • Please retry"
					draw()
				end
			end)
		end,
		17
	)
	button(f, index .. " Preset ▸", 259, 589, 94, 43, "AccentPurple", function()
		index = 3 - index
		scroll = 0
		msg = ""
		draw()
	end, 13)
end
function Screen.Sync(nextState: any)
	if not root then
		return
	end
	state = nextState
	if state.activeRunRecovery or (pending and string.sub(state.notice or "", 1, 4) == "Mock") then
		Screen.Close()
		return
	end
	if state.notice and not state.departing then
		pending = false
		msg = state.notice
	end
	draw()
end
function Screen.Open(parent: Frame, initial: any, send: (string, any) -> ())
	Screen.Close()
	state = initial
	emit = send
	index = state.profile.activePresetIndex
	drafts = { Prep.draft(state.profile, 1), Prep.draft(state.profile, 2) }
	tab = "Hero"
	round = math.clamp(state.profile.bestRound + 1, 1, 12)
	scroll = 0
	msg = ""
	local f = box(parent, 0, 0, 360, 640, C.BgDeep, 100)
	f.Name = "StagePrep"
	f.Active = true
	root = f
	draw()
end
return Screen
