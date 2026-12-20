--!strict
-- Compiles backpack ItemInstances + SynergySolver sockets into deterministic CombatantState.
-- Zero Roblox API globals; zero pairs() in iteration; Row-Major ordering (1..48 / 1..30).

local Constants = require("../Constants")
local ItemSchema = require("../Types/ItemSchema")
local CombatTypes = require("../Types/CombatTypes")
local GridMath = require("./GridMath")
local SynergySolver = require("./SynergySolver")

type ItemConfig = ItemSchema.ItemConfig
type ItemInstance = ItemSchema.ItemInstance
type BackpackTierId = ItemSchema.BackpackTierId
type CombatantStats = CombatTypes.CombatantStats
type CompiledItem = CombatTypes.CompiledItem
type CombatantState = CombatTypes.CombatantState
type LethalSaveEffect = CombatTypes.LethalSaveEffect
type StatusKey = CombatTypes.StatusKey

export type CompileParams = {
	id: string,
	isPlayer: boolean,
	stats: CombatantStats,
	items: { ItemInstance },
	configs: { [string]: ItemConfig },
	tierId: BackpackTierId,
	isEnemyGrid: boolean?,
	skillTierBonus: number?,
	lethalEffects: { LethalSaveEffect }?,
}

local function hasTag(tags: { string }, target: string): boolean
	for i = 1, #tags do
		if tags[i] == target then
			return true
		end
	end
	return false
end

local function lethalSourceRank(source: "Hero" | "Pet" | "Item"): number
	if source == "Hero" then
		return 1
	elseif source == "Pet" then
		return 2
	end
	return 3
end

local BoardCompiler = {}

function BoardCompiler.computeCP(stats: CombatantStats, skillTierBonus: number?): number
	local base = 0.45 * stats.maxHp + 2.8 * stats.totalAtk + 0.60 * stats.initialBlock
	return math.round(base * (1 + (skillTierBonus or 0)))
end

function BoardCompiler.createEmptyStatuses(): { [StatusKey]: number }
	return {
		Poison = 0,
		Burn = 0,
		Spike = 0,
		Vamp = 0,
		Regen = 0,
		Swift = 0,
		Freeze = 0,
		Dodge = 0,
		Focus = 0,
		Agility = 0,
		HealReduce = 0,
		Seal = 0,
		Stun = 0,
		Bleed = 0,
	}
end

