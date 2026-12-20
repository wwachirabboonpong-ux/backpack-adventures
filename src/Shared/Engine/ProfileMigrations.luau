--!strict
-- Pure-Luau Profile schema versioning, migrations (v1 -> v2 -> v3), and FIFO Ring Buffers.
-- Zero Roblox globals so headless Lune tests can validate all migrations.

local Deck = require("./DeckMigration")
local Bags = require("../Configs/BackpackTiers")
local ProfileTypes = require("../Types/ProfileTypes")

type PlayerProfile = ProfileTypes.PlayerProfile

local ProfileMigrations = {
	CURRENT_SCHEMA_VERSION = 5,
	MATCH_BUFFER_CAP = 50,
	PURCHASE_BUFFER_CAP = 100,
}

local function makeDefaultPresets()
	return {
		{
			heroId = "fighter",
			gearUids = {
				Weapon = "g_starter_wpn",
				Shield = "g_starter_shd",
			},
			petUids = { "p_starter_mimic" },
		},
		{
			heroId = "fighter",
			gearUids = {
				Weapon = "g_starter_wpn",
				Shield = "g_starter_shd",
			},
			petUids = { "p_starter_mimic" },
		},
	}
end

function ProfileMigrations.createDefaultProfile(nowSec: number): PlayerProfile
	return {
		schemaVersion = ProfileMigrations.CURRENT_SCHEMA_VERSION,
		gems = 500,
		coins = 1000,
		energy = 50,
		energyUpdatedAt = nowSec,
		monthlyCardExpiresAt = 0,
		lifetimeVipOwned = false,
		chapterFundOwned = false,
		speed3xUnlocked = false,
		bestChapter = 1,
		bestRound = 1,
		expeditionStartedAt = nowSec,
		quickExpeditionsUsedToday = 0,
		quickExpeditionDayKey = math.floor(nowSec / 86400),
		processedMatchIds = {},
		processedPurchaseIds = {},
		pendingMatch = nil,
		activePresetIndex = 1,
		presets = makeDefaultPresets(),
		unlockedBackpackTiers = {
			Warrior = "Base",
			Ranger = "Base",
			Wizard = "Base",
		},
		ownedHeroes = {
			fighter = {
				id = "fighter",
				stars = 0,
				shards = 50,
				skillLinks = {},
			},
		},
		gearSlotLevels = {
			Weapon = 1,
			Shield = 1,
			Ring1 = 1,
			Ring2 = 1,
			Glove1 = 1,
			Glove2 = 1,
		},
		gearInventory = {
			{
				uid = "g_starter_wpn",
				slot = "Weapon",
				name = "Iron Shortsword",
				grade = "Common",
				isSEpic = false,
				enhance = 0,
				atkBonus = 24,
				hpBonus = 0,
				blockBonus = 0,
			},
			{
				uid = "g_starter_shd",
				slot = "Shield",
				name = "Oak Buckler",
				grade = "Common",
				isSEpic = false,
				enhance = 0,
				atkBonus = 0,
				hpBonus = 110,
				blockBonus = 30,
			},
		},
		scrolls = {
			Common = 5,
			Uncommon = 2,
			Rare = 1,
			Epic = 0,
			Legendary = 0,
			Mythic = 0,
		},
		enhanceStones = 20,
		blueprints = 4,
		petTreats = 120,
		keys = {
			silver = 2,
			gold = 1,
			legendary = 0,
			special = 0,
			pet_egg = 1,
		},
		ownedPets = {
			{
				uid = "p_starter_mimic",
				petId = "mimic",
				level = 1,
				stars = 0,
			},
		},
		trainingLevels = {
			hp = 1,
			atk = 1,
			block = 1,
		},
		gachaPity = {
			legendary_chest = {
				pullsToEpic = 0,
				pullsToSEpic = 0,
				cumulativeSpecial = 0,
			},
			special_chest = {
				pullsToEpic = 0,
				pullsToSEpic = 0,
				cumulativeSpecial = 0,
			},
		},
		dailyPoints = 20,
		weeklyPoints = 40,
		claimedQuests = {},
		redeemedCodes = {},
		attendance = {
			claimedDays = 0,
			lastClaimDayKey = 0,
		},
		mailbox = {
			{
				id = "mail_welcome",
				title = "Welcome Gift",
				body = "Starter supplies for Chapter 1!",
				gems = 150,
				coins = 500,
				energy = 10,
				claimed = false,
				createdAt = nowSec,
			},
		},
		-- Phase 5 defaults (Schema v4)
		arenaRating = 1000,
		arenaTokens = 120,
		arenaTickets = 5,
		arenaDayKey = math.floor(nowSec / 86400),
		towerFloor = 1,
		towerTickets = 10,
		towerDayKey = math.floor(nowSec / 86400),
		dungeonEntries = {
			stones_crypt = 2,
			blueprint_vault = 2,
			treat_meadow = 2,
		},
		dungeonCleared = {
			stones_crypt = 0,
			blueprint_vault = 0,
			treat_meadow = 0,
		},
		dungeonDayKey = math.floor(nowSec / 86400),
		rushPoints = {
			arena_rush = 0,
			tower_rush = 0,
			blessing_rush = 0,
		},
		claimedRushMilestones = {},
		classGems = 40,
		sealStones = 6,
		blessingLevel = 1,
		blessingXp = 0,
		heroBlessings = {},
		holyFire = 2,
		discoveredCodexIds = {
			training_blade = true,
			oak_buckler = true,
			iron_whetstone = true,
			heavy_club = true,
			thorn_fang = true,
			short_bow = true,
		},
		claimedCodexSets = {},
		shadowBanned = false,
		-- Phase 6 defaults (Schema v5)
		artifactPity = 0,
		artifactRushPulls = 0,
		artifactRushClaimed = false,
		ownedArtifacts = {},
		equippedArtifactId = nil,
		epicScrap = 0,
		legendaryPrototypes = 0,
		auraLevels = {
			aura_fury = 1,
			aura_bastion = 1,
			aura_precision = 1,
		},
		skinTokens = 40,
		ownedSkins = {},
		equippedSkinId = nil,
		endlessFloor = 1,
		nextUidCounter = 10,
	}
