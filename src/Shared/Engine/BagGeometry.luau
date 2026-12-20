--!strict
-- Side order follows the four edges of the visible cell, clockwise from top.
type Cell = { col: number, row: number }
local G = {}
local dirs = { { 0, -1 }, { 1, 0 }, { 0, 1 }, { -1, 0 } }
function G.openSide(mask: { [number]: boolean }, index: number, side: number): boolean
	local d = dirs[side]
	local x = (index - 1) % 8 + d[1]
	local y = math.floor((index - 1) / 8) + d[2]
	return x < 0 or x >= 8 or y < 0 or y >= 6 or not mask[1 + x + y * 8]
end
function G.exposed(shape: { Cell }, index: number, side: number): boolean
	local d = dirs[side]
	local c = shape[index]
	for _, o in shape do
		if c.col + d[1] == o.col and c.row + d[2] == o.row then
			return false
		end
	end
	return true
end
-- Pick a shared edge instead of connecting bounding-box centers through unrelated cells.
function G.contact(a: { Cell }, b: { Cell }): (Cell?, Cell?)
	for _, u in a do
		for _, v in b do
			if math.abs(u.col - v.col) + math.abs(u.row - v.row) == 1 then
				return u, v
			end
		end
	end
	return nil, nil
end
function G.canDrag(distance: number, threshold: number, price: number?, gold: number): boolean
	return distance >= threshold and (not price or price <= gold)
end
return table.freeze(G)
