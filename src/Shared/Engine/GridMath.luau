--!strict
-- Pure-Luau deterministic grid math for Overgeared Hero (Roblox) v3.5.
-- Zero Roblox API dependency so it runs identically in Studio and headless Lune.

local Constants = require("../Constants")
local BackpackTiers = require("../Configs/BackpackTiers")
local ItemSchema = require("../Types/ItemSchema")

type CellOffset = ItemSchema.CellOffset
type Rotation = ItemSchema.Rotation
type CellState = ItemSchema.CellState
type BackpackTierId = ItemSchema.BackpackTierId

export type CellCheckResult = {
	col: number,
	row: number,
	valid: boolean,
	reason: "Unlocked" | "Locked_BackpackTier" | "OutOfBounds" | "Occupied",
}

local GridMath = {}

function GridMath.toRowMajorIndex(col: number, row: number, maxCols: number?): number
	local cols = maxCols or Constants.GRID_MAX_COLS
	return (row - 1) * cols + col
end

function GridMath.fromRowMajorIndex(index: number, maxCols: number?): (number, number)
	local cols = maxCols or Constants.GRID_MAX_COLS
	local zeroBased = index - 1
	local row = math.floor(zeroBased / cols) + 1
	local col = (zeroBased % cols) + 1
	return col, row
end

function GridMath.normalizeRotation(rotation: number): Rotation
	local normalized = rotation % 360
	if normalized == 90 then
		return 90
	elseif normalized == 180 then
		return 180
	elseif normalized == 270 then
		return 270
	end
	return 0
end

function GridMath.nextRotation(rotation: Rotation): Rotation
	return GridMath.normalizeRotation(rotation + 90)
end

