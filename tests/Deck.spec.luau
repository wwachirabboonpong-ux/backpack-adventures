--!strict
local Catalog = require("../src/Shared/Configs/ItemCatalog")
local Recipes = require("../src/Shared/Configs/RecipeCatalog")
local Chapter = require("../src/Shared/Configs/Chapter1Config")
local Board = require("../src/Shared/Engine/BoardCompiler")
local Combat = require("../src/Shared/Engine/CombatSimulator")
local Grid = require("../src/Shared/Engine/GridMath")
local Migration = require("../src/Shared/Engine/DeckMigration")
local Profiles = require("../src/Shared/Engine/ProfileMigrations")
local Prep = require("../src/Shared/Engine/StagePrep")
local Meta = require("../src/Shared/Configs/MetaCatalog")
local Handoff = require("../src/Shared/Engine/HandoffSecurity")

local Balance = require("../src/Shared/Configs/MonsterBalance")
local Codec = require("../src/Shared/Engine/EventLogCodec")
local Schema = require("../src/Shared/Types/ItemSchema")
local count = 0
local function check(value: any, msg: string)
	assert(value, msg)
	count += 1
end
local function validate(items: { Schema.ItemInstance }, width: number, height: number)
	local seen: { [number]: boolean } = {}
	for _, it in items do
		if it.inHoldingTray then
			continue
		end
		for _, cell in Grid.getOccupiedCells(Catalog.get(it.configId).footprint, it.rotation, it.gridCol, it.gridRow) do
			local i = Grid.toRowMajorIndex(cell.col, cell.row)
			check(
				cell.col >= 1 and cell.row >= 1 and cell.col <= width and cell.row <= height and not seen[i],
				it.uid .. " " .. it.configId
			)
			seen[i] = true
		end
	end
end
local function piece(id: string, x: number, y: number): Schema.ItemInstance
	return {
		uid = id,
		configId = id,
		gridCol = x,
		gridRow = y,
		rotation = 0,
		isPermanentGear = false,
		inHoldingTray = false,
		actualPaidPrice = 3,
	}
end
local function compile(items: { Schema.ItemInstance }, player: boolean)
	return Board.compile({
		id = if player then "p" else "e",
		isPlayer = player,
		items = items,
		configs = Catalog.ById,
		tierId = "Legendary",
		stats = {
			maxHp = 50000,
			totalAtk = 100,
			initialBlock = 0,
			bonusCritChance = 0,
			bonusCritDmg = 0,
			dmgReduction = 0,
			additionalDmg = 0,
			finalDmgMult = 1,
		},
	})
end
local reachable: { [string]: boolean } = {}
local tiers: { [string]: number } = {}
for _, id in Catalog.Order do
	local cfg = Catalog.get(id)
	local tier = assert(cfg.tier, id)
	tiers[tier] = (tiers[tier] or 0) + 1
	if tier == "Base" then
		reachable[id] = true
	end
	check(
		cfg.basePrice > 0 and cfg.baseCooldownTicks % 1 == 0 and (cfg.mode ~= "Cooldown" or cfg.baseCooldownTicks > 0),
		id
	)
	for _, effect in cfg.effects or {} do
		check((Codec.StatusId :: any)[effect.status], id)
	end
	for _, socket in cfg.sockets or {} do
		if socket.role == "ListenHit" then
			check(socket.reaction, id)
		end
		for _, cell in cfg.footprint do
			assert(cell.col ~= socket.offset.col or cell.row ~= socket.offset.row, id)
		end
	end
end
check(tiers.Base == 36 and tiers["Tier 1"] == 31 and tiers["Tier 2"] == 29, "deck tiers")
for _ = 1, #Recipes.All do
	for _, r in Recipes.All do
		if reachable[r.ingredients[1]] and reachable[r.ingredients[2]] then
			reachable[r.resultId] = true
		end
	end
end
for _, r in Recipes.All do
	check(Recipes.findMatchingRecipe(r.ingredients[2], r.ingredients[1]) == r and reachable[r.resultId], r.id)
	for _, id in r.ingredients do
		local class = Catalog.get(id).heroClass
		check(class == "Neutral" or class == Catalog.get(r.resultId).heroClass, "foreign ingredient " .. r.id)
	end
