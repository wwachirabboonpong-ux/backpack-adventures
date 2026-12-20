--!strict
-- Exported types for Multi-Place Type B persistence (Lobby Write Authority / SubPlace Read-Only).
-- Keep free of Roblox globals so headless Lune tests can require this module.

export type PendingMatch = {
	token: string,
	cost: number,
	time: number,
}

export type RunGear = { slot: string, configId: string, tier: number? }
export type RunLoadout = {
	supplies: { string }?,
	unlockedTier: string?,
	heroId: string,
	powers: { [string]: boolean },
	pets: { string },
	gear: { RunGear },
	skillTierBonus: number,
	maxHp: number,
	totalAtk: number,
	initialBlock: number,
	crit: number,
	tier: string,
	presetIndex: number,
}
export type ActiveRunState = {
	loadout: RunLoadout?,
	phoenixArmed: boolean?,
	matchId: string,
	isPractice: boolean?,
	nextUidCounter: number?,
	pendingOutcome: ("Victory" | "Defeat" | "Abandon")?,
	userId: number,
	chapterId: number,
	round: number,
	hearts: number,
	gold: number,
	rerollCount: number,
	tierId: string?,
	petEnergy: number?,
	reviveUsed: boolean?,
	reviveGemsSpent: number?,
	rngState: number?,
	items: { any }?,
	shopSlots: { any }?,
	discoveredIds: { string }?,
	updatedAt: number,
}

export type MatchSnapshot = {
	loadout: RunLoadout?,
	token: string,
	userId: number, -- Must be verified against player.UserId in SubPlace
	chapterId: number,
	round: number,
	heroId: string,
	backpackTier: string,
	presetIndex: number,
	isPractice: boolean?,
	baseMaxHp: number?,
	baseTotalAtk: number?,
	baseInitialBlock: number?,
	bonusCritChance: number?,
	gemsBalance: number?,
	speed3xUnlocked: boolean?,
	isResume: boolean?,
	resumeState: ActiveRunState?,
	status: "PENDING" | "CONSUMED",
	createdAt: number,
}

export type LoadoutPreset = {
	supplies: { string }?,
	tier: string?,
	heroId: string,
	gearUids: { [string]: string }, -- GearSlotName -> gear uid
	petUids: { string },
}

export type OwnedHero = {
	id: string,
	stars: number, -- 0..9
	shards: number,
	skillLinks: { string }, -- unlocked at 4★ and 8★ (same class only)
}

export type GearItem = {
	uid: string,
	slot: string, -- Weapon | Shield | Ring1 | Ring2 | Glove1 | Glove2
	name: string,
	grade: string, -- Common | Uncommon | Rare | Epic | Legendary | Mythic
	isSEpic: boolean,
	enhance: number, -- +level stored per item, resettable to same-grade scroll
	atkBonus: number,
	hpBonus: number,
	blockBonus: number,
}

export type OwnedPet = {
	uid: string,
	petId: string,
	level: number, -- 1..100
	stars: number,
}

export type MailboxEntry = {
	id: string,
	title: string,
	body: string,
	gems: number,
	coins: number,
	energy: number,
	claimed: boolean,
	createdAt: number,
}

export type TrainingLevels = {
	hp: number, -- 1..1500
	atk: number, -- 1..1500
	block: number, -- 1..1500
}

export type GachaPityState = {
	pullsToEpic: number,
	pullsToSEpic: number,
	cumulativeSpecial: number,
}

export type AttendanceState = {
	claimedDays: number,
	lastClaimDayKey: number,
}

-- Phase 5: Dragon's Blessing (Lv.1-9, 5 slots, 3 presets/hero)
export type BlessingSlot = {
	stat: string, -- "atk" | "hp" | "block" | "pctAtk" | "pctHp" | "critChance"
	value: number,
	rarity: string, -- "Common" | "Rare" | "Epic" | "Legendary"
	locked: boolean,
}

export type BlessingPreset = {
	slots: { BlessingSlot }, -- length 5
}

export type HeroBlessingState = {
	activePreset: number, -- 1..3
	presets: { BlessingPreset }, -- length 3
}

