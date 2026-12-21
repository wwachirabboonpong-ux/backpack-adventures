--!strict
-- Pure-Luau deterministic Integer-Tick Combat Simulator (v3.5, Wiki & Patch-Verified).
-- 1 Tick = 50ms | ICD = 3 | Periodic = 40 | Round = 600 | Berserk = 400 | Hard Cap = 1200.
-- ZERO pairs(), ZERO float time drift, Patch 1.34.0 Damage Order, Patch 1.39.0 Lethal Order.

local Constants = require("../Constants")
local CombatTypes = require("../Types/CombatTypes")
local DeterministicRng = require("./DeterministicRng")
local EventLogCodec = require("./EventLogCodec")

type CombatantState = CombatTypes.CombatantState
type CompiledItem = CombatTypes.CompiledItem
type CombatResult = CombatTypes.CombatResult
type StatusKey = CombatTypes.StatusKey
type TimeoutPolicy = CombatTypes.TimeoutPolicy

export type SimulationOptions = {
	seed: number,
	timeoutPolicy: TimeoutPolicy?,
	recordLog: boolean?,
}

export type SimulationOutput = {
	result: CombatResult,
	replayBuffer: buffer?,
}

local EventType = EventLogCodec.EventType
local StatusId = EventLogCodec.StatusId

local FLAG_CRIT = 1
local FLAG_PIERCING = 2
local FLAG_STATUS_PROC = 4

local function sideId(c: CombatantState): number
	return if c.isPlayer then 1 else 2
end

local function safeNum(n: number): number
	if n ~= n or n == math.huge or n == -math.huge then
		return 0
	end
	return n
end

local function berserkMultiplier(tick: number): number
	if tick < Constants.BERSERK_START_TICKS then
		return 1.0
	end
	local steps = 1 + math.floor((tick - Constants.BERSERK_START_TICKS) / Constants.PERIODIC_BUCKET_TICKS)
	return 1.0 + 0.15 * steps
end

local function healReduceRatio(c: CombatantState): number
	return math.min(0.80, (c.statuses.HealReduce or 0) * 0.01)
end

local function buildItemMap(c: CombatantState): { [string]: CompiledItem }
	local map: { [string]: CompiledItem } = {}
	for i = 1, #c.items do
		map[c.items[i].uid] = c.items[i]
	end
	return map
end

local CombatSimulator = {}

-- Exposed helper so unit tests can assert Patch 1.34.0 damage math directly.
function CombatSimulator.computePatch134Damage(
	totalAtk: number,
	coeff: number,
	bonusDmgPct: number,
	critMult: number,
	additionalDmg: number,
	finalDmgMult: number,
	berserkMult: number,
	dmgReduction: number
): number
	local baseHit = totalAtk * coeff * (1 + bonusDmgPct) * critMult
	local scaled = (baseHit + additionalDmg) * finalDmgMult * berserkMult
	local drFloor = math.max(0.25, 1 - dmgReduction)
	return math.max(0, math.round(safeNum(scaled * drFloor)))
end

function CombatSimulator.getBerserkMultiplier(tick: number): number
	return berserkMultiplier(tick)
end

