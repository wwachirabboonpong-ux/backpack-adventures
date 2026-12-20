--!strict
-- Exported schema types for backpack items, sockets, and grid placement.

export type CellOffset = {
	col: number,
	row: number,
}

export type Rotation = number -- 0 | 90 | 180 | 270

export type CellState = "Unlocked" | "Locked_BackpackTier" | "OutOfBounds"

export type BackpackTierId = "Base" | "Rare" | "Legendary"

export type Rarity = "Common" | "Uncommon" | "Rare" | "Epic" | "Legendary" | "Mythic"

export type HeroClass = "Warrior" | "Ranger" | "Wizard" | "Neutral"

export type SocketRole = "ActivateTarget" | "BuffSelf" | "BuffTarget" | "ListenHit"

export type ItemMode = "Cooldown" | "TriggeredOnly" | "StartOfBattle" | "TimedOnce"

export type GearSkillMode = "TimeCooldown" | "GaugeCharge" | "BerserkTrigger"

export type StatusOnHitDef = { status: string, stacks: number, target: "Self" | "Enemy" }

export type SocketDef = {
	offset: CellOffset,
	requiredTags: { string },
	role: SocketRole,
	bonusBlockPct: number?,
	reaction: StatusOnHitDef?,
	bonusHastePct: number?,
	bonusDmgPct: number?,
	bonusCritPct: number?,
}

export type ActiveSkillDef = {
	mode: GearSkillMode,
	tier: number, -- 1..6 (mapped from Permanent Gear Grade)
	cooldownTicks: number?,
	gaugeRequired: number?,
	skillId: string,
}

export type ItemConfig = {
	id: string,
	name: string,
	heroClass: HeroClass,
	rarity: Rarity,
	basePrice: number,
	tier: string?,
	effects: { StatusOnHitDef }?,
	cleanseBleed: boolean?,
	cleanseHealReduce: boolean?,
	tags: { string },
	mode: ItemMode,
	baseCooldownTicks: number, -- 0 for TriggeredOnly
	baseAccuracy: number, -- 0.0..1.0
	alwaysHits: boolean?,
	damageCoeff: number?, -- k_item multiplier on TotalATK
	blockCoeff: number?, -- Block granted as TotalATK * blockCoeff
	healCoeff: number?, -- Heal granted as MaxHP * healCoeff
	statusOnHit: StatusOnHitDef?,
	piercing: boolean?,
	triggerTick: number?, -- For TimedOnce mode
	footprint: { CellOffset }, -- Normalized anchor at (0, 0)
	sockets: { SocketDef }?,
	activeSkill: ActiveSkillDef?,
	atlasKey: string?,
}

export type ItemInstance = {
	uid: string,
	configId: string,
	gridCol: number, -- 1..8 (0 if inside Side Storage / Overflow)
	gridRow: number, -- 1..6 (0 if inside Side Storage / Overflow)
	rotation: Rotation,
	actualPaidPrice: number, -- Anti-arbitrage sell base
	isPermanentGear: boolean,
	activeSkillTier: number?,
	inHoldingTray: boolean, -- true when resting in Free-Form Side Storage (inactive in combat)
	storageX: number?, -- Local virtual X inside Side Storage box
	storageY: number?, -- Local virtual Y inside Side Storage box
}

return table.freeze({})
