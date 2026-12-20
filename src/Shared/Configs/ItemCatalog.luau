--!strict
local Schema = require("../Types/ItemSchema")
local items = require("./DeckItems")
local ById: { [string]: Schema.ItemConfig } = {}
local Order: { string } = {}
local pools: { [string]: { [string]: { string } } } = {}
for _, class in { "Neutral", "Warrior", "Ranger", "Wizard" } do
	pools[class] = { Common = {}, Uncommon = {}, Rare = {} }
end
for _, cfg in items do
	assert(not ById[cfg.id], "Duplicate item " .. cfg.id)
	ById[cfg.id] = cfg
	table.insert(Order, cfg.id)
	if cfg.tier == "Base" then
		table.insert(pools[cfg.heroClass][cfg.rarity], cfg.id)
	end
end
local ItemCatalog = { ById = table.freeze(ById), Order = table.freeze(Order) }
function ItemCatalog.get(id: string): Schema.ItemConfig
	return assert(ById[id], "Unknown item " .. id)
end

-- The class draw is independent of rarity. Only Base items are sold.
function ItemCatalog.pick(class: string, rarity: string, classRoll: number, indexRoll: number): string
	local group = pools[if classRoll < 60 then class else "Neutral"]
	local pool = group[rarity] or group.Common
	return pool[1 + indexRoll % #pool]
end

function ItemCatalog.allowed(class: string, id: string): boolean
	local cfg = ById[id]
	return cfg ~= nil and cfg.tier == "Base" and (cfg.heroClass == "Neutral" or cfg.heroClass == class)
end
return table.freeze(ItemCatalog)