-- Phase 5: Server-Minted Async PvP Arena Snapshot
export type ArenaSnapshot = {
	snapshotId: string,
	userId: number,
	displayName: string,
	heroId: string,
	rating: number,
	cp: number,
	maxHp: number,
	totalAtk: number,
	initialBlock: number,
	tierId: string,
	items: { any }?,
	updatedAt: number,
}

-- Phase 5: First Clear Rankings + Top 100 Inspect + Shadow-Ban
export type RankingEntry = {
	userId: number,
	displayName: string,
	heroId: string,
	bestChapter: number,
	bestRound: number,
	towerFloor: number,
	cp: number,
	shadowBanned: boolean,
	clearedAt: number,
}

-- Phase 6: Artifacts (★1-10) & Skins (0★-5★ + Quest->Reward)
export type OwnedArtifact = {
	id: string,
	unlocked: boolean,
	stars: number, -- 0..10
	shards: number,
}

export type OwnedSkin = {
	id: string,
	unlocked: boolean,
	stars: number, -- 0..5
	questProgress: number,
	questClaimed: boolean,
}

export type PlayerProfile = {
	schemaVersion: number,
	gems: number,
	coins: number,
	energy: number,
	energyUpdatedAt: number,
	monthlyCardExpiresAt: number,
	lifetimeVipOwned: boolean,
	chapterFundOwned: boolean,
	speed3xUnlocked: boolean,
	bestChapter: number,
	bestRound: number,
	expeditionStartedAt: number,
	quickExpeditionsUsedToday: number,
	quickExpeditionDayKey: number,
	processedMatchIds: { string }, -- Ring buffer capped at 50 entries
	processedPurchaseIds: { string }, -- Idempotent ProcessReceipt buffer capped at 100 entries
	pendingMatch: PendingMatch?,
	activePresetIndex: number,
	presets: { LoadoutPreset },
	unlockedBackpackTiers: { [string]: string }, -- classId -> BackpackTierId
	ownedHeroes: { [string]: OwnedHero },
	gearSlotLevels: { [string]: number }, -- Weapon/Shield/Ring1/Ring2/Glove1/Glove2 -> 1..100
	gearInventory: { GearItem },
	scrolls: { [string]: number }, -- grade -> count
	enhanceStones: number,
	blueprints: number,
	petTreats: number,
	keys: { [string]: number }, -- silver | gold | legendary | special | pet_egg
	ownedPets: { OwnedPet },
	trainingLevels: TrainingLevels,
	gachaPity: { [string]: GachaPityState },
	dailyPoints: number,
	weeklyPoints: number,
	claimedQuests: { [string]: boolean },
	redeemedCodes: { [string]: boolean },
	attendance: AttendanceState,
	mailbox: { MailboxEntry },
	-- Phase 5 fields (Schema v4)
	arenaRating: number,
	arenaTokens: number,
	arenaTickets: number,
	arenaDayKey: number,
	towerFloor: number, -- next floor to challenge (1..121; 121 = cleared all 120)
	towerTickets: number, -- daily cap 10, Boss x-10 adds +10 overflow allowed
	towerDayKey: number,
	dungeonEntries: { [string]: number }, -- dungeonId -> remaining attempts today
	dungeonCleared: { [string]: number }, -- dungeonId -> highest stage cleared
	dungeonDayKey: number,
	rushPoints: { [string]: number }, -- rushId -> points
	claimedRushMilestones: { [string]: boolean },
	classGems: number,
	sealStones: number,
	blessingLevel: number, -- 1..9
	blessingXp: number,
	heroBlessings: { [string]: HeroBlessingState }, -- heroId -> 3 presets
	holyFire: number,
	discoveredCodexIds: { [string]: boolean },
	claimedCodexSets: { [string]: boolean },
	shadowBanned: boolean,
	-- Phase 6 fields (Schema v5)
	artifactPity: number,
	artifactRushPulls: number,
	artifactRushClaimed: boolean,
	ownedArtifacts: { [string]: OwnedArtifact },
	equippedArtifactId: string?,
	epicScrap: number,
	legendaryPrototypes: number,
	auraLevels: { [string]: number },
	skinTokens: number,
	ownedSkins: { [string]: OwnedSkin },
	equippedSkinId: string?,
	endlessFloor: number,
	nextUidCounter: number,
}

return table.freeze({})
