--!strict
local Log = require("../src/Shared/Engine/EventLogCodec")
local C = require("../src/Shared/Configs/ItemCatalog")
local Solver = require("../src/Shared/Engine/SynergySolver")
local Balance = require("../src/Shared/Configs/MonsterBalance")
local Lab = {}
function Lab.describe(cfg: any)
	local syn = Solver.solve(cfg.enemyItems, C.ById, "Legendary", nil)
	local items, links, names = {}, {}, {}
	for _, it in cfg.enemyItems do
		local name = C.get(it.configId).name
		names[it.uid] = name
		table.insert(items, name)
	end
	for _, s in syn.sockets do
		if s.active then
			table.insert(links, names[s.sourceUid] .. " → " .. names[s.targetUid] .. " (" .. s.role .. ")")
		end
	end
	return {
		round = cfg.round,
		name = cfg.enemyName,
		stats = Balance.stages[cfg.round],
		items = items,
		links = links,
		policy = cfg.timeoutPolicy,
	}
end
function Lab.measure(out: any, p: any, e: any, round: number, active: number, links: number, hearts: number)
	local sides = { p, e }
	local records: any = {}
	local slots: any = { {}, {} }
	for i, c in sides do
		records[i] = { damage = 0, ehp = c.stats.maxHp + c.stats.initialBlock, fires = 0, casts = 0, reactions = 0 }
		for _, item in c.items do
			slots[i][item.rowMajorIndex] = item
		end
	end
	local cause = ""
	local lastHit = 0
	local fight = out.result
	for _, v in Log.decode(out.replayBuffer).events do
		local i = v.actorSide
		local r = records[i]
		local item = slots[i][v.sourceSlot]
		if v.eventType == Log.EventType.ItemFire then
			r.fires += 1
			if item and item.activatedBySocket and C.get(item.configId).mode == "TriggeredOnly" then
				r.casts += 1
			end
		elseif v.eventType == Log.EventType.StatusApply and item then
			for _, reaction in item.reactions do
				if Log.StatusId[reaction.status] == v.meta and reaction.stacks == v.value then
					r.reactions += 1
					break
				end
			end
		elseif v.eventType == Log.EventType.BlockGain or v.eventType == Log.EventType.Heal then
			r.ehp += v.value
		elseif v.eventType == Log.EventType.Damage then
			r.damage += v.value
			if bit32.band(v.flags, 4) == 0 then
				lastHit = i
			end
			if i == 2 and v.hpAfter == 0 and cause == "" then
				if bit32.band(v.flags, 4) ~= 0 then
					cause = if v.sourceSlot == 0 then "Poison" elseif lastHit == i then "Burn" else "Spike"
				else
					cause = if item then C.get(item.configId).name else "Direct"
				end
			end
		end
	end
	return {
		round = round,
		seconds = fight.endTick / 20,
		win = fight.winner == "Player",
		reason = fight.endReason,
		cause = cause,
		hearts = hearts,
		active = active,
		links = links,
		berserk = fight.berserkEntered,
		player = records[1],
		enemy = records[2],
		dr = e.stats.dmgReduction,
		hp = e.stats.maxHp,
		atk = e.stats.totalAtk,
	}
end
return Lab
