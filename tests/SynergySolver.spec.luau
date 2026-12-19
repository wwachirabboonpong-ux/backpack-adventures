--!strict
-- Headless unit test for StarterItems & SynergySolver (run via: lune run tests/SynergySolver.spec.luau).

local function loadShared()
	if typeof(game) == "Instance" then
		local ReplicatedStorage = game:GetService("ReplicatedStorage")
		local Shared = ReplicatedStorage:WaitForChild("Shared")
		return {
			StarterItems = require(Shared.Configs.StarterItems),
			SynergySolver = require(Shared.Engine.SynergySolver),
		}
	end
	return {
		StarterItems = require("../src/Shared/Configs/StarterItems"),
		SynergySolver = require("../src/Shared/Engine/SynergySolver"),
	}
end

local Shared = loadShared()
local StarterItems = Shared.StarterItems
local SynergySolver = Shared.SynergySolver

local passed = 0
local function check(condition: boolean, message: string)
	assert(condition, "FAIL: " .. message)
	passed += 1
end

local function approxEqual(a: number, b: number, eps: number?): boolean
	return math.abs(a - b) <= (eps or 0.0001)
end

-- 1. StarterItems catalog integrity (10 items, all footprints normalized to (0,0))
check(#StarterItems.Order == 10, "StarterItems must contain exactly 10 items")
for i = 1, #StarterItems.Order do
	local id = StarterItems.Order[i]
	local cfg = StarterItems.get(id)
	local minCol = math.huge
	local minRow = math.huge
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

-- 2. BuffTarget: whetstone above wooden_sword -> +20% DMG + green buff
local buffTargetItems = {
	{
		uid = "sw1",
		configId = "wooden_sword",
		gridCol = 3,
		gridRow = 2,
		rotation = 0,
		actualPaidPrice = 3,
		isPermanentGear = false,
		inHoldingTray = false,
	},
	{
		uid = "ws1",
		configId = "whetstone",
		gridCol = 3,
		gridRow = 4,
		rotation = 0,
		actualPaidPrice = 2,
		isPermanentGear = false,
		inHoldingTray = false,
	},
}
local resBuffTarget = SynergySolver.solve(buffTargetItems, StarterItems.ById, "Base", nil)
check(resBuffTarget.activeSocketCount == 1, "Whetstone must activate 1 socket on Wooden Sword")
check(approxEqual(resBuffTarget.statsByUid["sw1"].bonusDmgPct, 0.20), "Wooden Sword must gain +20% DMG")
check(approxEqual(resBuffTarget.statsByUid["sw1"].effectiveDamageCoeff, 1.20), "Effective DMG coeff must be 1.20")
check(resBuffTarget.statsByUid["sw1"].hasGreenBuff == true, "Wooden Sword must show green buff")

-- 3. ActivateTarget: apprentice_staff activates energy_bolt only when socket aligns
local activateItems = {
	{
		uid = "st1",
		configId = "apprentice_staff",
		gridCol = 5,
		gridRow = 2,
		rotation = 0,
		actualPaidPrice = 4,
		isPermanentGear = false,
		inHoldingTray = false,
	},
	{
		uid = "eb1",
		configId = "energy_bolt",
		gridCol = 3,
		gridRow = 2,
		rotation = 0,
		actualPaidPrice = 3,
		isPermanentGear = false,
		inHoldingTray = false,
	},
}
local resAct = SynergySolver.solve(activateItems, StarterItems.ById, "Base", nil)
check(resAct.statsByUid["eb1"].activatedBySocket == true, "Energy Bolt must be activated by Staff socket")
check(approxEqual(resAct.statsByUid["eb1"].bonusHastePct, 0.10), "Energy Bolt must gain +10% haste from Staff")

-- Rotating Staff 90 deg moves its sockets away from Energy Bolt
local rotatedStaffPreview = {
	uid = "st1",
	configId = "apprentice_staff",
	gridCol = 4,
	gridRow = 4,
	rotation = 90,
	actualPaidPrice = 4,
	isPermanentGear = false,
	inHoldingTray = false,
}
local resActRot = SynergySolver.solve(activateItems, StarterItems.ById, "Base", rotatedStaffPreview)
check(resActRot.statsByUid["eb1"].activatedBySocket == false, "Rotated Staff must deactivate Energy Bolt")
check(activateItems[1].rotation == 0, "previewOverride must not mutate original item table")

-- 4. BuffSelf: buckler next to wooden_sword gains +15% haste
local selfItems = {
	{
		uid = "bk1",
		configId = "buckler",
		gridCol = 2,
		gridRow = 2,
		rotation = 0,
		actualPaidPrice = 3,
		isPermanentGear = false,
		inHoldingTray = false,
	},
	{
		uid = "sw1",
		configId = "wooden_sword",
		gridCol = 3,
		gridRow = 2,
		rotation = 0,
		actualPaidPrice = 3,
		isPermanentGear = false,
		inHoldingTray = false,
	},
}
local resSelf = SynergySolver.solve(selfItems, StarterItems.ById, "Base", nil)
check(approxEqual(resSelf.statsByUid["bk1"].bonusHastePct, 0.15), "Buckler must gain +15% haste from adjacent Weapon")
check(
	approxEqual(resSelf.statsByUid["bk1"].effectiveCooldownSec, 2.5 / 1.15, 0.001),
	"Buckler CD must scale with haste"
)

-- 5. ListenHit: thorns_armor socket (0,-1) detects Armor directly above
local listenItems = {
	{
		uid = "ta1",
		configId = "thorns_armor",
		gridCol = 3,
		gridRow = 3,
		rotation = 0,
		actualPaidPrice = 5,
		isPermanentGear = false,
		inHoldingTray = false,
	},
	{
		uid = "bk1",
		configId = "buckler",
		gridCol = 3,
		gridRow = 2,
		rotation = 0,
		actualPaidPrice = 3,
		isPermanentGear = false,
		inHoldingTray = false,
	},
}
local resListen = SynergySolver.solve(listenItems, StarterItems.ById, "Base", nil)
check(resListen.activeSocketCount == 1, "Thorns Armor ListenHit socket must link to Buckler")
check(approxEqual(resListen.statsByUid["ta1"].bonusDmgPct, 0.15), "Thorns Armor must gain +15% DMG from ListenHit")

-- 6. Tag mismatch: whetstone adjacent to buckler (Armor, not Weapon) must stay inactive
local mismatchItems = {
	{
		uid = "ws1",
		configId = "whetstone",
		gridCol = 3,
		gridRow = 3,
		rotation = 0,
		actualPaidPrice = 2,
		isPermanentGear = false,
		inHoldingTray = false,
	},
	{
		uid = "bk1",
		configId = "buckler",
		gridCol = 3,
		gridRow = 2,
		rotation = 0,
		actualPaidPrice = 3,
		isPermanentGear = false,
		inHoldingTray = false,
	},
}
local resMismatch = SynergySolver.solve(mismatchItems, StarterItems.ById, "Base", nil)
check(resMismatch.activeSocketCount == 0, "Tag mismatch must leave socket inactive")

print(string.format("[SynergySolver.spec] ALL %d CHECKS PASSED", passed))
