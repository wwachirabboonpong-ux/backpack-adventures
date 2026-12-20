--!strict
-- Pure-Luau Centralized Asset Registry (Phase 1-6 Final UI Skin Pipeline).
-- Keep free of Roblox globals so headless Lune tests can require this module.
-- Fill rbxassetid://... strings here after uploading original pixel art assets to Roblox.

export type SpriteEntry = {
	image: string,
	rectOffset: { number }, -- { x, y }
	rectSize: { number }, -- { w, h }
}

local function emptySprite(): SpriteEntry
	return table.freeze({
		image = "",
		rectOffset = table.freeze({ 0, 0 }) :: any,
		rectSize = table.freeze({ 16, 16 }) :: any,
	}) :: any
end

local NINE_SLICE = table.freeze({
	Panel = "",
	PanelSliceCenter = table.freeze({ 6, 6, 18, 18 }),
	ButtonGold = "",
	ButtonStone = "",
	ButtonPurple = "",
	ButtonDanger = "",
	ButtonSliceCenter = table.freeze({ 6, 6, 18, 18 }),
})

local ITEMS: { [string]: SpriteEntry } = {}
for _, id in require("./ItemCatalog").Order do
	ITEMS[id] = emptySprite()
end
table.freeze(ITEMS)

local BACKPACKS = table.freeze({
	Base = "",
	Rare = "",
	Epic = "",
	Legendary = "",
})

local ICONS = table.freeze({
	Energy = "",
	Gems = "",
	Coins = "",
	Heart = "",
	PetEnergy = "",
	Lock = "",
	HolyFire = "",
})

local AUDIO = table.freeze({
	ui_pick = "",
	ui_drop_ok = "",
	ui_drop_err = "",
	ui_rotate = "",
	ui_socket_link = "",
	ui_merge_done = "",
	ui_buy = "",
	ui_sell = "",
	ui_reroll = "",
	atk_slash = "",
	atk_blunt = "",
	atk_bow = "",
	atk_magic = "",
	hit_crit = "",
	hit_block = "",
	hit_dodge = "",
	fx_poison = "",
	fx_burn = "",
	fx_freeze = "",
	fx_heal = "",
	fx_berserk = "",
	bgm_lobby = "",
	bgm_prep = "",
	bgm_battle = "",
	bgm_boss = "",
})

local AssetRegistry = {
	NineSlice = NINE_SLICE,
	Items = ITEMS,
	Backpacks = BACKPACKS,
	Icons = ICONS,
	Audio = AUDIO,
}

function AssetRegistry.collectPreloadIds(): { string }
	local seen: { [string]: boolean } = {}
	local out: { string } = {}

	local function push(id: any)
		if typeof(id) == "string" and id ~= "" and not seen[id] then
			seen[id] = true
			table.insert(out, id)
		end
	end

	push(NINE_SLICE.Panel)
	push(NINE_SLICE.ButtonGold)
	push(NINE_SLICE.ButtonStone)
	push(NINE_SLICE.ButtonPurple)
	push(NINE_SLICE.ButtonDanger)

	for _, entry in ITEMS do
		push(entry.image)
	end
	for _, id in BACKPACKS do
		push(id)
	end
	for _, id in ICONS do
		push(id)
	end
	for _, id in AUDIO do
		push(id)
	end

	return out
end

return table.freeze(AssetRegistry)
