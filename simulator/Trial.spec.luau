--!strict
local Trial = require("./Trial")
local function piece(i: number)
	return {
		configId = "iron_whetstone",
		uid = tostring(i),
		gridCol = 2 + i % 4,
		gridRow = 2 + math.floor(i / 4),
		rotation = 0,
		inHoldingTray = false,
	}
end
local cells = {}
local options = {}
for i = 0, 15 do
	if i ~= 0 and i ~= 3 and i ~= 12 and i ~= 15 then
		table.insert(cells, piece(i))
	end
	if i % 4 < 3 and i < 12 then
		local k = (2 + math.floor(i / 4)) * 16 + 2 + i % 4
		table.insert(options, { cells = { k, k + 1, k + 16, k + 17 } })
	end
end
local function cost()
	return 2
end
local locked = Trial.board(cells, { iron_whetstone = true }, {}, cost)
assert(not Trial.offer(locked, options, 50), "Four scattered corners cannot hold a square")
local board = Trial.board(cells, {}, {}, cost)
assert(not Trial.offer(board, options, 6), "Do not sell without a gain")
local offer = assert(Trial.offer(board, options, 7), "Viable exchange")
assert(#offer.remove == 3 and offer.gain == 1 and #cells == 12, "Preview is non-mutating")
local tray = piece(0)
tray.inHoldingTray = true
local free = Trial.board({ tray }, {}, {}, cost)
assert(next(free) == nil, "Tray should not occupy cells")
local big = piece(0)
big.configId = "quilted_jerkin"
local exact = Trial.offer(Trial.board({ big }, {}, {}, cost), { options[1] }, 3)
assert(#exact.remove == 1 and exact.gain == 1, "Charge a multi-cell item only once")
assert(not Trial.keepsActive({ big }, { tray }), "Reject a layout that stores an active item")
local seeds = {}
for stream = 1, 3 do
	for round = 1, 12 do
		for attempt = 1, 3 do
			for roll = 0, 15 do
				for slot = 1, 4 do
					local k = Trial.seed(12345, round, attempt, roll, slot, stream)
					assert(not seeds[k], "Repeated event key")
					seeds[k] = true
				end
			end
		end
	end
end
print("Disconnected spaces, sale cost, tray, commit and RNG checks passed")
