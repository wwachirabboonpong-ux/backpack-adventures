--!strict
-- Exported types for deterministic integer-tick Combat Engine (v3.5).

export type TimeoutPolicy = "DefeatAt35s" | "SurviveToWin" | "CompareHPPercent" | "SuddenDeathTo60s"

export type StatusKey =
	"Poison"
	| "Burn"
	| "Spike"
	| "Vamp"
	| "Regen"
	| "Swift"
	| "Freeze"
	| "Dodge"
	| "Focus"
	| "Agility"
	| "HealReduce"
	| "Seal"
	| "Stun"
	| "Bleed"

export type LethalSaveEffect = {
	source: "Hero" | "Pet" | "Item",
	rowMajorIndex: number,
	restoreHpPct: number,
	grantInvincibleTicks: number,
	used: boolean,
}

export type CombatantStats = {
	maxHp: number,
	totalAtk: number,
	initialBlock: number,
	bonusCritChance: number,
	bonusCritDmg: number,
	dmgReduction: number,
	additionalDmg: number,
	finalDmgMult: number,
}

export type CompiledStatusOnHit = {
	status: StatusKey,
	stacks: number,
	target: "Self" | "Enemy",
}

export type CompiledItem = {
	uid: string,
	configId: string,
	rowMajorIndex: number, -- 1..48 (player) or 1..30 (enemy 6x5) deterministic loop order
	mode: string,
	baseCooldownTicks: number,
	targetCharge: number,
	charge: number,
	icdRemaining: number,
	nextTriggerTick: number?,
	hastePct: number,
	bonusDmgPct: number,
	bonusCritPct: number,
	baseAccuracy: number,
	alwaysHits: boolean,
	damageCoeff: number,
	blockCoeff: number,
	healCoeff: number,
	piercing: boolean,
	statusOnHit: CompiledStatusOnHit?,
	triggerTick: number?,
	triggeredOnce: boolean,
	isWeapon: boolean,
	isSpell: boolean?,
	isPermanentGear: boolean,
	activeSkillTier: number?,
	activeSkillMode: string?,
	activeSkillCooldownTicks: number?,
	activeSkillGaugeRequired: number?,
	activeSkillGauge: number,
	activeSkillCharge: number,
	activatedBySocket: boolean,
	activateTargetUids: { string },
	effects: { CompiledStatusOnHit },
	reactions: { CompiledStatusOnHit },
	cleanseBleed: boolean?,
	cleanseHealReduce: boolean?,
}

export type CombatantState = {
	powers: { [string]: boolean }?,
	id: string,
	isPlayer: boolean,
	cp: number,
	stats: CombatantStats,
	hp: number,
	block: number,
	waterdropCushion: number,
	bleedCap: number,
	invincibleTicks: number,
	weaponImmuneTicks: number,
	statuses: { [StatusKey]: number },
	spikeProcsInBucket: number,
	lethalEffects: { LethalSaveEffect }, -- Pre-sorted: Hero -> Pet -> Row-Major 1..48
	lethalTriggered: boolean,
	berserkSkillUsed: boolean,
	items: { CompiledItem }, -- Strictly ordered by rowMajorIndex ascending
}

export type CombatResult = {
	winner: "Player" | "Enemy",
	endTick: number,
	endReason: "KO" | "SurviveToWin" | "CompareHPPercent" | "HardCap" | "TimeoutLoss",
	playerHpRemaining: number,
	enemyHpRemaining: number,
	berserkEntered: boolean,
}

return table.freeze({})
