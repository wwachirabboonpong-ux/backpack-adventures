--!strict
-- One deterministic layout for the lobby preview and the authoritative run.
local Items = require("../Configs/ItemCatalog")
local Meta = require("../Configs/MetaCatalog")
local Bags = require("../Configs/BackpackTiers")
local Grid = require("./GridMath")
local Types = require("../Types/ProfileTypes")
local Schema = require("../Types/ItemSchema")
local Prep = {}
Prep.options = table.freeze({
	{ id = "red_flask", cost = 2, stars = 0 },
	{ id = "thorn_fang", cost = 2, stars = 0 },
	{ id = "iron_whetstone", cost = 2, stars = 1 },
	{ id = "frost_arrow", cost = 2, stars = 3 },
	{ id = "iron_dagger", cost = 3, stars = 0 },
	{ id = "quilted_jerkin", cost = 3, stars = 0 },
	{ id = "venom_phial", cost = 3, stars = 5 },
	{ id = "fire_scroll", cost = 3, stars = 7 },
})
function Prep.limit(profile: Types.PlayerProfile, heroId: string): number
	local hero = Meta.HeroById[heroId]
	local owned = profile.ownedHeroes[heroId]
	return if hero and owned then hero.baseSupplyAbility + owned.stars else 0
end
function Prep.used(ids: { string }): number
	local total = 0
	for _, opt in Prep.options do
		if table.find(ids, opt.id) then
			total += opt.cost
		end
	end
	return total
end
function Prep.unlocked(profile: Types.PlayerProfile, heroId: string): string
	return profile.unlockedBackpackTiers[Meta.HeroById[heroId].heroClass] or "Base"
end
local function validIds(ids: any, limit: number): boolean
	if typeof(ids) ~= "table" or #ids > limit then
		return false
	end
	local seen: { [string]: boolean } = {}
	local count = 0
	for i, id in ids do
		if
			typeof(i) ~= "number"
			or i % 1 ~= 0
			or i < 1
			or i > #ids
			or typeof(id) ~= "string"
			or #id > 80
			or seen[id]
		then
			return false
		end
		seen[id] = true
		count += 1
	end
	return count == #ids
end
function Prep.validRequest(arg: any): boolean
	if
		typeof(arg) ~= "table"
		or (arg.presetIndex ~= 1 and arg.presetIndex ~= 2)
		or typeof(arg.heroId) ~= "string"
		or #arg.heroId > 80
		or typeof(arg.tier) ~= "string"
		or not table.find(Bags.getAllTierIds(), arg.tier)
	then
		return false
	end
	if not validIds(arg.petUids, 3) or not validIds(arg.supplies, 8) or typeof(arg.gearUids) ~= "table" then
		return false
	end
	for slot, uid in arg.gearUids do
		if not table.find(Meta.GearSlots, slot) or typeof(uid) ~= "string" or #uid > 80 then
			return false
		end
	end
	return true
end
function Prep.validate(profile: Types.PlayerProfile, arg: any): (Types.LoadoutPreset?, string?)
	if not Prep.validRequest(arg) or not profile.presets[arg.presetIndex] then
		return nil, "Invalid preset"
	end
	local hero = profile.ownedHeroes[arg.heroId]
	if not hero or not Meta.HeroById[arg.heroId] then
		return nil, "Hero not owned"
	end
	local tiers = Bags.getAllTierIds()
	if (table.find(tiers, arg.tier) or 99) > (table.find(tiers, Prep.unlocked(profile, arg.heroId)) or 1) then
		return nil, "Backpack locked"
	end
	local gear: { [string]: string } = {}
	for _, item in profile.gearInventory do
		if arg.gearUids[item.slot] == item.uid then
			gear[item.slot] = item.uid
		end
	end
	for slot, uid in arg.gearUids do
		if gear[slot] ~= uid then
			return nil, "Gear unavailable"
		end
	end
	for _, uid in arg.petUids do
		local found = false
		for _, pet in profile.ownedPets do
			if pet.uid == uid then
				found = true
				break
			end
		end
		if not found then
			return nil, "Pet unavailable"
		end
	end
	for _, id in arg.supplies do
		local found = false
		for _, opt in Prep.options do
			if opt.id == id and hero.stars >= opt.stars then
				found = true
				break
			end
		end
		if not found then
			return nil, "Supply locked"
		end
	end
	if Prep.used(arg.supplies) > Prep.limit(profile, arg.heroId) then
		return nil, "Supply limit reached"
	end
	return {
		heroId = arg.heroId,
		gearUids = gear,
		petUids = table.clone(arg.petUids),
		supplies = table.clone(arg.supplies),
		tier = arg.tier,
	},
		nil
