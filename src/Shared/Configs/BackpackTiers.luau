--!strict
-- Pure-Luau backpack tier definitions (8x6 base grid).
-- Nested masks preserve all cells from legacy Rare saves.

local ItemSchema = require("../Types/ItemSchema")
local Constants = require("../Constants")

type BackpackTierId = ItemSchema.BackpackTierId

export type BackpackTierDef = {
	id: BackpackTierId,
	unlockedCount: number,
	unlockCostLabel: string,
	-- Indexed by rowMajorIndex (1..48); true means unlocked
	mask: { [number]: boolean },
}

local COLS = Constants.GRID_MAX_COLS
local ROWS = Constants.GRID_MAX_ROWS

local function buildMask(predicate: (col: number, row: number) -> boolean): ({ [number]: boolean }, number)
	local mask: { [number]: boolean } = {}
	local count = 0
	for row = 1, ROWS do
		for col = 1, COLS do
			local idx = (row - 1) * COLS + col
			local unlocked = predicate(col, row)
			mask[idx] = unlocked
			if unlocked then
				count += 1
			end
		end
	end
	return table.freeze(mask), count
end

-- Base (24 cells): rows 2..5, cols 2..7 (4x6 centered)
local baseMask, baseCount = buildMask(function(col, row)
	return row >= 2 and row <= 5 and col >= 2 and col <= 7
end)

-- Keep the old four full rows, then add two centered slots above and below.
local rareMask, rareCount = buildMask(function(col, row)
	return (row >= 2 and row <= 5) or col == 4 or col == 5
end)

-- Legendary (48 cells): full 8x6 grid
local legendaryMask, legendaryCount = buildMask(function(_col, _row)
	return true
end)

local TIERS: { [BackpackTierId]: BackpackTierDef } = {
	Base = table.freeze({
		id = "Base" :: BackpackTierId,
		unlockedCount = baseCount,
		unlockCostLabel = "Free",
		mask = baseMask,
	}),
	Rare = table.freeze({
		id = "Rare" :: BackpackTierId,
		unlockedCount = rareCount,
		unlockCostLabel = "1,500 Coins",
		mask = rareMask,
	}),
	Legendary = table.freeze({
		id = "Legendary" :: BackpackTierId,
		unlockedCount = legendaryCount,
		unlockCostLabel = "900 Gems",
		mask = legendaryMask,
	}),
}

local BackpackTiers = {}
-- Only for trusted persisted data. New requests must match the current catalog.
function BackpackTiers.fromSave(value: any): BackpackTierId
	if value == "Epic" or value == "Legendary" then
		return "Legendary"
	end
	return if value == "Rare" then "Rare" else "Base"
end

function BackpackTiers.getTier(tierId: BackpackTierId): BackpackTierDef
	local def = TIERS[tierId]
	assert(def ~= nil, "Unknown BackpackTierId: " .. tostring(tierId))
	return def
end

function BackpackTiers.isCellUnlocked(tierId: BackpackTierId, col: number, row: number): boolean
	if col < 1 or col > COLS or row < 1 or row > ROWS then
		return false
	end
	local idx = (row - 1) * COLS + col
	return BackpackTiers.getTier(tierId).mask[idx] == true
end

function BackpackTiers.getAllTierIds(): { BackpackTierId }
	return { "Base", "Rare", "Legendary" }
end

return table.freeze(BackpackTiers)
