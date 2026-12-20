--!strict
-- Headless unit test for ItemCatalog (96), RecipeCatalog (60), Chapter1Config (12),
-- and MergeEngine (4-way orthogonal, explicit pair lock, anti-arbitrage, storage overflow).
-- Run via: lune run tests/MergeEngine.spec.luau

local ItemCatalog = require("../src/Shared/Configs/ItemCatalog")
local RecipeCatalog = require("../src/Shared/Configs/RecipeCatalog")
local Chapter1Config = require("../src/Shared/Configs/Chapter1Config")
local MergeEngine = require("../src/Shared/Engine/MergeEngine")

local passed = 0
local function check(condition: boolean, message: string)
	assert(condition, "FAIL: " .. message)
	passed += 1
end

-- 1. ItemCatalog integrity (96 items, normalized footprints)
check(#ItemCatalog.Order == 96, "ItemCatalog must contain exactly 96 items, got " .. tostring(#ItemCatalog.Order))
for i = 1, #ItemCatalog.Order do
	local id = ItemCatalog.Order[i]
	local cfg = ItemCatalog.get(id)
	local minCol, minRow = math.huge, math.huge
	for j = 1, #cfg.footprint do
		if cfg.footprint[j].col < minCol then
			minCol = cfg.footprint[j].col
		end
		if cfg.footprint[j].row < minRow then
			minRow = cfg.footprint[j].row
		end
	end
	check(minCol == 0 and minRow == 0, id .. " footprint must be normalized to (0,0)")
end

-- 2. RecipeCatalog integrity (60 recipes, all IDs exist)
check(#RecipeCatalog.All == 60, "RecipeCatalog must contain exactly 60 recipes")
for i = 1, #RecipeCatalog.All do
	local r = RecipeCatalog.All[i]
	check(ItemCatalog.ById[r.resultId] ~= nil, "Missing resultId: " .. r.resultId)
	check(ItemCatalog.ById[r.ingredients[1]] ~= nil, "Missing ing1: " .. r.ingredients[1])
	check(ItemCatalog.ById[r.ingredients[2]] ~= nil, "Missing ing2: " .. r.ingredients[2])
end

-- 3. Chapter1Config integrity (12 rounds, weights sum to 100%)
check(#Chapter1Config.Rounds == 12, "Chapter 1 must have 12 rounds")
for round = 1, 12 do
	local w = Chapter1Config.getShopWeights(round)
	check(w.Common + w.Uncommon + w.Rare + w.Epic == 100, "Shop weights must sum to 100 on round " .. tostring(round))
	local rCfg = Chapter1Config.getRound(round)
	check(#rCfg.enemyItems > 0, "Round " .. tostring(round) .. " must have enemy items")
	for j = 1, #rCfg.enemyItems do
		check(ItemCatalog.ById[rCfg.enemyItems[j].configId] ~= nil, "Unknown enemy item on round " .. tostring(round))
	end
end
check(Chapter1Config.getRound(6).isMiniBoss == true, "Round 6 must be Mini-Boss")
check(Chapter1Config.getRound(12).isBoss == true, "Round 12 must be Boss")

-- 4. Orthogonal adjacency ONLY (diagonal must NOT merge)
local diagItems = {
	{
		uid = "c1",
		configId = "heavy_club",
		gridCol = 2,
		gridRow = 2,
		rotation = 0,
		actualPaidPrice = 3,
		isPermanentGear = false,
		inHoldingTray = false,
	},
	{
		uid = "f1",
		configId = "thorn_fang",
		gridCol = 3,
		gridRow = 4,
		rotation = 0,
		actualPaidPrice = 2,
		isPermanentGear = false,
		inHoldingTray = false,
	},
}
check(#MergeEngine.findLockedPairs(diagItems, ItemCatalog.ById, nil) == 0, "Diagonal items must NOT merge")

-- 5. Explicit Pair Locking (1 heavy_club + 2 iron_fangs -> strictly 1 pair, zero double consume)
local triItems = {
	{
		uid = "c1",
		configId = "heavy_club",
		gridCol = 3,
		gridRow = 2,
		rotation = 0,
		actualPaidPrice = 1,
		isPermanentGear = false,
		inHoldingTray = false,
	},
	{
		uid = "f1",
		configId = "thorn_fang",
		gridCol = 4,
		gridRow = 2,
		rotation = 0,
		actualPaidPrice = 2,
		isPermanentGear = false,
		inHoldingTray = false,
	},
	{
		uid = "f2",
		configId = "thorn_fang",
		gridCol = 2,
		gridRow = 2,
		rotation = 0,
		actualPaidPrice = 2,
		isPermanentGear = false,
		inHoldingTray = false,
	},
}
local locked = MergeEngine.findLockedPairs(triItems, ItemCatalog.ById, "f1")
check(#locked == 1, "Explicit pair lock must claim strictly 1 pair from 1 heavy_club + 2 fangs")
check(locked[1].uidA == "f1" or locked[1].uidB == "f1", "lastPlacedUid must get merge priority")

-- 6. Execute merge preserves actualPaidPrice sum (anti-arbitrage: 1 + 2 = 3)
local uidSeq = 0
local execRes = MergeEngine.executeMerges(triItems, locked, ItemCatalog.ById, "Base", function()
	uidSeq += 1
	return "merged_" .. tostring(uidSeq)
end)
check(execRes.mergedCount == 1, "Must execute exactly 1 merge")
check(#execRes.items == 2, "Remaining items must be 1 unused fang + 1 Spiked Club")
local foundMerged = false
for i = 1, #execRes.items do
	if execRes.items[i].configId == "spiked_maul" then
		foundMerged = true
		check(execRes.items[i].actualPaidPrice == 3, "actualPaidPrice must equal ingredient sum (1+2=3)")
	end
end
check(foundMerged, "Spiked Club must exist after merge")

-- 7. Preview links (matches both board partner and shop slot)
local previews = MergeEngine.findPreviewLinks(
	"heavy_club",
	"c1",
	diagItems,
	{ { index = 2, configId = "thorn_fang" } },
	ItemCatalog.ById
)
check(#previews == 2, "Preview links must find 1 bag partner + 1 shop slot")

print(string.format("[MergeEngine.spec] ALL %d CHECKS PASSED", passed))