end

function Prep.draft(profile: Types.PlayerProfile, index: number): any
	local preset = profile.presets[index]
	local heroId = preset.heroId
	local draft = {
		presetIndex = index,
		heroId = heroId,
		gearUids = {},
		petUids = {},
		supplies = table.clone(preset.supplies or {}),
		tier = preset.tier or Prep.unlocked(profile, heroId),
	} :: any
	for _, gear in profile.gearInventory do
		if preset.gearUids[gear.slot] == gear.uid then
			draft.gearUids[gear.slot] = gear.uid
		end
	end
	for _, uid in preset.petUids do
		for _, pet in profile.ownedPets do
			if pet.uid == uid then
				table.insert(draft.petUids, uid)
				break
			end
		end
	end
	if not Prep.validate(profile, draft) then
		draft.supplies = {}
		draft.tier = Prep.unlocked(profile, heroId)
	end
	return draft
end

function Prep.pack(kit: Types.RunLoadout?, tier: Schema.BackpackTierId): { Schema.ItemInstance }
	local out: { Schema.ItemInstance } = {}
	local occ: { [number]: string } = {}
	local tray = 0
	local function add(id: string, col: number?, row: number?, storage: boolean?, gear: Types.RunGear?)
		local cfg = Items.get(id)
		local uid = "it_" .. tostring(#out + 1)
		local x, y = col or 0, row or 0
		if not storage and (x == 0 or not Grid.canPlaceItem(occ, tier, cfg.footprint, 0, x, y, nil)) then
			x, y = 0, 0
			for idx = 1, 48 do
				local c, r = Grid.fromRowMajorIndex(idx)
				if Grid.canPlaceItem(occ, tier, cfg.footprint, 0, c, r, nil) then
					x, y = c, r
					break
				end
			end
		end
		local item: Schema.ItemInstance = {
			uid = uid,
			configId = id,
			gridCol = x,
			gridRow = y,
			rotation = 0,
			actualPaidPrice = if gear or not col then 0 else cfg.basePrice,
			isPermanentGear = gear ~= nil,
			activeSkillTier = if gear then gear.tier else nil,
			inHoldingTray = x == 0,
		}
		if x == 0 then
			item.storageX = 4 + (tray % 2) * 25
			item.storageY = 6 + math.floor(tray / 2) * 37
			tray += 1
		else
			for _, cell in Grid.getOccupiedCells(cfg.footprint, 0, x, y) do
				occ[Grid.toRowMajorIndex(cell.col, cell.row)] = uid
			end
		end
		table.insert(out, item)
	end
	local slots: { [string]: Types.RunGear } = {}
	if kit then
		for _, g in kit.gear do
			slots[g.slot] = g
		end
	end
	local hero = if kit then Meta.HeroById[kit.heroId] else nil
	local class = if hero then hero.heroClass else "Warrior"
	if class == "Wizard" then
		add("training_staff", 3, 2, false, slots.Weapon)
		add("quilted_jerkin", 6, 2, false, slots.Shield)
		add("arcane_bolt", 4, 2)
		add("mana_crystal", 2, 2)
		add("fire_scroll", 5, 3)
		add("frost_orb", 0, 0, true)
	elseif class == "Ranger" then
		add("short_bow", 3, 2, false, slots.Weapon)
		add("quilted_jerkin", 6, 2, false, slots.Shield)
		add("leather_quiver", 2, 2)
		add("frost_arrow", 4, 2)
		add("throwing_knife", 5, 3)
		add("venom_phial", 0, 0, true)
	else
		add("training_blade", 3, 2, false, slots.Weapon)
		add("oak_buckler", 2, 2, false, slots.Shield)
		add("iron_whetstone", 3, 4)
		add("heavy_club", 5, 2)
		add("thorn_fang", 5, 4)
		add("soldier_spear", 0, 0, true)
	end
	if kit then
		for _, g in kit.gear do
			if g.slot ~= "Weapon" and g.slot ~= "Shield" then
				add(g.configId, nil, nil, false, g)
			end
		end
		for _, id in kit.supplies or {} do
			add(id)
		end
	end
	return out
end
return table.freeze(Prep)