function BoardCompiler.compile(params: CompileParams): CombatantState
	local isEnemyGrid = params.isEnemyGrid == true
	local maxCols = if isEnemyGrid then Constants.ENEMY_GRID_COLS else Constants.GRID_MAX_COLS

	-- Enemy boards occupy a 6x5 subset of the full unlocked mask.
	local synergy =
		SynergySolver.solve(params.items, params.configs, if isEnemyGrid then "Legendary" else params.tierId, nil)

	local placed: { ItemInstance } = {}
	for i = 1, #params.items do
		local item = params.items[i]
		if not item.inHoldingTray then
			table.insert(placed, item)
		end
	end

	-- Strict Row-Major sorting (tie-break by uid).
	table.sort(placed, function(a: ItemInstance, b: ItemInstance): boolean
		local idxA = GridMath.toRowMajorIndex(a.gridCol, a.gridRow, maxCols)
		local idxB = GridMath.toRowMajorIndex(b.gridCol, b.gridRow, maxCols)
		if idxA ~= idxB then
			return idxA < idxB
		end
		return a.uid < b.uid
	end)

	local compiledItems: { CompiledItem } = table.create(#placed)
	local compiledByUid: { [string]: CompiledItem } = {}

	for i = 1, #placed do
		local item = placed[i]
		local config = params.configs[item.configId]
		if config ~= nil then
			local rowMajorIdx = GridMath.toRowMajorIndex(item.gridCol, item.gridRow, maxCols)
			local eff = if synergy ~= nil then synergy.statsByUid[item.uid] else nil
			local targetCharge =
				math.max(Constants.MIN_TARGET_CHARGE, config.baseCooldownTicks * Constants.CHARGE_SCALE)

			local statusDef = if config.statusOnHit ~= nil
				then {
					status = config.statusOnHit.status :: StatusKey,
					stacks = config.statusOnHit.stacks,
					target = config.statusOnHit.target,
				}
				else nil

			local activeSkill = config.activeSkill
			local compiled: CompiledItem = {
				uid = item.uid,
				configId = item.configId,
				rowMajorIndex = rowMajorIdx,
				mode = config.mode,
				baseCooldownTicks = config.baseCooldownTicks,
				targetCharge = targetCharge,
				charge = 0,
				icdRemaining = 0,
				hastePct = if eff ~= nil then eff.bonusHastePct else 0,
				bonusDmgPct = if eff ~= nil then eff.bonusDmgPct else 0,
				bonusCritPct = if eff ~= nil then eff.bonusCritPct else 0,
				baseAccuracy = config.baseAccuracy,
				alwaysHits = config.alwaysHits == true,
				damageCoeff = config.damageCoeff or 0,
				blockCoeff = (config.blockCoeff or 0) * (1 + (if eff then eff.bonusBlockPct else 0)),
				healCoeff = config.healCoeff or 0,
				piercing = config.piercing == true,
				statusOnHit = statusDef,
				triggerTick = config.triggerTick,
				triggeredOnce = false,
				isWeapon = hasTag(config.tags, "Weapon"),
				isPermanentGear = item.isPermanentGear,
				activeSkillTier = item.activeSkillTier,
				activeSkillMode = if activeSkill ~= nil then activeSkill.mode else nil,
				activeSkillCooldownTicks = if activeSkill ~= nil then activeSkill.cooldownTicks else nil,
				activeSkillGaugeRequired = if activeSkill ~= nil then activeSkill.gaugeRequired else nil,
				activeSkillGauge = 0,
				activeSkillCharge = 0,
				activatedBySocket = if eff ~= nil then eff.activatedBySocket else false,
				activateTargetUids = {},
				effects = {},
				reactions = {},
				cleanseBleed = config.cleanseBleed,
				cleanseHealReduce = config.cleanseHealReduce,
				isSpell = hasTag(config.tags, "Spell"),
			}
			for _, effect in config.effects or {} do
				table.insert(
					compiled.effects,
					{ status = effect.status :: StatusKey, stacks = effect.stacks, target = effect.target }
				)
			end
			table.insert(compiledItems, compiled)
			compiledByUid[item.uid] = compiled
		end
	end

	-- Wire ActivateTarget and ListenHit links deterministically from SynergySolver.
	if synergy ~= nil then
		for i = 1, #synergy.sockets do
			local sock = synergy.sockets[i]
			if sock.active and sock.targetUid ~= nil then
				local src = compiledByUid[sock.sourceUid]
				local tgt = compiledByUid[sock.targetUid]
				if src ~= nil and tgt ~= nil then
					if sock.role == "ActivateTarget" then
						table.insert(src.activateTargetUids, tgt.uid)
					elseif sock.role == "ListenHit" then
						local sockets = params.configs[src.configId].sockets
						local reaction = if sockets then sockets[sock.socketIndex].reaction else nil
						if reaction then
							local effect: CombatTypes.CompiledStatusOnHit = {
								status = reaction.status :: StatusKey,
								stacks = reaction.stacks,
								target = reaction.target,
							}
							table.insert(src.reactions, effect)
						end
					end
				end
			end
		end
	end

	-- Copy and sort lethal save effects in Patch 1.39.0 priority: Hero -> Pet -> Row-Major.
	local sortedLethal: { LethalSaveEffect } = {}
	if params.lethalEffects ~= nil then
		for i = 1, #params.lethalEffects do
			local e = params.lethalEffects[i]
			table.insert(sortedLethal, {
				source = e.source,
				rowMajorIndex = e.rowMajorIndex,
				restoreHpPct = e.restoreHpPct,
				grantInvincibleTicks = e.grantInvincibleTicks,
				used = false,
			})
		end
		table.sort(sortedLethal, function(a: LethalSaveEffect, b: LethalSaveEffect): boolean
			local ra = lethalSourceRank(a.source)
			local rb = lethalSourceRank(b.source)
			if ra ~= rb then
				return ra < rb
			end
			return a.rowMajorIndex < b.rowMajorIndex
		end)
	end

	local statsCopy: CombatantStats = {
		maxHp = math.max(1, params.stats.maxHp),
		totalAtk = math.max(0, params.stats.totalAtk),
		initialBlock = math.max(0, params.stats.initialBlock),
		bonusCritChance = params.stats.bonusCritChance,
		bonusCritDmg = params.stats.bonusCritDmg,
		dmgReduction = params.stats.dmgReduction,
		additionalDmg = params.stats.additionalDmg,
		finalDmgMult = if params.stats.finalDmgMult > 0 then params.stats.finalDmgMult else 1,
	}

	return {
		id = params.id,
		isPlayer = params.isPlayer,
		cp = BoardCompiler.computeCP(statsCopy, params.skillTierBonus),
		stats = statsCopy,
		hp = statsCopy.maxHp,
		block = statsCopy.initialBlock,
		waterdropCushion = 0,
		bleedCap = statsCopy.maxHp,
		invincibleTicks = 0,
		weaponImmuneTicks = 0,
		statuses = BoardCompiler.createEmptyStatuses(),
		spikeProcsInBucket = 0,
		lethalEffects = sortedLethal,
		lethalTriggered = false,
		berserkSkillUsed = false,
		items = compiledItems,
	}
end

return table.freeze(BoardCompiler)
