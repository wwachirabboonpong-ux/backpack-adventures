--!strict
local process = require("@lune/process")
local json = require("@lune/serde")
local C = require("../src/Shared/Configs/ItemCatalog")
local R = require("../src/Shared/Configs/RecipeCatalog")
local Chapter = require("../src/Shared/Configs/Chapter1Config")
local RNG = require("../src/Shared/Engine/DeterministicRng")
local Grid = require("../src/Shared/Engine/GridMath")
local Solver = require("../src/Shared/Engine/SynergySolver")
local Prep = require("../src/Shared/Engine/StagePrep")
local Merge = require("../src/Shared/Engine/MergeEngine")
local Board = require("../src/Shared/Engine/BoardCompiler")
local Combat = require("../src/Shared/Engine/CombatSimulator")
local Trial = require("./Trial")
local builds = require("../tools/BuildTargets")
local args = process.args
local Lab = require("./MonsterLab")
local lab = args[8] == "lab"
local Policy = require("./BotPolicy")
-- Explicit flags retain the old paired audit. Normal web and CLI runs use the shared policy.
-- Offline counterfactual preserves the configured clock and requires a KO.
local knockoutOnly = args[12] == "ko"
local adaptive = args[11] == nil or args[11] == "adaptive"
local experiment = if adaptive then nil else args[11]
local encounters = Policy.scout(Chapter.Rounds)
local function emit(v: any)
	print(json.encode("json", v))
end
local recipes: any = {}
local combinations: any = {}
for _, r in R.All do
	recipes[r.resultId] = r.ingredients
	combinations[r.ingredients[1] .. ":" .. r.ingredients[2]] = r.resultId
	combinations[r.ingredients[2] .. ":" .. r.ingredients[1]] = r.resultId
end
local function id(it: any)
	return it.configId
end
local function name(k: string)
	return C.get(k).name
end
local function goals(b: any, items: any, sustain: boolean?)
	local stock: any = {}
	for _, it in items do
		stock[id(it)] = (stock[id(it)] or 0) + 1
	end
	local used: any = {}
	local need: any = {}
	local function visit(k: string)
		if (stock[k] or 0) > 0 then
			stock[k] -= 1
			used[k] = (used[k] or 0) + 1
			return
		end
		need[k] = (need[k] or 0) + 1
		if recipes[k] then
			for _, child in recipes[k] do
				visit(child)
			end
		end
	end
	for _, t in b.layout do
		visit(t[1])
	end
	if sustain then
		visit("purify_locket")
	end
	return need, used
end
-- Cache all legal rotations and socket positions. Only occupancy changes between shops.
local cache: any = {}
local function options(k: string, tier: any)
	local key = tier .. k
	if cache[key] then
		return cache[key]
	end
	local out = {}
	local cfg = C.get(k)
	for rot = 0, 270, 90 do
		local shape = Grid.rotateOffsets(cfg.footprint, rot)
		local sockets = {}
		for _, s in cfg.sockets or {} do
			local v = Grid.rotatePointWithFootprint(cfg.footprint, s.offset, rot)
			table.insert(sockets, { d = v.row * 16 + v.col, s = s, dx = v.col, dy = v.row })
		end
		for y = 1, 6 do
			for x = 1, 8 do
				local cells = {}
				for _, p in shape do
					if Grid.getCellState(tier, p.col + x, p.row + y) ~= "Unlocked" then
						break
					end
					table.insert(cells, (p.row + y) * 16 + x + p.col)
				end
				if #cells == #shape then
					local open = 0
					for _, z in sockets do
						if Grid.getCellState(tier, x + z.dx, y + z.dy) == "Unlocked" then
							open += 1
						end
					end
					table.insert(
						out,
						{ cells = cells, sockets = sockets, base = y * 16 + x, x = x, y = y, rot = rot, open = open }
					)
				end
			end
		end
		if #shape == 1 and #sockets == 0 then
			break
		end
	end
	cache[key] = out
	return out
end
local function match(s: any, k: string)
	local cfg = C.get(k)
	if s.role == "ActivateTarget" and cfg.mode ~= "TriggeredOnly" then
		return 0
	end
	for _, tag in s.requiredTags do
		if table.find(cfg.tags, tag) then
			return if s.role == "ActivateTarget" then 30 else 3
		end
	end
	return if #s.requiredTags == 0 then 4 else 0