end

local function fillMissing(target: { [string]: any }, defaults: { [string]: any })
	for k, v in defaults do
		if target[k] == nil then
			if typeof(v) == "table" then
				local copy: { [string]: any } = {}
				fillMissing(copy, v)
				target[k] = copy
			else
				target[k] = v
			end
		elseif typeof(v) == "table" and typeof(target[k]) == "table" and #v == 0 then
			fillMissing(target[k], v)
		end
	end
end

function ProfileMigrations.migrate(rawProfile: any, nowSec: number): PlayerProfile
	local defaults = ProfileMigrations.createDefaultProfile(nowSec)
	if typeof(rawProfile) ~= "table" then
		return defaults
	end

	local p = rawProfile :: { [string]: any }
	local version = tonumber(p.schemaVersion) or 1

	-- v1 -> v2: rename legacy stamina fields, ensure ring buffers & presets
	if version < 2 then
		if p.energy == nil and typeof(p.stamina) == "number" then
			p.energy = p.stamina
			p.stamina = nil
		end
		if p.processedMatchIds == nil then
			p.processedMatchIds = {}
		end
		if p.processedPurchaseIds == nil then
			p.processedPurchaseIds = {}
		end
		if p.presets == nil then
			p.presets = defaults.presets
		end
		p.schemaVersion = 2
	end

	-- v2 -> v3: add meta RPG, gacha pity, attendance, mailbox, monthly card expiry
	if version < 3 then
		if p.monthlyCardExpiresAt == nil then
			p.monthlyCardExpiresAt = 0
		end
		if p.expeditionStartedAt == nil then
			p.expeditionStartedAt = nowSec
		end
		fillMissing(p, defaults :: any)
		p.schemaVersion = 3
	end

	-- v3 -> v4: add Phase 5 competitive modes, Dragon's Blessing, Rankings, Codex
	if version < 4 then
		fillMissing(p, defaults :: any)
		p.schemaVersion = 4
	end

	-- v4 -> v5: add Phase 6 Endgame (Artifacts & Pray, Crafting, Auras LV.80, Skins, Endless Tower)
	if version < 5 then
		fillMissing(p, defaults :: any)
		p.schemaVersion = 5
	end

	-- Final safety backfill for any missing optional field
	fillMissing(p, defaults :: any)
	for _, class in { "Warrior", "Ranger", "Wizard" } do
		p.unlockedBackpackTiers[class] = Bags.fromSave(p.unlockedBackpackTiers[class])
	end
	local discoveries = {}
	for id, unlocked in p.discoveredCodexIds do
		if unlocked then
			discoveries[Deck.id(id)] = true
		end
	end
	p.discoveredCodexIds = discoveries
	for _, preset in p.presets do
		for i, id in preset.supplies or {} do
			preset.supplies[i] = Deck.id(id)
		end
		if preset.tier ~= nil then
			preset.tier = Bags.fromSave(preset.tier)
		end
	end
	if p.chapterFundOwned == nil then
		p.chapterFundOwned = false
	end
	p.schemaVersion = ProfileMigrations.CURRENT_SCHEMA_VERSION

	-- Trim ring buffers if corrupted/oversized
	while #p.processedMatchIds > ProfileMigrations.MATCH_BUFFER_CAP do
		table.remove(p.processedMatchIds, 1)
	end
	while #p.processedPurchaseIds > ProfileMigrations.PURCHASE_BUFFER_CAP do
		table.remove(p.processedPurchaseIds, 1)
	end

	return p :: PlayerProfile
end

function ProfileMigrations.hasInRingBuffer(buffer: { string }, id: string): boolean
	for i = 1, #buffer do
		if buffer[i] == id then
			return true
		end
	end
	return false
end

function ProfileMigrations.pushRingBuffer(buffer: { string }, id: string, cap: number): boolean
	if ProfileMigrations.hasInRingBuffer(buffer, id) then
		return false
	end
	table.insert(buffer, id)
	while #buffer > cap do
		table.remove(buffer, 1)
	end
	return true
end

return table.freeze(ProfileMigrations)
