--!strict
local fs = require("@lune/fs")
local Guard = require("../src/Shared/Engine/RemoteGuard")
local Lock = require("../src/Shared/Engine/PlayerMutex")
local Kit = require("../src/Shared/Engine/CombatLoadout")
local Meta = require("../src/Shared/Configs/MetaCatalog")
local Migrations = require("../src/Shared/Engine/ProfileMigrations")
local Combat = require("../src/Shared/Engine/CombatSimulator")
local Compiler = require("../src/Shared/Engine/BoardCompiler")
local Catalog = require("../src/Shared/Configs/ItemCatalog")
local n = 0
local function check(ok: boolean, label: string)
	assert(ok, label)
	n += 1
end
for _, place in { "Lobby", "SubPlace" } do
	local source = fs.readFile("src/" .. place .. "/Server/init.server.luau")
	for action in string.gmatch(source, 'action == "([%w_]+)"') do
		local accepted = false
		for _, payload in
			{
				1,
				"uid",
				true,
				{},
				{ uid1 = "a", uid2 = "b", uid3 = "c" },
				{ presetIndex = 1, heroId = "fighter", gearUids = {}, petUids = {}, supplies = {}, tier = "Base" },
				{ heroId = "a", donorHeroId = "b", slotIndex = 1 },
			}
		do
			if Guard.valid(place == "Lobby", action, payload) then
				accepted = true
			end
		end
		check(accepted or Guard.valid(place == "Lobby", action, nil), "unregistered " .. action)
	end
end
check(not Guard.valid(false, "SyncBoard", { { uid = "a" }, { uid = "a" } }), "distinct UID")
check(not Guard.valid(true, "FuseGear", { uid1 = "a", uid2 = "a", uid3 = "c" }), "distinct fuse")
check(not Guard.valid(false, "BuyShopSlot", { slotIndex = 3, storageX = 0 / 0 }), "NaN")
check(not Guard.valid(true, "StartRun", 2), "only configured chapter")
check(not Guard.valid(true, "InspectRanker", math.huge), "non-finite")
check(not Guard.valid(false, "ArmPhoenix", true), "extra payload")
check(not Guard.valid(true, "SellItem", "uid"), "wrong place")
check(not Guard.valid(false, "Unknown", nil), "unknown")
check(
	Lock.run(1, function()
		check(not Lock.run(1, function()
			return true
		end), "same player serialized")
		return Lock.run(2, function()
			return true
		end)
	end),
	"independent players"
)
check(
	Lock.run(1, function()
		return true
	end),
	"unlock"
)
local p = Migrations.createDefaultProfile(1000)
local base = Kit.build(p)
check(#base.gear == 2 and base.powers.mimic and base.powers.fighter, "starter snapshot")
local hero = p.ownedHeroes.fighter
hero.skillLinks = { "paladin", "berserker" }
p.ownedHeroes.paladin = table.clone(hero)
p.ownedHeroes.berserker = table.clone(hero)
check(not Kit.build(p).powers.paladin, "star gate")
hero.stars = 4
check(Kit.build(p).powers.paladin and not Kit.build(p).powers.berserker, "4 star link")
hero.stars = 8
check(Kit.build(p).powers.berserker, "8 star link")
p.ownedHeroes.scout = table.clone(hero)
hero.skillLinks = { "scout" }
check(not Kit.build(p).powers.scout, "same class only")
hero.skillLinks = {}
p.gearInventory[1].grade = "Mythic"
p.ownedPets[1].level = 90
check(Kit.build(p).totalAtk > base.totalAtk and Kit.build(p).gear[1].tier == 6, "upgraded loadout")
for i, pair in { { "Epic", 0 }, { "Epic", 1 }, { "Epic", 2 }, { "Legendary", 0 }, { "Legendary", 1 }, { "Mythic", 0 } } do
	check(Kit.tier(pair[1] :: string, pair[2] :: number) == i, "gear tier")
end
local function state(isPlayer: boolean)
	return Compiler.compile({
		id = if isPlayer then "A" else "B",
		isPlayer = isPlayer,
		tierId = "Legendary",
		configs = Catalog.ById,
		stats = {
			maxHp = 100000,
			totalAtk = 20,
			initialBlock = 0,
			bonusCritChance = 1,
			bonusCritDmg = 0,
			dmgReduction = 0,
			additionalDmg = 0,
			finalDmgMult = 1,
		},
		items = {
			{
				uid = "a",
				configId = "training_blade",
				gridCol = 1,
				gridRow = 1,
				rotation = 0,
				actualPaidPrice = 0,
				isPermanentGear = true,
				activeSkillTier = 6,
				inHoldingTray = false,
			},
		},
	})
end
for _, def in Meta.Heroes do
	p.presets[1].heroId = def.id
	p.ownedHeroes[def.id] = { stars = 0, skillLinks = {} } :: any
	local kit = Kit.build(p)
	local a, b = state(true), state(false)
	Kit.apply(a, kit)
	check(kit.powers[def.id] and a.items[1].activeSkillMode == "GaugeCharge", "apply " .. def.id)
	local result = Combat.simulate(a, b, { seed = 17, timeoutPolicy = "CompareHPPercent", recordLog = true })
	check(result.result.endTick == 600, "simulate " .. def.id)
	if def.id == "paladin" then
		check(a.block > 0, "berserk shield")
	end
	if def.id == "venom_archer" then
		check(b.statuses.Poison > 0, "crit poison")
	end
	if def.id == "pyromancer" then
		check(b.statuses.Burn >= 30, "periodic burn")
	end
end
print(string.format("[Sprint1.spec] ALL %d CHECKS PASSED", n))
