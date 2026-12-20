--!strict
-- Pure-Luau Explicit Deferred Orthogonal Merge Engine (v3.5).
-- 4-way orthogonal adjacency ONLY (no diagonals), Explicit Pair Locking,
-- anti-arbitrage actualPaidPrice sum, and safe Free-Form Side Storage overflow.

local Constants = require("../Constants")
local ItemSchema = require("../Types/ItemSchema")
local RecipeCatalog = require("../Configs/RecipeCatalog")
local GridMath = require("./GridMath")

type ItemConfig = ItemSchema.ItemConfig
type ItemInstance = ItemSchema.ItemInstance
type BackpackTierId = ItemSchema.BackpackTierId

export type LockedMergePair = {
	recipeId: string,
	resultId: string,
	uidA: string,
	uidB: string,
	anchorCol: number,
	anchorRow: number,
}

export type ShopSlotLite = {
	index: number,
	configId: string?,
}

export type PreviewLink = {
	sourceUid: string,
	partnerUid: string?,
	shopSlotIndex: number?,
	recipeId: string,
	resultId: string,
}

export type MergeExecutionResult = {
	items: { ItemInstance },
	mergedCount: number,
	createdUids: { string },
}

local MergeEngine = {}

function MergeEngine.areOrthogonallyAdjacent(
	itemA: ItemInstance,
	cfgA: ItemConfig,
	itemB: ItemInstance,
	cfgB: ItemConfig
): boolean
	if
		itemA.isPermanentGear
		or itemB.isPermanentGear
		or itemA.inHoldingTray
		or itemB.inHoldingTray
		or itemA.uid == itemB.uid
	then
		return false
	end
	local cellsA = GridMath.getOccupiedCells(cfgA.footprint, itemA.rotation, itemA.gridCol, itemA.gridRow)
	local cellsB = GridMath.getOccupiedCells(cfgB.footprint, itemB.rotation, itemB.gridCol, itemB.gridRow)

	for i = 1, #cellsA do
		local ca = cellsA[i]
		for j = 1, #cellsB do
			local cb = cellsB[j]
			if math.abs(ca.col - cb.col) + math.abs(ca.row - cb.row) == 1 then
				return true
			end
		end
	end
	return false
end