end
for _, class in { "Warrior", "Ranger", "Wizard" } do
	local offered: { [string]: boolean } = {}
	for _, rarity in { "Common", "Uncommon", "Rare", "Epic" } do
		local own = 0
		for roll = 0, 99 do
			for i = 0, 8 do
				local id = Catalog.pick(class, rarity, roll, i)
				local cfg = Catalog.get(id)
				assert(Catalog.allowed(class, id) and cfg.rarity == (if rarity == "Epic" then "Common" else rarity), id)
				if cfg.heroClass == class then
					own += 1
				end
				offered[id] = true
			end
		end
		check(own == 540, class .. " " .. rarity)
	end
	local total = 0
	for _ in offered do
		total += 1
	end
	check(total == 18, class .. " base pool")
	for _, up in { false, true } do
		local layout = Handoff.buildClassArenaLoadout(class, up, "test")
		validate(layout, 8, 6)
		for _, it in layout do
			check(
				Grid.canPlaceItem(
					{},
					"Base",
					Catalog.get(it.configId).footprint,
					it.rotation,
					it.gridCol,
					it.gridRow,
					nil
				),
				it.configId
			)
		end
	end
end
local w = Chapter.getShopWeights(12)
check(w.Common + w.Epic == 35 and w.Uncommon == 30 and w.Rare == 35, "late shop")
for _, hero in Meta.Heroes do
	local kit: any = { heroId = hero.id, gear = {}, supplies = {} }
	local layout = Prep.pack(kit, "Base")
	validate(layout, 8, 6)
	for _, it in layout do
		check(Catalog.allowed(hero.heroClass, it.configId), hero.id .. " " .. it.configId)
	end
end
for _, round in Chapter.Rounds do
	check(round.timeoutPolicy == "DefeatAt35s", "Adventure requires a KO in 35s")
	validate(round.enemyItems, 6, 5)
	local s = Balance.stages[round.round]
	local low = Chapter.enemyStats(round.round, 0)
	local mid = Chapter.enemyStats(round.round, s.recommendedAtk * 0.9)
	local ready = Chapter.enemyStats(round.round, s.recommendedAtk)
	check(s.low < s.high and s.hp > 0 and s.atk > 0 and s.recommendedAtk > 0, "stage config")
	check(low.dmgReduction == 0.75 and math.abs(mid.dmgReduction - s.dr - 0.15) < 1e-6, "soft cap")
	check(ready.dmgReduction == s.dr and Chapter.enemyStats(round.round, 999).dmgReduction == s.dr, "base defense")
	check(ready.maxHp == s.hp and ready.totalAtk == s.atk and ready.initialBlock == s.block, "stats")
	for k, v in ready do
		check(v == round.stats[k] and (k == "dmgReduction" or low[k] == v), "defense isolation")
	end
end
local old = { piece("wooden_sword", 3, 2), piece("fire_scroll", 7, 5) }
Migration.restore(old, "Base")
check(old[1].configId == "training_blade" and old[1].uid == "wooden_sword" and old[1].actualPaidPrice == 3, "legacy id")
check(old[2].inHoldingTray and old[2].gridCol == 0, "expanded footprint")
local profile = Profiles.createDefaultProfile(1)
profile.presets[1].supplies = { "health_potion" }
profile.discoveredCodexIds.venom_dagger = true
local restored = Profiles.migrate(profile, 1)
check(
	restored.discoveredCodexIds.viper_stiletto and (restored.presets[1].supplies or {})[1] == "red_flask",
	"saved unlocks"
)
local p = compile({ piece("juggernaut_plate", 2, 2), piece("thorn_fang", 3, 3) }, true)
check(math.abs(p.items[1].blockCoeff - 3.36) < 0.001 and #p.items[1].reactions == 1, "hollow block")
local empty = compile({ piece("juggernaut_plate", 2, 2) }, true)
check(#empty.items[1].reactions == 0 and empty.items[1].blockCoeff == 2.8, "empty hollow")
local e = compile({ piece("training_blade", 2, 2) }, false)
Combat.simulate(p, e, { seed = 41, timeoutPolicy = "CompareHPPercent", recordLog = false })
check(p.statuses.Spike > 2, "connected counter")
p = compile({ piece("sanctum_sigil", 2, 2), piece("frost_orb", 3, 3) }, true)
check(#p.items[1].activateTargetUids == 1 and p.items[2].bonusDmgPct == 0.35, "center spell")
e = compile({}, false)
Combat.simulate(p, e, { seed = 41, timeoutPolicy = "CompareHPPercent", recordLog = false })
check(e.statuses.Freeze > 0, "triggered frost")
p = compile({ piece("venom_quiver", 2, 2), piece("blood_chalice", 4, 2) }, true)
e = compile({}, false)
Combat.simulate(p, e, { seed = 41, timeoutPolicy = "CompareHPPercent", recordLog = false })
check(
	e.statuses.Poison == 4 and e.statuses.HealReduce == 2 and p.statuses.Vamp == 3 and p.statuses.Spike == 2,
	"mixed multi status"
)
print("[Deck.spec] ALL " .. count .. " CHECKS PASSED")
