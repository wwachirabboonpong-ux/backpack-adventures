--!strict
-- Decisions depend only on the current inventory, published encounter loadouts
-- and remaining hearts. No access to the shop stream, combat seeds or outcomes.
local C = require("../src/Shared/Configs/ItemCatalog")
local Solver = require("../src/Shared/Engine/SynergySolver")
local Policy = {}

function Policy.caster(c: any): boolean
	for _, s in c.sockets or {} do
		if s.role == "ActivateTarget" then
			return true
		end
	end
	return false
end

local function stacks(c: any, key: string)
	local result = 0
	for _, e in c.effects or {} do
		if e.status == key then
			result += e.stacks
		end
	end
	return result
end

local function scout(cfg: any)
	local syn = Solver.solve(cfg.enemyItems, C.ById, "Legendary", nil)
	local incoming, poison, spikes, armor, recovery = 0, 0, 0, 0, 0
	for _, it in cfg.enemyItems do
		local c = C.get(it.configId)
		local eff = syn.statsByUid[it.uid]
		if c.mode ~= "TriggeredOnly" or eff.activatedBySocket then
			incoming += c.damageCoeff or 0
			poison += stacks(c, "Poison")
			spikes += stacks(c, "Spike")
			armor += c.blockCoeff or 0
			recovery += stacks(c, "Vamp") + stacks(c, "Regen")
		end
	end
	for _, link in syn.sockets do
		if link.active and link.role == "ListenHit" then
			for _, it in cfg.enemyItems do
				if it.uid == link.sourceUid then
					local reaction = C.get(it.configId).sockets[link.socketIndex].reaction
					if reaction and reaction.status == "Spike" then
						spikes += reaction.stacks
					end
				end
			end
		end
	end
	return {
		poison = poison,
		spikes = spikes,
		armor = armor,
		recovery = recovery,
		hold = cfg.timeoutPolicy == "SurviveToWin" and incoming == 0 and spikes > 0,
		boss = cfg.isBoss or cfg.isMiniBoss,
	}
end

function Policy.scout(rounds: any)
	local result = {}
	for i, cfg in rounds do
		result[i] = scout(cfg)
	end
	return result
end

function Policy.plan(stages: any, round: number, hearts: number, items: any, targets: any)
	local enemy = stages[round]
	local nextBoss = false
	local attrition = false
	for j = round, math.min(round + 2, #stages) do
		local foe = stages[j]
		if foe.boss then
			nextBoss = true
		end
		if foe.poison > 0 or foe.recovery > 0 then
			attrition = true
		end
	end
	local spell, wand, healing, coreHeal = false, false, false, false
	for k in targets do
		local c = C.get(k)
		if c.healCoeff then
			coreHeal = true
		end
	end
	for _, it in items do
		local c = C.get(it.configId)
		if c.mode == "TriggeredOnly" and c.damageCoeff and targets[c.id] then
			spell = true
		end
		if Policy.caster(c) and targets[c.id] then
			wand = true
		end
		if c.healCoeff and stacks(c, "Regen") > 0 and c.cleanseHealReduce then
			healing = true
		end
	end
	local wantsHeal = not coreHeal and (attrition or healing or hearts == 1)
	return {
		hold = enemy.hold,
		enemy = enemy,
		boss = nextBoss,
		heal = wantsHeal,
		cast = spell and wand,
		defend = hearts == 1 or enemy.poison > 0 or nextBoss,
	}
end

function Policy.priority(c: any, core: boolean, strategy: number): number
	if core and Policy.caster(c) then
		return 600
	end
	if core and c.mode == "TriggeredOnly" and c.damageCoeff then
		return 450
	end
	if c.healCoeff then
		return 270
	end
	if Policy.caster(c) then
		return if strategy == 5 then 130 else 25
	end
	return 0
end

function Policy.utility(plan: any, c: any): number
	local bonus = 0
	if plan.defend then
		bonus += (c.healCoeff or 0) * 25 + (c.blockCoeff or 0) * 0.4 + stacks(c, "Regen") * 0.55
	end
	if plan.boss or plan.enemy.armor > 0 then
		if c.piercing then
			bonus += 2
		end
		bonus += stacks(c, "HealReduce") * 0.4
	end
	if plan.enemy.recovery > 0 then
		bonus += stacks(c, "Bleed") * 0.5
	end
	return bonus
end

-- Against a passive counter board, avoid feeding on-hit reactions. Keep one
-- core weapon when available. Do not displace a newly committed urgent buy.
function Policy.shouldRest(plan: any, items: any, targets: any, syn: any, attempt: number, hearts: number): boolean
	if not plan.hold then
		return false
	end
	if attempt > 1 or hearts == 1 then
		return true
	end
	-- Burn chains shorten the fight, while Vamp can pay for repeated counter hits.
	-- Only count active core attacks and spells with a working caster.
	local hits, burn, vamp, pierce = 0, 0, 0, 0
	for _, it in items do
		if it.inHoldingTray then
			continue
		end
		local c = C.get(it.configId)
		if c.mode == "TriggeredOnly" and not syn.statsByUid[it.uid].activatedBySocket then
			continue
		end
		if c.damageCoeff and targets[c.id] then
			hits += 1
			if c.piercing then
				pierce += 1
			end
		end
		burn += stacks(c, "Burn")
		vamp += stacks(c, "Vamp")
	end
	return hits < 2 or (burn == 0 and vamp == 0 and pierce < 2)
end

function Policy.rest(items: any, targets: any, committed: any, note: any)
	local main = nil
	local best = -1
	for _, it in items do
		local c = C.get(it.configId)
		if not it.inHoldingTray and c.damageCoeff and c.mode == "Cooldown" and targets[c.id] then
			local value = c.damageCoeff * c.baseAccuracy
			if value > best then
				main = it
				best = value
			end
		end
	end
	for _, it in items do
		local c = C.get(it.configId)
		if not it.inHoldingTray and it ~= main and c.damageCoeff and not committed[it.uid] then
			it.inHoldingTray = true
			it.gridCol = 0
			it.gridRow = 0
			it.rested = true
			note("Rest vs counter · " .. c.name)
		end
	end
end
return table.freeze(Policy)