end
local dirs = { -16, 1, 16, -1 }
-- Short fight estimate in attack units. No access to the combat roll or future shop.
local function power(c: any, ratio: number, survival: boolean): number
	local uses = if c.mode == "Cooldown" then 100 / c.baseCooldownTicks else 1
	local defense = if survival then 1.45 else 1
	local score = (c.damageCoeff or 0) * c.baseAccuracy + defense * ((c.blockCoeff or 0) + (c.healCoeff or 0) * ratio)
	for _, effect in c.effects or {} do
		local weight = if effect.status == "Dodge" or effect.status == "Agility"
			then 0.28 * defense
			elseif effect.status == "Spike" then 0.22
			elseif effect.status == "Burn" then 0.36
			else 0.15
		score += weight * effect.stacks
	end
	for _, socket in c.sockets or {} do
		score += if socket.role == "ActivateTarget" then 0.65 else 0.12
	end
	return score * uses
end
local function arrange(items: any, tier: any, need: any, targets: any, strategy: number)
	local occ: any = {}
	local incoming: any = {}
	local priority: any = {}
	-- Give each ready recipe two distinct ingredients before filling pockets.
	local partner: any = {}
	local pending = table.clone(need)
	for i, a in items do
		if partner[a.uid] then
			continue
		end
		for j = i + 1, #items do
			local b = items[j]
			local output = combinations[id(a) .. ":" .. id(b)]
			if output and (pending[output] or 0) > 0 and not partner[b.uid] then
				partner[a.uid] = b.uid
				partner[b.uid] = a.uid
				pending[output] -= 1
				break
			end
		end
	end
	for _, it in items do
		local c = C.get(id(it))
		priority[it.uid] = (if partner[it.uid] then 200 elseif targets[c.id] then 100 else 0)
			+ #c.footprint
			+ (if c.mode == "Cooldown" then 15 else 0)
			+ (if c.tier ~= "Base" then 9 else 0)
		if strategy == 2 then
			priority[it.uid] += (if c.mode == "TriggeredOnly" and c.damageCoeff then 35 else 0) + #c.footprint * 3
		elseif strategy == 3 then
			priority[it.uid] += (if c.sockets then #c.sockets * 6 else 0) + #c.footprint * 4
		elseif strategy >= 4 then
			if adaptive then
				priority[it.uid] += Policy.priority(c, targets[c.id] == true, strategy)
			elseif c.id == "pyromancer_rod" then
				priority[it.uid] += 600
			elseif c.id == "meteor_spell" or c.id == "blizzard_spell" then
				priority[it.uid] += 450
			elseif c.healCoeff then
				priority[it.uid] += 270
			elseif c.mode == "Cooldown" and table.find(c.tags, "Staff") then
				priority[it.uid] += strategy == 5 and 130 or 25
			end
		end
	end
	table.sort(items, function(a, b)
		return priority[a.uid] > priority[b.uid] or (priority[a.uid] == priority[b.uid] and a.uid < b.uid)
	end)
	for _, it in items do
		local k = id(it)
		local best: any = nil
		local high = -math.huge
		local adj: any = {}
		for _, other in items do
			local result = combinations[k .. ":" .. id(other)]
			if result then
				adj[other.uid] = if partner[it.uid] == other.uid then 300 else -70
			end
		end
		for _, p in options(k, tier) do
			local score = 0
			local contact = 0
			local fits = true
			for _, cell in p.cells do
				if occ[cell] then
					fits = false
					break
				end
				if incoming[cell] then
					for _, s in incoming[cell] do
						score += match(s, k)
					end
				end
				for _, d in dirs do
					local other = occ[cell + d]
					if other then
						score += 0.05
						local bonus = adj[other.uid]
						if bonus and bonus > 0 then
							contact = bonus
						elseif bonus then
							score -= 20
						end
					end
				end
			end
			if fits then
				for _, z in p.sockets do
					local other = occ[p.base + z.d]
					if other then
						score += match(z.s, id(other))
					end
				end
				if strategy > 1 then
					score += p.open * 0.65
					-- Try a central anchor as well as the original corner packing.
					if strategy >= 3 then
						score -= 0.08 * (math.abs(p.x - 4) + math.abs(p.y - 3))
					end
				end
				score += contact
				if score > high then
					high = score
					best = p
				end
			end
		end
		it.inHoldingTray = not best
		if best then
			it.gridCol = best.x
			it.gridRow = best.y
			it.rotation = best.rot
			for _, cell in best.cells do
				occ[cell] = it
			end
			for _, z in best.sockets do
				local j = best.base + z.d
				incoming[j] = incoming[j] or {}
				table.insert(incoming[j], z.s)
			end
		else
			it.gridCol = 0
			it.gridRow = 0
		end
	end
end
-- Compare actual active sockets and locked recipes, without sampling combat RNG.
local function optimize(
	items: any,
	tier: any,
	need: any,
	targets: any,
	urgent: boolean,
	ratio: number,
	survival: boolean,
	caster: boolean?,
	tactics: any?
)
	local best, solution = nil, nil
	local high = -math.huge
	for strategy = 1, if caster then 5 else 3 do
		local trial: any = {}
		for i, it in items do
			trial[i] = table.clone(it)
		end
		arrange(trial, tier, if urgent then {} else need, targets, strategy)
		local syn = Solver.solve(trial, C.ById, tier, nil)
		local score = syn.activeSocketCount
		local seen: any = {}
		local byUid: any = {}
		for _, it in trial do
			local k = id(it)
			local c = C.get(k)
			byUid[it.uid] = c
			local eff = syn.statsByUid[it.uid]
			if it.inHoldingTray or not eff then
				continue
			end
			if (adaptive or caster) and c.mode == "TriggeredOnly" and c.damageCoeff and not eff.activatedBySocket then
				continue
			end
			if (caster or (tactics and tactics.heal)) and c.id == "purify_locket" and not targets[k] then
				score += 110
			end
			if targets[k] and not seen[k] then
				score += 120
				seen[k] = true
			end
			if c.mode == "TriggeredOnly" and c.damageCoeff and not eff.activatedBySocket then
				continue
			end
			local strength = power(c, ratio, survival)
			if tactics then
				strength += Policy.utility(tactics, c)
			end
			score += strength * (1 + eff.bonusDmgPct + eff.bonusCritPct + eff.bonusBlockPct) * eff.speedMult
			if eff.activatedBySocket then
				score += 18
			end
		end
		local castPairs: any = {}
		for _, link in syn.sockets do
			if not link.active then
				continue
			end
			local src = byUid[link.sourceUid]
			if link.role == "ListenHit" then
				score += 6
			elseif link.role == "ActivateTarget" then
				if adaptive or caster then
					local key = link.sourceUid .. "/" .. link.targetUid
					if castPairs[key] then
						continue
					end
					castPairs[key] = true
				end
				local spell = byUid[link.targetUid]
				score += power(spell, ratio, survival) * 100 / math.max(1, src.baseCooldownTicks)
			end
		end
		if not urgent then
			local pending = table.clone(need)
			for _, pair in Merge.findLockedPairs(trial, C.ById, nil) do
				if (pending[pair.resultId] or 0) > 0 then
					score += 100
					pending[pair.resultId] -= 1
				else
					score -= 20
				end
			end
		end
		if score > high then
			high = score
			best = trial
			solution = syn
		end
	end
	return best, solution
end
local function run(b: any, tier: any, seed: number, detail: boolean)
	local class = b.class
	local hero = ({ Warrior = "fighter", Ranger = "scout", Wizard = "apprentice" } :: any)[class]
	local kit: any = { heroId = hero, gear = {}, powers = {} }
	local items: any = Prep.pack(kit, tier)
	local attempts: { number } = {}
	local stats = {
		maxHp = tonumber(args[5]) or 1800,
		totalAtk = tonumber(args[6]) or 120,
		initialBlock = 150,
		bonusCritChance = 0.08,
		bonusCritDmg = 0,
		dmgReduction = 0,
		additionalDmg = 0,
		finalDmgMult = 1,
	}
	local shop: any = {}
	local n = #items
	local function uid()
		n += 1
		return "it_" .. n
	end
	local gold, hearts, round = 8, 3, 1
	local targets: any = {}
	for _, t in b.layout do
		targets[t[1]] = true
	end
	local res: any = {
		seed = seed,
		clear = false,
		spent = 0,
		sell_gold = 0,
		gold_left = 0,
		round_gold = 0,
		policy = if adaptive then "Test E · Adaptive" else "Test E",
		hero_passive = false,
		reroll = 0,
		merges = 0,
		peak = 0,
		first = {},
		fights = 0,
		history = if detail then {} else nil,
	}
	while true do
		local cfg = Chapter.getRound(round)
		local final = round == Chapter.TotalRounds
		local survival = hearts == 1
		local urgent = final or survival
		local w = Chapter.getShopWeights(round)
		local log = {}
		local function note(s: string)
			if detail then
				table.insert(log, s)
			end
		end
		if final then
			res.allIn = (res.allIn or 0) + 1
			note("All-in · round 12")
		elseif survival then
			res.survival = (res.survival or 0) + 1
			note("Survival · last heart")
		end
		local rolls = 0
		attempts[round] = (attempts[round] or 0) + 1
		local attempt = attempts[round]
		local combatSeed = Trial.seed(seed, round, attempt, 0, 0, 3)
		local openingGold = gold
		local oldSell, oldSpent, oldRoll = res.sell_gold, res.spent, res.reroll
		local function draw()
			for i = 1, 4 do
				if shop[i] and shop[i].locked then
					continue
				end
				local rng = RNG.new(Trial.seed(seed, round, attempt, rolls, i, 1))
				local r = rng:nextInt() % 100
				local rarity = if r < w.Common
					then "Common"
					elseif r < w.Common + w.Uncommon then "Uncommon"
					elseif r < w.Common + w.Uncommon + w.Rare then "Rare"
					else "Epic"
				local group = rng:nextFloat() * 100
				local k = C.pick(class, rarity, group, rng:nextInt())
				local price = C.get(k).basePrice
				if RNG.new(Trial.seed(seed, round, attempt, rolls, i, 2)):chance(0.12) then
					price = math.max(1, math.floor(price / 2))
				end
				shop[i] = { k = k, price = price }
			end
			if detail then
				local names = {}
				for _, slot in shop do
					table.insert(names, name(slot.k) .. " " .. slot.price .. "G")
				end
				note("Shop · " .. table.concat(names, " / "))
			end
		end
		local tactics = if adaptive then Policy.plan(encounters, round, hearts, items, targets) else nil
		local committed: any = {}
		local sustain = if tactics
			then tactics.heal
			else (experiment == "sustain" or experiment == "shop") and targets.pyromancer_rod and round >= 7
		if tactics and tactics.boss then
			note("Prepare · boss ahead")
		end
		if tactics and sustain then
			note("Support goal · " .. name("purify_locket"))
		end
		local need, used = goals(b, items, sustain)
		-- Re-evaluate after deferred merges. Never sell a live caster or its spell.
		local protected: any = {}
		for _, link in Solver.solve(items, C.ById, tier, nil).sockets do
			if link.active and link.targetUid then
				local weight = if link.role == "ActivateTarget" then 100 elseif link.role == "ListenHit" then 12 else 4
				for _, u in { link.sourceUid, link.targetUid } do
					protected[u] = (protected[u] or 0) + weight
				end
			end
		end
		for i = #items, 1, -1 do
			local it = items[i]
			local k = id(it)
			if it.rested then
				it.rested = nil
				if (used[k] or 0) > 0 then
					used[k] -= 1
				end
				note("Return to pool · " .. name(k))
			elseif (used[k] or 0) > 0 then
				used[k] -= 1
			elseif
				round > 2
				and not protected[it.uid]
				and (it.inHoldingTray or (not urgent and C.get(k).mode ~= "Cooldown" and not targets[k]))
			then
				local value = math.max(1, math.floor(it.actualPaidPrice / 2))
				gold += value
				res.sell_gold += value
				table.remove(items, i)
				note("Sell " .. name(k) .. " +" .. value .. "G")
			end
		end
		draw()
		local supportBought = false
		if urgent then
			items = optimize(
				items,
				tier,
				need,
				targets,
				true,
				stats.maxHp / stats.totalAtk,
				survival,
				tactics and tactics.cast,
				tactics
			)
		end
		local ratio = stats.maxHp / stats.totalAtk
		local function value(c: any)
			local rate = power(c, ratio, survival)
			if tactics then
				rate += Policy.utility(tactics, c)
			end
			if c.mode == "Cooldown" and c.damageCoeff then
				rate += 3 / c.baseCooldownTicks * 20
			end
			if c.id == "ember_cinder" then
				rate += 4
			end
			if c.id == "iron_whetstone" or c.id == "quick_crystal" then
				rate += 1.5
			end
			return rate
		end
		while true do
			need = goals(b, items, sustain)
			local board = if urgent then Trial.board(items, targets, protected, value) else nil
			local plan = nil
			local support = nil
			local supportScore = 0
			local pick = nil
			local high = 0
			for _, slot in shop do
				slot.locked = false
				if slot.sold then
					continue
				end
				if urgent then
					local c = C.get(slot.k)
					local size = #c.footprint
					if slot.price <= gold then
						local offer = Trial.offer(board, options(slot.k, tier), value(c))
						if not offer then
							continue
						end
						local score = offer.gain / math.sqrt(size * slot.price)
						if c.mode == "TriggeredOnly" and (c.damageCoeff or 0) > 0 then
							local casts = 0
							for _, it in items do
								local owned = C.get(id(it))
								if owned.mode == "TriggeredOnly" and owned.damageCoeff then
									casts -= 1
								end
								for _, s in owned.sockets or {} do
									if s.role == "ActivateTarget" then
										casts += 1
									end
								end
							end
							if casts <= 0 then
								score = 0
							end
						end
						if score > high then
							high = score
							pick = slot
							plan = offer
						end
					end
					continue
				end
				if not need[slot.k] then
					local cfgItem = C.get(slot.k)
					if
						not supportBought
						and gold - slot.price >= 6
						and #items < 14
						and cfgItem.mode == "Cooldown"
						and (
							cfgItem.damageCoeff
							or (tactics and tactics.defend and (cfgItem.healCoeff or cfgItem.blockCoeff))
						)
					then
						local efficiency = value(cfgItem) / math.sqrt(#cfgItem.footprint * slot.price)
						if efficiency > supportScore then
							supportScore = efficiency
							support = slot
						end
					end
					continue
				end
				local score = 10 - slot.price
				if tactics and sustain and (slot.k == "red_flask" or slot.k == "quick_crystal") then
					score -= 2
				end
				for _, it in items do
					local result = combinations[slot.k .. ":" .. id(it)]
					if result and need[result] then
						score += 20
						break
					end
				end
				if slot.price > gold then
					slot.locked = true
				elseif score > high then
					pick = slot
					high = score
				end
			end
			pick = pick or support
			if pick then
				if plan then
					for _, old in plan.remove do
						local refund = math.max(1, math.floor(old.actualPaidPrice / 2))
						gold += refund
						res.sell_gold += refund
						table.remove(items, assert(table.find(items, old), "missing sale"))
						protected[old.uid] = nil
						note("Upgrade · sell " .. name(id(old)) .. " +" .. refund .. "G")
					end
				end
				if not need[pick.k] then
					supportBought = true
				end
				gold -= pick.price
				res.spent += pick.price
				pick.sold = true
				table.insert(items, {
					uid = uid(),
					configId = pick.k,
					actualPaidPrice = pick.price,
					isPermanentGear = false,
					inHoldingTray = plan == nil,
					gridCol = if plan then plan.position.x else 0,
					gridRow = if plan then plan.position.y else 0,
					rotation = if plan then plan.position.rot else 0,
				})
				if plan then
					local bought = items[#items]
					protected[bought.uid] = 100
					committed[bought.uid] = true
					note("Place " .. name(pick.k) .. " at " .. bought.gridCol .. "," .. bought.gridRow)
				end
				note("Buy " .. name(pick.k) .. " −" .. pick.price .. "G")
			else
				local cost = 1 + math.floor(rolls / 10)
				local missing = false
				for k in need do
					if not recipes[k] then
						missing = true
						break
					end
				end
				if urgent then
					if gold <= cost then
						break
					end
				elseif not missing or gold - cost < 3 or rolls >= 6 then
					break
				end
				gold -= cost
				res.reroll += cost
				rolls += 1
				note("Reroll −" .. cost .. "G")
				draw()
			end
		end
		for _, slot in shop do
			if slot.locked then
				note("Lock " .. name(slot.k))
			end
		end
		local syn: any
		local focus = experiment
			and ((targets.pyromancer_rod and round == 10) or (targets.juggernaut_plate and round == 9))
		local tune = experiment
			and experiment ~= "control"
			and experiment ~= "shop"
			and (focus or ((experiment == "extended" or sustain) and targets.pyromancer_rod and round >= 10))
		local candidate, solution = optimize(
			items,
			tier,
			need,
			targets,
			urgent,
			ratio,
			survival,
			if tactics then tactics.cast else tune and targets.pyromancer_rod,
			tactics
		)
		if urgent and not Trial.keepsActive(items, candidate) then
			syn = Solver.solve(items, C.ById, tier, nil)
		else
			items = candidate
			syn = solution
		end
		if not knockoutOnly and tactics and Policy.shouldRest(tactics, items, targets, syn, attempt, hearts) then
			Policy.rest(items, targets, committed, note)
			syn = Solver.solve(items, C.ById, tier, nil)
		elseif tune and targets.juggernaut_plate and cfg.timeoutPolicy == "SurviveToWin" then
			-- Keep a single main attacker against a reactive board.
			for _, it in items do
				local c = C.get(id(it))
				if
					not it.inHoldingTray
					and c.damageCoeff
					and c.id ~= "spiral_lance"
					and not (urgent and protected[it.uid] == 100)
				then
					it.inHoldingTray = true
					it.rested = if experiment == "restore" then true else nil
					it.gridCol = 0
					it.gridRow = 0
				end
			end
			syn = Solver.solve(items, C.ById, tier, nil)
		end
		if focus then
			local info: any =
				{ attempt = attempt, seed = combatSeed, inventory = {}, attackers = 0, dead = 0, lit = 0, rod = 0 }
			for _, it in items do
				local k = id(it)
				table.insert(info.inventory, k)
				if it.inHoldingTray then
					continue
				end
				local c = C.get(k)
				if k == "purify_locket" then
					info.heal = true
				end
				if c.mode == "Cooldown" and c.damageCoeff then
					info.attackers += 1
				end
				if k == "meteor_spell" or k == "blizzard_spell" then
					if syn.statsByUid[it.uid].activatedBySocket then
						info.lit += 1
					else
						info.dead += 1
					end
				end
			end
			table.sort(info.inventory)
			local paired: any = {}
			for _, link in syn.sockets do
				if link.active and link.role == "ActivateTarget" then
					local key = link.sourceUid .. "/" .. link.targetUid
					if paired[key] then
						info.rod += 1
					end
					paired[key] = true
				end
			end
			res.probes = res.probes or {}
			table.insert(res.probes, info)
		end
		assert(gold == 8 + res.round_gold + res.sell_gold - res.spent - res.reroll and gold >= 0, "Gold mismatch")
		res.links = (res.links or 0) + syn.activeSocketCount
		local names: any = {}
		for _, it in items do
			local c = C.get(id(it))
			if detail then
				names[it.uid] = c.name
			end
			if not it.inHoldingTray and c.mode == "TriggeredOnly" and c.damageCoeff then
				res.spells = (res.spells or 0) + 1
				if syn.statsByUid[it.uid].activatedBySocket then
					res.lit = (res.lit or 0) + 1
				end
			end
		end
		if detail then
			for _, link in syn.sockets do
				if link.active then
					note(link.role .. " · " .. names[link.sourceUid] .. " → " .. names[link.targetUid])
				end
			end
		end
		if final then
			res.finalGold = gold
		end
		local active = 0
		local counted: any = {}
		local bag = {}
		for _, it in items do
			if not it.inHoldingTray and targets[id(it)] and not counted[id(it)] then
				counted[id(it)] = true
				active += 1
				res.first[id(it)] = res.first[id(it)] or round
			end
			if detail then
				local cells = {}
				if not it.inHoldingTray then
					for _, cell in Grid.getOccupiedCells(C.get(id(it)).footprint, it.rotation, it.gridCol, it.gridRow) do
						table.insert(cells, (cell.row - 1) * 8 + cell.col)
					end
				end
				table.insert(bag, { name = name(id(it)), cells = cells, goal = targets[id(it)] == true })
			end
		end
		res.peak = math.max(res.peak, active)
		res.fights += 1
		local p =
			Board.compile({ id = hero, isPlayer = true, stats = stats, items = items, configs = C.ById, tierId = tier })
		-- Test E isolates class items without hero powers.
		local enemyStats = Chapter.enemyStats(round, stats.totalAtk)
		if lab then
			enemyStats.maxHp = math.max(1, math.round(enemyStats.maxHp * (tonumber(args[9]) or 100) / 100))
			enemyStats.totalAtk = math.max(1, math.round(enemyStats.totalAtk * (tonumber(args[10]) or 100) / 100))
		end
		local e = Board.compile({
			id = cfg.enemyName,
			isPlayer = false,
			stats = enemyStats,
			items = cfg.enemyItems,
			configs = C.ById,
			tierId = "Legendary",
			isEnemyGrid = true,
		})
		local out = Combat.simulate(p, e, { seed = combatSeed, timeoutPolicy = cfg.timeoutPolicy, recordLog = lab })
		local fight: any = out.result
		if knockoutOnly and fight.endReason ~= "KO" then
			fight.winner = "Enemy"
			fight.endReason = "TimeoutLoss"
		end
		if lab then
			res.stages = res.stages or {}
			table.insert(res.stages, Lab.measure(out, p, e, round, active, syn.activeSocketCount, hearts))
		end
		local win = fight.winner == "Player"
		local pairsLocked = Merge.findLockedPairs(items, C.ById, nil)
		local merged = Merge.executeMerges(items, pairsLocked, C.ById, tier, uid)
		items = merged.items
		res.merges += merged.mergedCount
		for _, pair in pairsLocked do
			note("Merge → " .. name(pair.resultId))
		end
		if not win then
			hearts -= 1
		end
		if detail then
			table.insert(res.history, {
				round = round,
				enemy = cfg.enemyName,
				win = win,
				gold = gold,
				opening_gold = openingGold,
				sell_gold = res.sell_gold - oldSell,
				buy_gold = res.spent - oldSpent,
				reroll_gold = res.reroll - oldRoll,
				combat_seed = combatSeed,
				hearts = hearts,
				active = active,
				links = syn.activeSocketCount,
				log = log,
				bag = bag,
				seconds = fight.endTick / 20,
				reason = fight.endReason,
			})
		end
		if hearts == 0 or (win and round == 12) then
			res.gold_left = gold
			res.clear = win
			res.round = round
			res.hearts = hearts
			break
		end
		res.round_gold += Chapter.getRoundGold(round)
		gold += Chapter.getRoundGold(round)
		if win then
			round += 1
		end
	end
	return res
end

if args[1] == "monsters" then
	for _, cfg in Chapter.Rounds do
		emit(Lab.describe(cfg))
	end
	return
end
for i, b in builds do
	assert(b.class == "Warrior" or b.class == "Ranger" or b.class == "Wizard", "Missing class for " .. b.name)
	local names: any = {}
	for _, t in b.layout do
		local class = C.get(t[1]).heroClass
		assert(class == "Neutral" or class == b.class, "Build class mismatch: " .. b.name)
		names[t[1]] = name(t[1])
	end
	if args[1] == "list" then
		emit({ index = i, name = b.name, class = b.class, targets = names })
	elseif args[1] == "0" or i == tonumber(args[1]) then
		for _, tier in { "Base", "Rare", "Legendary" } do
			if args[2] == "All" or tier == args[2] then
				local start = tonumber(args[4]) or 1
				for j = 0, (tonumber(args[3]) or 1) - 1 do
					local result = run(b, tier, start + j, args[7] == "1")
					result.index = i
					result.tier = tier
					emit(result)
				end
			end
		end
	end
end
