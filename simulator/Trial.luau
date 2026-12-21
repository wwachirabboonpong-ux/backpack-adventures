--!strict
local C = require("../src/Shared/Configs/ItemCatalog")
local Grid = require("../src/Shared/Engine/GridMath")
local Trial = {}
-- Key each draw by event. A locked slot or extra reroll never advances another stream.
function Trial.seed(seed: number, stage: number, attempt: number, roll: number, slot: number, stream: number): number
	local event = ((((stage * 4 + attempt) * 1024 + roll) * 5 + slot) * 4 + stream)
	local x = bit32.bxor(seed, bit32.lrotate(event, 16))
	-- Mix 32-bit halves with exact integer products in Luau numbers.
	for _ = 1, 3 do
		x = bit32.bxor(x, bit32.rshift(x, 16))
		x = bit32.band(x * 40503, 0xffffffff)
		x = bit32.lrotate(x, 13)
	end
	return if x == 0 then 1 else x
end

function Trial.board(items: any, targets: any, protected: any, value: any)
	local cells: any = {}
	for _, it in items do
		if it.inHoldingTray then
			continue
		end
		local c = C.get(it.configId)
		local penalty = protected[it.uid] or 0
		local entry = {
			item = it,
			locked = targets[it.configId] or it.isPermanentGear or penalty >= 100,
			cost = value(c) + penalty,
		}
		for _, p in Grid.getOccupiedCells(c.footprint, it.rotation, it.gridCol, it.gridRow) do
			local key = p.row * 16 + p.col
			assert(not cells[key], "Overlapping items before purchase")
			cells[key] = entry
		end
	end
	return cells
end

-- options contains only placements fully inside the unlocked mask.
-- Keep existing positions fixed until a legal exchange is found.
function Trial.offer(board: any, options: any, value: number): any
	local best: any = nil
	local high = 0
	for _, p in options do
		local gain = value
		local remove = {}
		for _, key in p.cells do
			local entry = board[key]
			if entry then
				if entry.locked then
					gain = 0
					break
				end
				if not table.find(remove, entry.item) then
					gain -= entry.cost
					if gain <= high then
						break
					end
					table.insert(remove, entry.item)
				end
			end
		end
		if gain > high then
			best = { position = p, remove = remove, gain = gain }
			high = gain
			if #remove == 0 then
				break
			end
		end
	end
	return best
end

function Trial.keepsActive(before: any, after: any): boolean
	local active: any = {}
	for _, it in after do
		if not it.inHoldingTray then
			active[it.uid] = true
		end
	end
	for _, it in before do
		if not it.inHoldingTray and not active[it.uid] then
			return false
		end
	end
	return true
end
return table.freeze(Trial)