-- Finds strictly locked 1-to-1 orthogonal merge pairs (lastPlacedUid gets priority, then Row-Major).
function MergeEngine.findLockedPairs(
	items: { ItemInstance },
	configs: { [string]: ItemConfig },
	lastPlacedUid: string?
): { LockedMergePair }
	local placed: { ItemInstance } = {}
	local occupancy: { [number]: string } = {}
	local itemByUid: { [string]: ItemInstance } = {}

	for i = 1, #items do
		local item = items[i]
		local cfg = configs[item.configId]
		if not item.isPermanentGear and not item.inHoldingTray and cfg ~= nil then
			table.insert(placed, item)
			itemByUid[item.uid] = item
			local cells = GridMath.getOccupiedCells(cfg.footprint, item.rotation, item.gridCol, item.gridRow)
			for c = 1, #cells do
				local cell = cells[c]
				if
					cell.col >= 1
					and cell.col <= Constants.GRID_MAX_COLS
					and cell.row >= 1
					and cell.row <= Constants.GRID_MAX_ROWS
				then
					occupancy[GridMath.toRowMajorIndex(cell.col, cell.row)] = item.uid
				end
			end
		end
	end

	-- Priority: lastPlacedUid first, then deterministic Row-Major (1..48), tie-break by uid.
	table.sort(placed, function(a: ItemInstance, b: ItemInstance): boolean
		if lastPlacedUid ~= nil then
			if a.uid == lastPlacedUid and b.uid ~= lastPlacedUid then
				return true
			end
			if b.uid == lastPlacedUid and a.uid ~= lastPlacedUid then
				return false
			end
		end
		local idxA = GridMath.toRowMajorIndex(a.gridCol, a.gridRow)
		local idxB = GridMath.toRowMajorIndex(b.gridCol, b.gridRow)
		if idxA ~= idxB then
			return idxA < idxB
		end
		return a.uid < b.uid
	end)

	local claimed: { [string]: boolean } = {}
	local pairsOut: { LockedMergePair } = {}
	local dirs = Constants.ORTHOGONAL_DIRS -- Up -> Right -> Down -> Left

	for i = 1, #placed do
		local itemA = placed[i]
		if not claimed[itemA.uid] then
			local cfgA = configs[itemA.configId]
			local cellsA = GridMath.getOccupiedCells(cfgA.footprint, itemA.rotation, itemA.gridCol, itemA.gridRow)
			local matched = false

			for c = 1, #cellsA do
				if matched then
					break
				end
				local ca = cellsA[c]
				for d = 1, #dirs do
					local nc = ca.col + dirs[d].col
					local nr = ca.row + dirs[d].row
					if nc >= 1 and nc <= Constants.GRID_MAX_COLS and nr >= 1 and nr <= Constants.GRID_MAX_ROWS then
						local neighborUid = occupancy[GridMath.toRowMajorIndex(nc, nr)]
						if neighborUid ~= nil and neighborUid ~= itemA.uid and not claimed[neighborUid] then
							local itemB = itemByUid[neighborUid]
							local recipe = RecipeCatalog.findMatchingRecipe(itemA.configId, itemB.configId)
							if recipe ~= nil and configs[recipe.resultId] ~= nil then
								claimed[itemA.uid] = true
								claimed[itemB.uid] = true
								table.insert(pairsOut, {
									recipeId = recipe.id,
									resultId = recipe.resultId,
									uidA = itemA.uid,
									uidB = itemB.uid,
									anchorCol = itemA.gridCol,
									anchorRow = itemA.gridRow,
								})
								matched = true
								break
							end
						end
					end
				end
			end
		end
	end

	return pairsOut
end

-- Finds compatible recipe partners on the board/storage and inside the 4-slot shop for Cyan Preview Links.
function MergeEngine.findPreviewLinks(
	selectedConfigId: string,
	selectedUid: string,
	items: { ItemInstance },
	shopSlots: { ShopSlotLite }?,
	_configs: { [string]: ItemConfig }
): { PreviewLink }
	local links: { PreviewLink } = {}

	for i = 1, #items do
		local other = items[i]
		if other.uid ~= selectedUid then
			local recipe = RecipeCatalog.findMatchingRecipe(selectedConfigId, other.configId)
			if recipe ~= nil then
				table.insert(links, {
					sourceUid = selectedUid,
					partnerUid = other.uid,
					recipeId = recipe.id,
					resultId = recipe.resultId,
				})
			end
		end
	end

	if shopSlots ~= nil then
		for s = 1, #shopSlots do
			local slot = shopSlots[s]
			if slot.configId ~= nil then
				local recipe = RecipeCatalog.findMatchingRecipe(selectedConfigId, slot.configId)
				if recipe ~= nil then
					table.insert(links, {
						sourceUid = selectedUid,
						shopSlotIndex = slot.index,
						recipeId = recipe.id,
						resultId = recipe.resultId,
					})
				end
			end
		end
	end

	return links
end

local function buildOccupancy(
	items: { ItemInstance },
	configs: { [string]: ItemConfig },
	tierId: BackpackTierId
): { [number]: string }
	local occ: { [number]: string } = {}
	for i = 1, #items do
		local item = items[i]
		if not item.inHoldingTray then
			local cfg = configs[item.configId]
			if cfg ~= nil then
				local cells = GridMath.getOccupiedCells(cfg.footprint, item.rotation, item.gridCol, item.gridRow)
				for c = 1, #cells do
					local cell = cells[c]
					if GridMath.getCellState(tierId, cell.col, cell.row) == "Unlocked" then
						occ[GridMath.toRowMajorIndex(cell.col, cell.row)] = item.uid
					end
				end
			end
		end
	end
	return occ