-- Clockwise rotation in screen (col, row) space, normalized so min(col)=0 and min(row)=0.
function GridMath.rotateOffsets(offsets: { CellOffset }, rotation: Rotation): { CellOffset }
	local rot = GridMath.normalizeRotation(rotation)
	local rotated: { CellOffset } = table.create(#offsets)
	local minCol = math.huge
	local minRow = math.huge

	for i = 1, #offsets do
		local c = offsets[i].col
		local r = offsets[i].row
		local nc: number
		local nr: number
		if rot == 0 then
			nc, nr = c, r
		elseif rot == 90 then
			nc, nr = -r, c
		elseif rot == 180 then
			nc, nr = -c, -r
		else
			nc, nr = r, -c
		end

		if nc < minCol then
			minCol = nc
		end
		if nr < minRow then
			minRow = nr
		end
		rotated[i] = { col = nc, row = nr }
	end

	for i = 1, #rotated do
		rotated[i].col -= minCol
		rotated[i].row -= minRow
	end

	return rotated
end

function GridMath.getBoundingSize(offsets: { CellOffset }): (number, number)
	if #offsets == 0 then
		return 0, 0
	end
	local minCol = math.huge
	local maxCol = -math.huge
	local minRow = math.huge
	local maxRow = -math.huge

	for i = 1, #offsets do
		local c = offsets[i].col
		local r = offsets[i].row
		if c < minCol then
			minCol = c
		end
		if c > maxCol then
			maxCol = c
		end
		if r < minRow then
			minRow = r
		end
		if r > maxRow then
			maxRow = r
		end
	end

	return (maxCol - minCol) + 1, (maxRow - minRow) + 1
end

function GridMath.getCellState(tierId: BackpackTierId, col: number, row: number): CellState
	if col < 1 or col > Constants.GRID_MAX_COLS or row < 1 or row > Constants.GRID_MAX_ROWS then
		return "OutOfBounds"
	end
	if BackpackTiers.isCellUnlocked(tierId, col, row) then
		return "Unlocked"
	end
	return "Locked_BackpackTier"
end

function GridMath.getOccupiedCells(
	offsets: { CellOffset },
	rotation: Rotation,
	anchorCol: number,
	anchorRow: number
): { CellOffset }
	local rotated = GridMath.rotateOffsets(offsets, rotation)
	local cells: { CellOffset } = table.create(#rotated)
	for i = 1, #rotated do
		cells[i] = {
			col = anchorCol + rotated[i].col,
			row = anchorRow + rotated[i].row,
		}
	end
	return cells
end

-- Returns overall validity and per-cell check array (used directly by GhostCellPool).
function GridMath.canPlaceItem(
	occupancy: { [number]: string },
	tierId: BackpackTierId,
	offsets: { CellOffset },
	rotation: Rotation,
	anchorCol: number,
	anchorRow: number,
	ignoreUid: string?
): (boolean, { CellCheckResult })
	local occupiedCells = GridMath.getOccupiedCells(offsets, rotation, anchorCol, anchorRow)
	local results: { CellCheckResult } = table.create(#occupiedCells)
	local allValid = true

	for i = 1, #occupiedCells do
		local c = occupiedCells[i].col
		local r = occupiedCells[i].row
		local state = GridMath.getCellState(tierId, c, r)

		if state == "OutOfBounds" then
			allValid = false
			results[i] = { col = c, row = r, valid = false, reason = "OutOfBounds" }
		elseif state == "Locked_BackpackTier" then
			allValid = false
			results[i] = { col = c, row = r, valid = false, reason = "Locked_BackpackTier" }
		else
			local idx = GridMath.toRowMajorIndex(c, r)
			local existingUid = occupancy[idx]
			if existingUid ~= nil and existingUid ~= ignoreUid then
				allValid = false
				results[i] = { col = c, row = r, valid = false, reason = "Occupied" }
			else
				results[i] = { col = c, row = r, valid = true, reason = "Unlocked" }
			end
		end
	end

	return allValid, results
end

-- Rotates a socket/point rigidly with its item footprint so normalized anchor stays at (0, 0).
function GridMath.rotatePointWithFootprint(footprint: { CellOffset }, point: CellOffset, rotation: Rotation): CellOffset
	local rot = GridMath.normalizeRotation(rotation)
	local minCol = math.huge
	local minRow = math.huge

	for i = 1, #footprint do
		local c = footprint[i].col
		local r = footprint[i].row
		local nc: number
		local nr: number
		if rot == 0 then
			nc, nr = c, r
		elseif rot == 90 then
			nc, nr = -r, c
		elseif rot == 180 then
			nc, nr = -c, -r
		else
			nc, nr = r, -c
		end
		if nc < minCol then
			minCol = nc
		end
		if nr < minRow then
			minRow = nr
		end
	end

	local pc = point.col
	local pr = point.row
	local npc: number
	local npr: number
	if rot == 0 then
		npc, npr = pc, pr
	elseif rot == 90 then
		npc, npr = -pr, pc
	elseif rot == 180 then
		npc, npr = -pc, -pr
	else
		npc, npr = pr, -pc
	end

	return {
		col = npc - minCol,
		row = npr - minRow,
	}
end

-- Validates placement inside the 2x6 Holding Tray.
function GridMath.canPlaceInTray(
	trayOccupancy: { [number]: string },
	offsets: { CellOffset },
	rotation: Rotation,
	anchorCol: number,
	anchorRow: number,
	ignoreUid: string?
): (boolean, { CellCheckResult })
	local cols = Constants.HOLDING_TRAY_COLS
	local rows = Constants.HOLDING_TRAY_ROWS
	local occupiedCells = GridMath.getOccupiedCells(offsets, rotation, anchorCol, anchorRow)
	local results: { CellCheckResult } = table.create(#occupiedCells)
	local allValid = true

	for i = 1, #occupiedCells do
		local c = occupiedCells[i].col
		local r = occupiedCells[i].row
		if c < 1 or c > cols or r < 1 or r > rows then
			allValid = false
			results[i] = { col = c, row = r, valid = false, reason = "OutOfBounds" }
		else
			local idx = GridMath.toRowMajorIndex(c, r, cols)
			local existingUid = trayOccupancy[idx]
			if existingUid ~= nil and existingUid ~= ignoreUid then
				allValid = false
				results[i] = { col = c, row = r, valid = false, reason = "Occupied" }
			else
				results[i] = { col = c, row = r, valid = true, reason = "Unlocked" }
			end
		end
	end

	return allValid, results
end

-- 4-way orthogonal adjacency ONLY (no diagonals), ordered Up -> Right -> Down -> Left.
function GridMath.getOrthogonalNeighbors(col: number, row: number, maxCols: number?, maxRows: number?): { CellOffset }
	local cols = maxCols or Constants.GRID_MAX_COLS
	local rows = maxRows or Constants.GRID_MAX_ROWS
	local dirs = Constants.ORTHOGONAL_DIRS
	local neighbors: { CellOffset } = {}

	for i = 1, #dirs do
		local nc = col + dirs[i].col
		local nr = row + dirs[i].row
		if nc >= 1 and nc <= cols and nr >= 1 and nr <= rows then
			table.insert(neighbors, { col = nc, row = nr })
		end
	end

	return neighbors
end

return table.freeze(GridMath)
