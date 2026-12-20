--!strict
local G = require("../src/Shared/Engine/BagGeometry")
local Bags = require("../src/Shared/Configs/BackpackTiers")
local Grid = require("../src/Shared/Engine/GridMath")
local Catalog = require("../src/Shared/Configs/ItemCatalog")
local count = 0
local function check(value: boolean, message: string)
	assert(value, message)
	count += 1
end
local perimeters = { Base = 20, Rare = 28, Legendary = 28 }
for _, tier in Bags.getAllTierIds() do
	local mask = Bags.getTier(tier).mask
	local length = 0
	for i = 1, 48 do
		if mask[i] then
			for side = 1, 4 do
				if G.openSide(mask, i, side) then
					length += 1
				end
			end
		end
	end
	check(length == perimeters[tier], "unexpected outline " .. tier)
end
for _, id in Catalog.Order do
	local shape = Catalog.get(id).footprint
	local base = 0
	for _, angle in { 0, 90, 180, 270 } do
		local cells = Grid.rotateOffsets(shape, angle)
		local edges = 0
		for i = 1, #cells do
			for side = 1, 4 do
				if G.exposed(cells, i, side) then
					edges += 1
				end
			end
		end
		if angle == 0 then
			base = edges
		end
		check(edges == base and edges <= 2 * #cells + 2, id .. " contour at " .. angle)
	end
end
local long = { { col = 2, row = 2 }, { col = 2, row = 3 }, { col = 2, row = 4 } }
local a, b = G.contact(long, { { col = 3, row = 4 } })
check(a ~= nil and b ~= nil and a.row == 4 and b.col == 3, "shared edge on tail")
check(G.contact(long, { { col = 3, row = 5 } }) == nil, "diagonal")
check(G.contact(long, { { col = 2, row = 6 } }) == nil, "gap")
check(not G.canDrag(7, 8, nil, 0), "touch jitter")
check(G.canDrag(8, 8, nil, 0), "board drag")
check(not G.canDrag(30, 8, 5, 4), "too expensive")
check(G.canDrag(8, 8, 5, 5), "exact gold")
print("[BagGeometry.spec] ALL " .. count .. " CHECKS PASSED")