end

-- Executes locked merges (post-battle Deferred OR Mimic Instant Merge).
-- Never deletes items: falls back to Free-Form Side Storage if grid cannot fit result footprint.
function MergeEngine.executeMerges(
	items: { ItemInstance },
	lockedPairs: { LockedMergePair },
	configs: { [string]: ItemConfig },
	tierId: BackpackTierId,
	nextUidFn: () -> string
): MergeExecutionResult
	if #lockedPairs == 0 then
		return {
			items = items,
			mergedCount = 0,
			createdUids = {},
		}
	end

	local consumed: { [string]: boolean } = {}
	local itemByUid: { [string]: ItemInstance } = {}
	for i = 1, #items do
		itemByUid[items[i].uid] = items[i]
	end
	for p = 1, #lockedPairs do
		consumed[lockedPairs[p].uidA] = true
		consumed[lockedPairs[p].uidB] = true
	end

	local remaining: { ItemInstance } = {}
	for i = 1, #items do
		if not consumed[items[i].uid] then
			table.insert(remaining, items[i])
		end
	end

	local occ = buildOccupancy(remaining, configs, tierId)
	local createdUids: { string } = {}
	local mergedCount = 0
	local storageStaggerY = 12
	local rotations = { 0, 90, 180, 270 }

	for p = 1, #lockedPairs do
		local pair = lockedPairs[p]
		local itemA = itemByUid[pair.uidA]
		local itemB = itemByUid[pair.uidB]
		local resCfg = configs[pair.resultId]

		if itemA ~= nil and itemB ~= nil and resCfg ~= nil then
			local newUid = nextUidFn()
			local paidSum = itemA.actualPaidPrice + itemB.actualPaidPrice

			local placedCol = 0
			local placedRow = 0
			local placedRot = 0
			local placedInStorage = false

			-- 1. Try anchor cell across 4 rotations
			local found = false
			for rIdx = 1, #rotations do
				local rot = rotations[rIdx]
				if GridMath.canPlaceItem(occ, tierId, resCfg.footprint, rot, pair.anchorCol, pair.anchorRow, nil) then
					placedCol = pair.anchorCol
					placedRow = pair.anchorRow
					placedRot = rot
					found = true
					break
				end
			end

			-- 2. Try any unlocked grid cell across 4 rotations
			if not found then
				for row = 1, Constants.GRID_MAX_ROWS do
					if found then
						break
					end
					for col = 1, Constants.GRID_MAX_COLS do
						if found then
							break
						end
						for rIdx = 1, #rotations do
							local rot = rotations[rIdx]
							if GridMath.canPlaceItem(occ, tierId, resCfg.footprint, rot, col, row, nil) then
								placedCol = col
								placedRow = row
								placedRot = rot
								found = true
								break
							end
						end
					end
				end
			end

			-- 3. Overflow fallback -> Free-Form Side Storage (never delete!)
			local storageX: number? = nil
			local storageY: number? = nil
			if found then
				local cells = GridMath.getOccupiedCells(resCfg.footprint, placedRot, placedCol, placedRow)
				for c = 1, #cells do
					occ[GridMath.toRowMajorIndex(cells[c].col, cells[c].row)] = newUid
				end
			else
				placedInStorage = true
				storageX = 8
				storageY = storageStaggerY
				storageStaggerY = (storageStaggerY + 28) % 120
			end

			table.insert(remaining, {
				uid = newUid,
				configId = pair.resultId,
				gridCol = placedCol,
				gridRow = placedRow,
				rotation = placedRot,
				actualPaidPrice = paidSum,
				isPermanentGear = false,
				inHoldingTray = placedInStorage,
				storageX = storageX,
				storageY = storageY,
			})
			table.insert(createdUids, newUid)
			mergedCount += 1
		end
	end

	return {
		items = remaining,
		mergedCount = mergedCount,
		createdUids = createdUids,
	}
end

return table.freeze(MergeEngine)