function CombatSimulator.simulate(
	player: CombatantState,
	enemy: CombatantState,
	options: SimulationOptions
): SimulationOutput
	local seed = options.seed
	local timeoutPolicy: TimeoutPolicy = options.timeoutPolicy or "SuddenDeathTo60s"
	local recordLog = if options.recordLog ~= nil then options.recordLog else true

	local rng = DeterministicRng.new(seed)
	local writer = if recordLog then EventLogCodec.createWriter(seed) else nil

	local playerItemsByUid = buildItemMap(player)
	local enemyItemsByUid = buildItemMap(enemy)

	local maxTicks = if timeoutPolicy == "DefeatAt35s"
		then Constants.ADVENTURE_TIMER_TICKS
		elseif timeoutPolicy == "SuddenDeathTo60s" then Constants.HARD_MAX_BATTLE_TICKS
		else Constants.ROUND_TIMER_TICKS

	local actionsThisTick = 0
	local function has(actor: CombatantState, id: string): boolean
		return actor.powers ~= nil and actor.powers[id] == true
	end
	local currentTick = 0
	local berserkEntered = false

	local function pushEvent(
		eventType: number,
		actor: CombatantState,
		slot: number,
		flags: number,
		meta: number,
		value: number,
		targetHp: number,
		targetBlock: number
	)
		if writer ~= nil then
			writer:push(currentTick, eventType, sideId(actor), slot, flags, meta, value, targetHp, targetBlock)
		end
	end

	local function checkLethal(target: CombatantState)
		if target.hp > 0 then
			return
		end
		-- Patch 1.39.0: Resolve lethal save effects ONCE per lethal event in priority order
		-- (Hero -> Pet -> Row-Major Items 1..48).
		for i = 1, #target.lethalEffects do
			local eff = target.lethalEffects[i]
			if not eff.used then
				eff.used = true
				target.lethalTriggered = true
				target.hp = math.max(1, math.round(target.stats.maxHp * eff.restoreHpPct))
				if eff.grantInvincibleTicks > target.invincibleTicks then
					target.invincibleTicks = eff.grantInvincibleTicks
				end
				pushEvent(EventType.LethalSave, target, eff.rowMajorIndex, 0, 0, target.hp, target.hp, target.block)
				return
			end
		end
		target.hp = 0
	end

	local function applyHealing(target: CombatantState, rawAmount: number, sourceSlot: number, isProc: boolean)
		if rawAmount <= 0 or target.hp <= 0 then
			return
		end
		local reduced = math.round(safeNum(rawAmount * (1 - healReduceRatio(target))))
		if reduced <= 0 then
			return
		end
		-- Phase 6 [Bleed] & HP Cap: healing cleanses [Bleed] cap first before restoring HP
		if target.bleedCap < target.stats.maxHp then
			local cleanse = math.min(reduced, target.stats.maxHp - target.bleedCap)
			target.bleedCap += cleanse
			reduced -= cleanse
			if target.bleedCap >= target.stats.maxHp then
				target.statuses.Bleed = 0
			end
		end
		local maxAllowed = math.min(target.stats.maxHp, target.bleedCap)
		local before = target.hp
		target.hp = math.min(maxAllowed, target.hp + reduced)
		local actual = math.max(0, target.hp - before)
		if actual > 0 then
			pushEvent(
				EventType.Heal,
				target,
				sourceSlot,
				if isProc then FLAG_STATUS_PROC else 0,
				0,
				actual,
				target.hp,
				target.block
			)
		end
	end

	local function applyDamage(
		attacker: CombatantState,
		defender: CombatantState,
		amount: number,
		sourceSlot: number,
		isCrit: boolean,
		piercing: boolean,
		isWeaponHit: boolean,
		isStatusProc: boolean
	): number
		if amount <= 0 or defender.hp <= 0 then
			return 0
		end
		local dmg = math.floor(safeNum(amount))
		if defender.invincibleTicks > 0 then
			dmg = 0
		elseif isWeaponHit and defender.weaponImmuneTicks > 0 then
			dmg = 1
		end
		if dmg <= 0 then
			return 0
		end

		-- Absorption Order: Waterdrop Cushion -> Block (bypassed if piercing) -> HP
		local remaining = dmg
		if defender.waterdropCushion > 0 then
			local absorbed = math.min(defender.waterdropCushion, remaining)
			defender.waterdropCushion -= absorbed
			remaining -= absorbed
		end
		if remaining > 0 and not piercing and defender.block > 0 then
			local absorbed = math.min(defender.block, remaining)
			defender.block -= absorbed
			remaining -= absorbed
		end
		if remaining > 0 then
			defender.hp = math.max(0, defender.hp - remaining)
			-- Phase 6 [Bleed]: lost HP converts partially into a locked HP Cap (cleansable by healing)
			local bleedStacks = defender.statuses.Bleed or 0
			if bleedStacks > 0 and defender.hp > 0 then
				local lockRatio = math.min(0.80, bleedStacks * 0.05)
				local capDrop = math.min(remaining, math.round(remaining * lockRatio))
				defender.bleedCap = math.max(math.max(1, defender.hp), defender.bleedCap - capDrop)
			end
		end

		local flags = 0
		if isCrit then
			flags += FLAG_CRIT
		end
		if piercing then
			flags += FLAG_PIERCING
		end
		if isStatusProc then
			flags += FLAG_STATUS_PROC
		end
		pushEvent(EventType.Damage, attacker, sourceSlot, flags, 0, dmg, defender.hp, defender.block)

		if defender.hp <= 0 then
			checkLethal(defender)
		end
		return dmg
	end

	local function applyStatus(
		target: CombatantState,
		actor: CombatantState,
		status: StatusKey,
		stacks: number,
		slot: number
	)
		if stacks <= 0 then
			return
		end
		target.statuses[status] = (target.statuses[status] or 0) + stacks
		pushEvent(
			EventType.StatusApply,
			actor,
			slot,
			FLAG_STATUS_PROC,
			StatusId[status] or 0,
			stacks,
			target.hp,
			target.block
		)
	end

	local function triggerItem(
		actor: CombatantState,
		opponent: CombatantState,
		item: CompiledItem,
		itemsByUid: { [string]: CompiledItem },
		chainDepth: number
	)
		if actor.hp <= 0 or opponent.hp <= 0 then
			return
		end
		if chainDepth > Constants.MAX_CHAIN_DEPTH or actionsThisTick >= Constants.MAX_ACTIONS_PER_TICK then
			return
		end
		actionsThisTick += 1
		pushEvent(EventType.ItemFire, actor, item.rowMajorIndex, 0, 0, 1, opponent.hp, opponent.block)

		local mBerserk = berserkMultiplier(currentTick)

		-- Block gain
		if item.blockCoeff > 0 then
			local blockGain = math.max(
				0,
				math.round(
					safeNum(actor.stats.totalAtk * item.blockCoeff * (if has(actor, "ironclad") then 1.08 else 1))
				)
			)
			actor.block += blockGain
			pushEvent(EventType.BlockGain, actor, item.rowMajorIndex, 0, 0, blockGain, actor.hp, actor.block)
		end

		if item.cleanseBleed then
			actor.bleedCap = actor.stats.maxHp
			actor.statuses.Bleed = 0
		end
		if item.cleanseHealReduce then
			actor.statuses.HealReduce = 0
		end
		-- Heal gain
		if item.healCoeff > 0 then
			local healRaw = actor.stats.maxHp * item.healCoeff
			applyHealing(actor, healRaw, item.rowMajorIndex, false)
		end

		local landed = true
		-- Direct attack
		if item.damageCoeff > 0 then
			local focusBonus = (actor.statuses.Focus or 0) * 0.01
			local dodgePenalty = (opponent.statuses.Dodge or 0) * 0.01
			local agilityPenalty = (opponent.statuses.Agility or 0) * 0.01
			local hitProb = math.clamp(item.baseAccuracy + focusBonus - dodgePenalty - agilityPenalty, 0.15, 1.00)

			local hit = item.alwaysHits or rng:chance(hitProb)
			if not hit then
				landed = false
				pushEvent(EventType.Miss, actor, item.rowMajorIndex, 0, 0, 0, opponent.hp, opponent.block)
			else
				local critChance = math.clamp(actor.stats.bonusCritChance + item.bonusCritPct, 0, 1)
				local isCrit = rng:chance(critChance)
				local critMult = if isCrit then (2.0 + actor.stats.bonusCritDmg) else 1.0

				local final = actor.stats.finalDmgMult
				if has(actor, "berserker") and actor.hp * 2 < actor.stats.maxHp then
					final *= 1.10
				end
				if item.isSpell and has(actor, "void_caller") then
					final *= 1.08
				end
				local rawDmg = CombatSimulator.computePatch134Damage(
					actor.stats.totalAtk,
					item.damageCoeff,
					item.bonusDmgPct,
					critMult,
					actor.stats.additionalDmg,
					final,
					mBerserk,
					opponent.stats.dmgReduction
				)
				applyDamage(actor, opponent, rawDmg, item.rowMajorIndex, isCrit, item.piercing, item.isWeapon, false)

				if has(actor, "warlord") then
					applyStatus(actor, actor, "Spike", 3, item.rowMajorIndex)
				end
				if has(actor, "night_stalker") and actor.powers then
					actor.powers.night_stalker = false
					applyStatus(opponent, actor, "Bleed", 2, item.rowMajorIndex)
				end
				if isCrit then
					if item.isWeapon and has(actor, "venom_archer") then
						applyStatus(opponent, actor, "Poison", 2, item.rowMajorIndex)
					end
					if has(actor, "crimson_knight") then
						applyStatus(opponent, actor, "Bleed", 2, item.rowMajorIndex)
					end
					if item.isSpell and has(actor, "storm_weaver") then
						applyStatus(opponent, actor, "Burn", 2, item.rowMajorIndex)
					end
				end

				-- On-Hit Status (Vamp 50%, non-consuming)
				local vampStacks = actor.statuses.Vamp or 0
				if vampStacks > 0 and actor.hp > 0 and rng:chance(0.50) then
					applyHealing(actor, actor.stats.maxHp * 0.01 * vampStacks, item.rowMajorIndex, true)
				end

				-- On-Attacked Status: Burn (50%, non-consuming, scaled by mBerserk)
				local burnStacks = opponent.statuses.Burn or 0
				if burnStacks > 0 and opponent.hp > 0 and rng:chance(0.50) then
					local burnDmg = math.round(safeNum(actor.stats.totalAtk * 0.10 * burnStacks * mBerserk))
					applyDamage(actor, opponent, burnDmg, item.rowMajorIndex, false, false, false, true)
				end

				-- On-Attacked Status: Spike (50%, non-consuming, MAX 5 procs per 40-tick bucket)
				local spikeStacks = opponent.statuses.Spike or 0
				if
					spikeStacks > 0
					and actor.hp > 0
					and opponent.spikeProcsInBucket < Constants.SPIKE_MAX_PROCS_PER_BUCKET
					and rng:chance(0.50)
				then
					opponent.spikeProcsInBucket += 1
					local spikeDmg = math.round(safeNum(opponent.stats.totalAtk * 0.10 * spikeStacks * mBerserk))
					applyDamage(opponent, actor, spikeDmg, item.rowMajorIndex, false, false, false, true)
				end

				-- Each connected ListenHit socket contributes its own reaction.
				for oi = 1, #opponent.items do
					local listener = opponent.items[oi]
					for j = 1, #listener.reactions do
						local reaction = listener.reactions[j]
						applyStatus(
							if reaction.target == "Self" then opponent else actor,
							opponent,
							reaction.status,
							reaction.stacks,
							listener.rowMajorIndex
						)
					end
				end
				-- Charge GaugeCharge Gear Active Skill on weapon hit
				if item.activeSkillMode == "GaugeCharge" and item.activeSkillGaugeRequired ~= nil then
					item.activeSkillGauge += 1
					if item.activeSkillGauge >= item.activeSkillGaugeRequired then
						item.activeSkillGauge = 0
						local burstDmg = math.round(rawDmg * (1 + (item.activeSkillTier or 1) / 6))
						applyDamage(actor, opponent, burstDmg, item.rowMajorIndex, false, true, false, false)
					end
				end
			end
		end

		-- Keep the deck order for mixed self and enemy effects.
		for i = 1, #item.effects do
			local effect = item.effects[i]
			if landed or effect.target == "Self" then
				applyStatus(
					if effect.target == "Self" then actor else opponent,
					actor,
					effect.status,
					effect.stacks,
					item.rowMajorIndex
				)
			end
		end
		-- Gear status
		if item.statusOnHit ~= nil then
			local dest = if item.statusOnHit.target == "Self" then actor else opponent
			applyStatus(dest, actor, item.statusOnHit.status, item.statusOnHit.stacks, item.rowMajorIndex)
		end

		-- Fire chained ActivateTarget items (e.g., Staff -> Energy Bolt)
		for t = 1, #item.activateTargetUids do
			local targetItem = itemsByUid[item.activateTargetUids[t]]
			if targetItem ~= nil and currentTick >= (targetItem.nextTriggerTick or 0) then
				targetItem.nextTriggerTick = currentTick + Constants.ICD_TICKS
				triggerItem(actor, opponent, targetItem, itemsByUid, chainDepth + 1)
			end
		end
	end

	local function processPeriodic(c: CombatantState, opp: CombatantState)
		if has(c, "pyromancer") then
			applyStatus(opp, c, "Burn", 2, 0)
		end
		if has(c, "butterfly") then
			applyStatus(c, c, "Regen", 3, 0)
		end
		c.spikeProcsInBucket = 0
		if c.hp <= 0 then
			return
		end
		-- Poison: every 40 ticks, 0.10 * oppATK * N_poison; DOUBLES (x2) in Berserk (no mBerserk double-dip)
		local poisonStacks = c.statuses.Poison or 0
		if poisonStacks > 0 then
			local poisonMult = if currentTick >= Constants.BERSERK_START_TICKS then 2 else 1
			local poisonDmg = math.round(safeNum(opp.stats.totalAtk * 0.10 * poisonStacks * poisonMult))
			applyDamage(opp, c, poisonDmg, 0, false, false, false, true)
		end
		-- Regen: every 40 ticks, 0.01 * maxHP * N_regen * (1 - R_heal)
		local regenStacks = c.statuses.Regen or 0
		if regenStacks > 0 and c.hp > 0 then
			applyHealing(c, c.stats.maxHp * 0.01 * regenStacks, 0, true)
		end
	end

	local function decrementTimers(c: CombatantState)
		if c.statuses.Seal > 0 then
			c.statuses.Seal -= 1
		end
		if c.statuses.Stun > 0 then
			c.statuses.Stun -= 1
		end
		if c.invincibleTicks > 0 then
			c.invincibleTicks -= 1
		end
		if c.weaponImmuneTicks > 0 then
			c.weaponImmuneTicks -= 1
		end
	end

	local function stepCombatant(
		actor: CombatantState,
		opponent: CombatantState,
		itemsByUid: { [string]: CompiledItem }
	)
		if actor.hp <= 0 or opponent.hp <= 0 then
			return
		end
		local isStunned = actor.statuses.Stun > 0
		local isSealed = actor.statuses.Seal > 0

		for i = 1, #actor.items do
			if actor.hp <= 0 or opponent.hp <= 0 then
				break
			end
			local item = actor.items[i]

			-- TimedOnce
			if item.mode == "TimedOnce" and not item.triggeredOnce and item.triggerTick == currentTick then
				item.triggeredOnce = true
				triggerItem(actor, opponent, item, itemsByUid, 1)
			end

			-- Cooldown items (with Cooldown Carryover + ICD 3-tick gate)
			if item.mode == "Cooldown" and not isStunned and (not item.isWeapon or not isSealed) then
				item.icdRemaining = math.max(0, item.icdRemaining - 1)
				local sMult = math.clamp(
					1 + 0.01 * (actor.statuses.Swift or 0) - 0.01 * (actor.statuses.Freeze or 0) + item.hastePct,
					0.20,
					5.00
				)
				item.charge += math.round(Constants.CHARGE_SCALE * sMult)
				if item.charge >= item.targetCharge then
					if item.icdRemaining == 0 then
						item.charge = math.min(item.targetCharge - 1, item.charge - item.targetCharge)
						item.icdRemaining = Constants.ICD_TICKS
						triggerItem(actor, opponent, item, itemsByUid, 1)
					else
						item.charge = item.targetCharge
					end
				end
			end

			-- Gear Active Skill: TimeCooldown mode
			if item.activeSkillMode == "TimeCooldown" and item.activeSkillCooldownTicks ~= nil and not isStunned then
				item.activeSkillCharge += 1
				if item.activeSkillCharge >= item.activeSkillCooldownTicks then
					item.activeSkillCharge = 0
					triggerItem(actor, opponent, item, itemsByUid, 1)
				end
			end
		end
	end

	local function startPowers(c: CombatantState, opp: CombatantState)
		if has(c, "windrunner") then
			applyStatus(c, c, "Swift", 6, 0)
		end
		if has(c, "chrono_sage") then
			applyStatus(c, c, "Swift", 8, 0)
		end
		if has(c, "frost_mage") then
			applyStatus(opp, c, "Freeze", 3, 0)
		end
		if has(c, "tracker") then
			applyStatus(c, c, "Focus", 6, 0)
		end
		if has(c, "plague_hunter") then
			applyStatus(opp, c, "Poison", 3, 0)
		end
		if has(c, "acolyte") then
			applyStatus(c, c, "Regen", 2, 0)
		end
		if has(c, "blood_mage") then
			applyStatus(c, c, "Vamp", 2, 0)
			applyStatus(opp, c, "Bleed", 1, 0)
		end
		if has(c, "wolf") then
			applyStatus(c, c, "Spike", 4, 0)
		end
		if has(c, "firefox") then
			applyStatus(opp, c, "Burn", 4, 0)
		end
	end
	local function paladinShield(c: CombatantState)
		if has(c, "paladin") then
			local gain = math.round(c.stats.maxHp * 0.12)
			c.block += gain
			pushEvent(EventType.BlockGain, c, 0, 0, 0, gain, c.hp, c.block)
		end
	end
	startPowers(player, enemy)
	startPowers(enemy, player)
	-- Tick 0: StartOfBattle items in Row-Major order (Player -> Enemy)
	currentTick = 0
	for i = 1, #player.items do
		if player.items[i].mode == "StartOfBattle" then
			triggerItem(player, enemy, player.items[i], playerItemsByUid, 1)
		end
	end
	for i = 1, #enemy.items do
		if enemy.items[i].mode == "StartOfBattle" then
			triggerItem(enemy, player, enemy.items[i], enemyItemsByUid, 1)
		end
	end

	local endTick = 0
	local endReason: "KO" | "SurviveToWin" | "CompareHPPercent" | "HardCap" | "TimeoutLoss" = "KO"
	local winner: "Player" | "Enemy" = "Player"

	-- Main Integer-Tick Loop (1..maxTicks)
	for tick = 1, maxTicks do
		currentTick = tick
		endTick = tick
		actionsThisTick = 0

		if tick == Constants.BERSERK_START_TICKS then
			berserkEntered = true
			paladinShield(player)
			paladinShield(enemy)
			pushEvent(EventType.BerserkEnter, player, 0, 0, 0, 1, player.hp, player.block)
			-- Trigger BerserkTrigger Gear Active Skills once
			if not player.berserkSkillUsed then
				player.berserkSkillUsed = true
				for i = 1, #player.items do
					if player.items[i].activeSkillMode == "BerserkTrigger" then
						triggerItem(player, enemy, player.items[i], playerItemsByUid, 1)
					end
				end
			end
			if not enemy.berserkSkillUsed then
				enemy.berserkSkillUsed = true
				for i = 1, #enemy.items do
					if enemy.items[i].activeSkillMode == "BerserkTrigger" then
						triggerItem(enemy, player, enemy.items[i], enemyItemsByUid, 1)
					end
				end
			end
		end

		if tick % Constants.PERIODIC_BUCKET_TICKS == 0 then
			processPeriodic(player, enemy)
			processPeriodic(enemy, player)
		end

		decrementTimers(player)
		decrementTimers(enemy)

		if player.hp <= 0 or enemy.hp <= 0 then
			winner = if player.hp > 0 then "Player" else "Enemy"
			endReason = "KO"
			break
		end

		-- Deterministic initiative alternation: odd ticks Player first, even ticks Enemy first.
		if tick % 2 == 1 then
			stepCombatant(player, enemy, playerItemsByUid)
			if enemy.hp > 0 and player.hp > 0 then
				stepCombatant(enemy, player, enemyItemsByUid)
			end
		else
			stepCombatant(enemy, player, enemyItemsByUid)
			if player.hp > 0 and enemy.hp > 0 then
				stepCombatant(player, enemy, playerItemsByUid)
			end
		end

		if player.hp <= 0 or enemy.hp <= 0 then
			winner = if player.hp > 0 then "Player" else "Enemy"
			endReason = "KO"
			break
		end
	end

	-- Timeout resolution if neither combatant was KO'd.
	if player.hp > 0 and enemy.hp > 0 then
		if timeoutPolicy == "DefeatAt35s" then
			winner = "Enemy"
			endReason = "TimeoutLoss"
		elseif timeoutPolicy == "SurviveToWin" then
			winner = "Player"
			endReason = "SurviveToWin"
		else
			local playerPct = player.hp / math.max(1, player.stats.maxHp)
			local enemyPct = enemy.hp / math.max(1, enemy.stats.maxHp)
			winner = if playerPct >= enemyPct then "Player" else "Enemy"
			endReason = if timeoutPolicy == "SuddenDeathTo60s" then "HardCap" else "CompareHPPercent"
		end
	end

	pushEvent(EventType.BattleEnd, if winner == "Player" then player else enemy, 0, 0, 0, endTick, player.hp, enemy.hp)

	local replayBuf = if writer ~= nil then writer:finalize(winner, endTick, endReason, berserkEntered) else nil

	return {
		result = {
			winner = winner,
			endTick = endTick,
			endReason = endReason,
			playerHpRemaining = player.hp,
			enemyHpRemaining = enemy.hp,
			berserkEntered = berserkEntered,
		},
		replayBuffer = replayBuf,
	}
end

return table.freeze(CombatSimulator)
