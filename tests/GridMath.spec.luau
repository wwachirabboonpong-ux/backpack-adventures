--!strict
-- Headless unit test for BackpackTiers and GridMath (run via: lune run tests/GridMath.spec.luau
-- or require inside Roblox Studio command bar).

local function loadShared()
	if typeof(game) == "Instance" then
		local ReplicatedStorage = game:GetService("ReplicatedStorage")
		local Shared = ReplicatedStorage:WaitForChild("Shared")
		return {
			Constants = require(Shared.Constants),
			BackpackTiers = require(Shared.Configs.BackpackTiers),
			GridMath = require(Shared.Engine.GridMath),
		}
	end
	return {
		Constants = require("../src/Shared/Constants"),
		BackpackTiers = require("../src/Shared/Configs/BackpackTiers"),
		GridMath = require("../src/Shared/Engine/GridMath"),
	}
end

local Shared = loadShared()
local Constants = Shared.Constants
local BackpackTiers = Shared.BackpackTiers
local GridMath = Shared.GridMath

local passed = 0
local function check(condition: boolean, message: string)
	assert(condition, "FAIL: " .. message)
	passed += 1
end

local function offsetKeySet(offsets: { { col: number, row: number } }): { [string]: boolean }
	local set: { [string]: boolean } = {}
	for i = 1, #offsets do
		local key = tostring(offsets[i].col) .. "," .. tostring(offsets[i].row)
		set[key] = true
	end
	return set
end

local function setsEqual(a: { [string]: boolean }, b: { [string]: boolean }): boolean
	for k, v in a do
		if b[k] ~= v then
			return false
		end
	end
	for k, v in b do
		if a[k] ~= v then
			return false
		end
	end
	return true
end

-- 1. BackpackTiers exact counts & strict supersets
check(BackpackTiers.getTier("Base").unlockedCount == 24, "Base must have 24 cells")
check(BackpackTiers.getTier("Rare").unlockedCount == 36, "Rare must have 36 cells")
check(BackpackTiers.fromSave("Epic") == "Legendary", "Preserve all 38 legacy cells")
check(BackpackTiers.getTier("Legendary").unlockedCount == 48, "Legendary must have 48 cells")

local tierOrder = BackpackTiers.getAllTierIds()
check(#tierOrder == 3, "three bag tiers")
for t = 1, #tierOrder - 1 do
	local smaller = BackpackTiers.getTier(tierOrder[t] :: any)
	local larger = BackpackTiers.getTier(tierOrder[t + 1] :: any)
	for idx = 1, Constants.GRID_MAX_CELLS do
		if smaller.mask[idx] then
			check(
				larger.mask[idx] == true,
				tierOrder[t] .. " must be subset of " .. tierOrder[t + 1] .. " at idx " .. tostring(idx)
			)
		end
	end
end

-- Existing saves must keep their original coordinates, including outer columns.
for i = 1, 48 do
	local col, row = GridMath.fromRowMajorIndex(i)
	local wide = row >= 2 and row <= 5
	local rare = BackpackTiers.getTier("Rare")
	check(rare.mask[i] == (wide or col == 4 or col == 5), "36-slot silhouette at " .. i)
	if wide or (row == 1 and col >= 2 and col <= 7) then
		check(BackpackTiers.getTier(BackpackTiers.fromSave("Epic")).mask[i], "retired Epic cell " .. i)
	end
end

-- 2. Rotation normalization on L-shape and 1x3 bar
local lShape = {
	{ col = 0, row = 0 },
	{ col = 0, row = 1 },
	{ col = 0, row = 2 },
	{ col = 1, row = 2 },
}
local rotations = { 0, 90, 180, 270 }
for i = 1, #rotations do
	local rot = GridMath.rotateOffsets(lShape, rotations[i])
	local minCol = math.huge
	local minRow = math.huge
	for j = 1, #rot do
		if rot[j].col < minCol then
			minCol = rot[j].col
		end
		if rot[j].row < minRow then
			minRow = rot[j].row
		end
	end
	check(minCol == 0 and minRow == 0, "L-shape rot " .. tostring(rotations[i]) .. " must normalize to (0,0)")
end

local rotated4 = lShape
for _ = 1, 4 do
	rotated4 = GridMath.rotateOffsets(rotated4, 90)
end
check(setsEqual(offsetKeySet(lShape), offsetKeySet(rotated4)), "4x90 deg rotation must return original L-shape")

local bar1x3 = {
	{ col = 0, row = 0 },
	{ col = 0, row = 1 },
	{ col = 0, row = 2 },
}
local bw0, bh0 = GridMath.getBoundingSize(GridMath.rotateOffsets(bar1x3, 0))
local bw90, bh90 = GridMath.getBoundingSize(GridMath.rotateOffsets(bar1x3, 90))
check(bw0 == 1 and bh0 == 3, "1x3 bar at 0 deg must be 1x3")
check(bw90 == 3 and bh90 == 1, "1x3 bar at 90 deg must be 3x1")

-- 3. Placement validation (Unlocked, Locked_BackpackTier, OutOfBounds, Occupied, ignoreUid)
local occupancy: { [number]: string } = {}
occupancy[GridMath.toRowMajorIndex(3, 3)] = "sword_1"

local okUnlocked, resUnlocked = GridMath.canPlaceItem(occupancy, "Base", { { col = 0, row = 0 } }, 0, 2, 2, nil)
check(okUnlocked and resUnlocked[1].valid, "Base (2,2) must be valid")

local okLocked, resLocked = GridMath.canPlaceItem(occupancy, "Base", { { col = 0, row = 0 } }, 0, 1, 1, nil)
check(not okLocked and resLocked[1].reason == "Locked_BackpackTier", "Base (1,1) must be Locked_BackpackTier")

local okOob, resOob = GridMath.canPlaceItem(occupancy, "Legendary", { { col = 0, row = 0 } }, 0, 9, 1, nil)
check(not okOob and resOob[1].reason == "OutOfBounds", "(9,1) must be OutOfBounds")

local okOcc, resOcc = GridMath.canPlaceItem(occupancy, "Base", { { col = 0, row = 0 } }, 0, 3, 3, nil)
check(not okOcc and resOcc[1].reason == "Occupied", "(3,3) must be Occupied")

local okSelf, resSelf = GridMath.canPlaceItem(occupancy, "Base", { { col = 0, row = 0 } }, 0, 3, 3, "sword_1")
check(okSelf and resSelf[1].valid, "(3,3) must allow self-move with ignoreUid")

-- 4. Row-Major roundtrip
local rcCol, rcRow = GridMath.fromRowMajorIndex(GridMath.toRowMajorIndex(7, 5))
check(rcCol == 7 and rcRow == 5, "Row-Major index roundtrip must preserve (7,5)")

-- 5. Orthogonal 4-way neighbors only (no diagonals)
local centerNeighbors = GridMath.getOrthogonalNeighbors(4, 3)
check(#centerNeighbors == 4, "Center cell must have exactly 4 orthogonal neighbors")
for i = 1, #centerNeighbors do
	local dc = math.abs(centerNeighbors[i].col - 4)
	local dr = math.abs(centerNeighbors[i].row - 3)
	check(dc + dr == 1, "Neighbor must be strictly orthogonal (Manhattan distance 1)")
end

local cornerNeighbors = GridMath.getOrthogonalNeighbors(1, 1)
check(#cornerNeighbors == 2, "Corner cell (1,1) must have exactly 2 orthogonal neighbors")

-- 6. Socket rotation locked to normalized footprint
local staffFootprint = {
	{ col = 0, row = 0 },
	{ col = 0, row = 1 },
	{ col = 0, row = 2 },
}
local leftSocket = { col = -1, row = 0 }
local r0 = GridMath.rotatePointWithFootprint(staffFootprint, leftSocket, 0)
local r90 = GridMath.rotatePointWithFootprint(staffFootprint, leftSocket, 90)
local r180 = GridMath.rotatePointWithFootprint(staffFootprint, leftSocket, 180)
local r270 = GridMath.rotatePointWithFootprint(staffFootprint, leftSocket, 270)
check(r0.col == -1 and r0.row == 0, "Staff left socket at 0 deg must be (-1,0)")
check(r90.col == 2 and r90.row == -1, "Staff left socket at 90 deg must be (2,-1)")
check(r180.col == 1 and r180.row == 2, "Staff left socket at 180 deg must be (1,2)")
check(r270.col == 0 and r270.row == 1, "Staff left socket at 270 deg must be (0,1)")

-- 7. Holding Tray (2x6) placement validation
local trayOcc: { [number]: string } = {}
trayOcc[GridMath.toRowMajorIndex(1, 1, Constants.HOLDING_TRAY_COLS)] = "gem_1"
local okTrayFree = GridMath.canPlaceInTray(trayOcc, { { col = 0, row = 0 } }, 0, 2, 6, nil)
local okTrayOob, resTrayOob = GridMath.canPlaceInTray(trayOcc, { { col = 0, row = 0 } }, 0, 3, 1, nil)
local okTrayOcc, resTrayOcc = GridMath.canPlaceInTray(trayOcc, { { col = 0, row = 0 } }, 0, 1, 1, nil)
local okTraySelf = GridMath.canPlaceInTray(trayOcc, { { col = 0, row = 0 } }, 0, 1, 1, "gem_1")
check(okTrayFree, "Tray (2,6) must be valid")
check(not okTrayOob and resTrayOob[1].reason == "OutOfBounds", "Tray (3,1) must be OutOfBounds")
check(not okTrayOcc and resTrayOcc[1].reason == "Occupied", "Tray (1,1) must be Occupied")
check(okTraySelf, "Tray (1,1) must allow self-move with ignoreUid")

print(string.format("[GridMath.spec] ALL %d CHECKS PASSED", passed))
