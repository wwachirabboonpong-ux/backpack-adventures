--!strict
-- Lobby Economy, Meta RPG, Gacha (Server PRNG + Pity 10/40), Promo/Attendance/Quest/Mail,
-- and Idempotent MarketplaceService.ProcessReceipt (Ring Buffer 100).

local MarketplaceService = game:GetService("MarketplaceService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MetaCatalog = require(Shared.Configs.MetaCatalog)
local ProfileTypes = require(Shared.Types.ProfileTypes)
local HandoffSecurity = require(Shared.Engine.HandoffSecurity)
local StaminaMath = require(Shared.Engine.StaminaMath)

local ProfileManager = require(script.Parent.ProfileManager)
local KillSwitchService = require(script.Parent.KillSwitchService)

type PlayerProfile = ProfileTypes.PlayerProfile
type GearItem = ProfileTypes.GearItem

export type ActionResult = {
	ok: boolean,
	message: string,
}

local PlayerMutex = require(Shared.Engine.PlayerMutex)
local EconomyService = {}

local function allocUid(profile: PlayerProfile, prefix: string): string
	profile.nextUidCounter += 1
	return prefix .. "_" .. tostring(profile.nextUidCounter)
end

local function isFiniteInt(n: any): boolean
	return typeof(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge and math.floor(n) == n
end

local function ensureReadWrite(player: Player): (PlayerProfile?, string?)
	local profile = ProfileManager.GetProfile(player)
	if profile == nil then
		return nil, "Profile not loaded"
	end
	if ProfileManager.IsReadOnly(player) then
		return nil, "Read-Only Safe Mode"
	end
	return profile, nil
end

local function getActivePreset(profile: PlayerProfile)
	return profile.presets[profile.activePresetIndex] or profile.presets[1]
end

local function findGearIndex(profile: PlayerProfile, uid: string): number?
	for i = 1, #profile.gearInventory do
		if profile.gearInventory[i].uid == uid then
			return i
		end
	end
	return nil
end

local function createRandomGear(profile: PlayerProfile, grade: string, isSEpic: boolean): GearItem
	local slots = MetaCatalog.GearSlots
	local slot = slots[math.random(1, #slots)]
	local isOffense = slot == "Weapon" or slot == "Glove1" or slot == "Glove2"
	local baseName = if isSEpic then "S-Relic " .. slot else grade .. " " .. slot
	return {
		uid = allocUid(profile, "g"),
		slot = slot,
		name = baseName,
		grade = grade,
		isSEpic = isSEpic,
		enhance = 0,
		atkBonus = if isOffense then 22 else 0,
		hpBonus = if not isOffense then 95 else 0,
		blockBonus = if slot == "Shield" then 28 else 0,
	}
end

local function rollGachaTier(chestDef: MetaCatalog.GachaChestDef): string
	local roll = math.random() * 100
	local acc = 0
	for i = 1, #chestDef.rates do
		acc += chestDef.rates[i].ratePct
		if roll <= acc then
			return chestDef.rates[i].tier
		end
	end
	return chestDef.rates[#chestDef.rates].tier
end

function EconomyService.ClaimExpedition(player: Player): ActionResult
	local profile, err = ensureReadWrite(player)
	if profile == nil then
		return { ok = false, message = err or "Error" }
	end
	local nowSec = os.time()
	local elapsed = math.max(0, nowSec - profile.expeditionStartedAt)
	if elapsed < 60 then
		return { ok = false, message = "Expedition < 1 min" }
	end
	local reward = StaminaMath.computeExpeditionRewards(profile, elapsed, nowSec)
	profile.coins += reward.coins
	profile.enhanceStones += reward.enhanceStones
	profile.petTreats += reward.petTreats
	profile.gems += reward.gems
	profile.expeditionStartedAt = nowSec
	ProfileManager.SaveImmediate(player, false)
	return {
		ok = true,
		message = string.format(
			"Claimed +%d Coins, +%d Stones, +%d Gems",
			reward.coins,
			reward.enhanceStones,
			reward.gems
		),
	}
end

function EconomyService.QuickExpedition(player: Player): ActionResult
	local profile, err = ensureReadWrite(player)
	if profile == nil then
		return { ok = false, message = err or "Error" }
	end
	local nowSec = os.time()
	StaminaMath.applyOfflineRegen(profile, nowSec)

	local today = math.floor(nowSec / 86400)
	if profile.quickExpeditionDayKey ~= today then
		profile.quickExpeditionDayKey = today
		profile.quickExpeditionsUsedToday = 0
	end

	local hasMonthly = StaminaMath.isMonthlyCardActive(profile, nowSec)
	if not hasMonthly and profile.quickExpeditionsUsedToday >= StaminaMath.FREE_QUICK_EXPEDITIONS_PER_DAY then
		return { ok = false, message = "Daily Quick Limit (3/3)" }
	end
	if profile.energy < StaminaMath.QUICK_EXPEDITION_COST then
		return { ok = false, message = "Need 10 Energy" }
	end

	profile.energy -= StaminaMath.QUICK_EXPEDITION_COST
	profile.quickExpeditionsUsedToday += 1
	local reward = StaminaMath.computeExpeditionRewards(profile, 2 * 3600, nowSec)
	profile.coins += reward.coins
	profile.enhanceStones += reward.enhanceStones
	profile.petTreats += reward.petTreats
	profile.gems += reward.gems
	ProfileManager.SaveImmediate(player, false)
	return { ok = true, message = string.format("Quick 2h: +%d Coins, +%d Stones", reward.coins, reward.enhanceStones) }
end

function EconomyService.SelectPreset(player: Player, presetIdx: any): ActionResult
	local profile, err = ensureReadWrite(player)
	if profile == nil then
		return { ok = false, message = err or "Error" }
	end
	if not isFiniteInt(presetIdx) or presetIdx < 1 or presetIdx > #profile.presets then
		return { ok = false, message = "Invalid preset" }
	end
	profile.activePresetIndex = presetIdx
	ProfileManager.MarkDirty(player)
	return { ok = true, message = string.format("Switched to Preset %d", presetIdx) }
end

function EconomyService.EquipGear(player: Player, uid: string): ActionResult
	local profile, err = ensureReadWrite(player)
	if not profile then
		return { ok = false, message = err or "Unavailable" }
	end
	local index = findGearIndex(profile, uid)
	if not index then
		return { ok = false, message = "Gear not owned" }
	end
	local gear = profile.gearInventory[index]
	local slots = getActivePreset(profile).gearUids
	slots[gear.slot] = if slots[gear.slot] == uid then nil else uid
	ProfileManager.MarkDirty(player)
	return { ok = true, message = if slots[gear.slot] then "Gear equipped" else "Gear removed" }
end

function EconomyService.TogglePet(player: Player, uid: string): ActionResult
	local profile, err = ensureReadWrite(player)
	if not profile then
		return { ok = false, message = err or "Unavailable" }
	end
	local slots = getActivePreset(profile).petUids
	local current = table.find(slots, uid)
	if current then
		table.remove(slots, current)
	else
		if #slots >= 3 then
			return { ok = false, message = "Remove a pet first" }
		end
		local owned = false
		for _, pet in profile.ownedPets do
			if pet.uid == uid then
				owned = true
				break
			end
		end
		if not owned then
			return { ok = false, message = "Pet not owned" }
		end
		table.insert(slots, uid)
	end
	ProfileManager.MarkDirty(player)
	return { ok = true, message = if current then "Pet removed" else "Pet equipped" }
end

function EconomyService.EquipHero(player: Player, heroId: any): ActionResult
	local profile, err = ensureReadWrite(player)
	if profile == nil then
		return { ok = false, message = err or "Error" }
	end
	if typeof(heroId) ~= "string" or profile.ownedHeroes[heroId] == nil then
		return { ok = false, message = "Hero not owned" }
	end
	local preset = getActivePreset(profile)
	if preset ~= nil then
		preset.heroId = heroId
	end
	ProfileManager.MarkDirty(player)
	return { ok = true, message = "Equipped " .. heroId }
end

function EconomyService.RankUpHero(player: Player, heroId: any): ActionResult
	local profile, err = ensureReadWrite(player)
	if profile == nil then
		return { ok = false, message = err or "Error" }
	end
	if typeof(heroId) ~= "string" then
		return { ok = false, message = "Invalid hero" }
	end
	local owned = profile.ownedHeroes[heroId]
	if owned == nil then
		return { ok = false, message = "Hero not owned" }
	end
	if owned.stars >= MetaCatalog.MAX_HERO_STARS then
		return { ok = false, message = "Already Max 9★" }
	end
	local cost = MetaCatalog.getHeroShardCost(owned.stars)
	if cost == nil or owned.shards < cost then
		return { ok = false, message = string.format("Need %d Shards", cost or 0) }
	end
	owned.shards -= cost
	owned.stars += 1
	ProfileManager.SaveImmediate(player, false)
	return { ok = true, message = string.format("%s ranked to %d★!", heroId, owned.stars) }
end

function EconomyService.SetHeroSkillLink(player: Player, payload: any): ActionResult
	local profile, err = ensureReadWrite(player)
	if profile == nil then
		return { ok = false, message = err or "Error" }
	end
	if typeof(payload) ~= "table" then
		return { ok = false, message = "Invalid skill link args" }
	end
	local heroId = payload.heroId
	local donorId = payload.donorHeroId
	local slotIndex = payload.slotIndex
	if typeof(heroId) ~= "string" or typeof(donorId) ~= "string" or not isFiniteInt(slotIndex) then
		return { ok = false, message = "Invalid skill link args" }
	end
	if slotIndex ~= 1 and slotIndex ~= 2 then
		return { ok = false, message = "Skill link slot must be 1 or 2" }
	end
	local targetOwned = profile.ownedHeroes[heroId]
	local donorOwned = profile.ownedHeroes[donorId]
	if targetOwned == nil or donorOwned == nil then
		return { ok = false, message = "Hero not owned" }
	end
	local requiredStars = if slotIndex == 1 then 4 else 8
	if slotIndex == 2 and not targetOwned.skillLinks[1] then
		return { ok = false, message = "Fill the first skill link first" }
	end
	if targetOwned.stars < requiredStars then
		return { ok = false, message = string.format("Requires %d★ to unlock link %d", requiredStars, slotIndex) }
	end
	if donorId == heroId then
		return { ok = false, message = "Cannot link hero's own skill" }
	end
	local targetDef = MetaCatalog.HeroById[heroId]
	local donorDef = MetaCatalog.HeroById[donorId]
	if targetDef == nil or donorDef == nil or targetDef.heroClass ~= donorDef.heroClass then
		return { ok = false, message = "Must match hero class" }
	end
	local otherSlot = if slotIndex == 1 then 2 else 1
	if targetOwned.skillLinks[otherSlot] == donorId then
		return { ok = false, message = "Skill already linked in other slot" }
	end
	targetOwned.skillLinks[slotIndex] = donorId
	ProfileManager.SaveImmediate(player, true)
	return { ok = true, message = string.format("Linked %s -> %s (Slot %d)", donorDef.name, targetDef.name, slotIndex) }
end

function EconomyService.UpgradeGearSlot(player: Player, slotName: any): ActionResult
	local profile, err = ensureReadWrite(player)
	if profile == nil then
		return { ok = false, message = err or "Error" }
	end
	if typeof(slotName) ~= "string" or profile.gearSlotLevels[slotName] == nil then
		return { ok = false, message = "Invalid gear slot" }
	end
	local lv = profile.gearSlotLevels[slotName]
	if lv >= MetaCatalog.MAX_GEAR_SLOT_LEVEL then
		return { ok = false, message = "Slot at MAX LV.100" }
	end
	local stoneCost = MetaCatalog.getGearSlotStoneCost(lv)
	local bpCost = MetaCatalog.getGearSlotBlueprintCost(lv)
	if profile.enhanceStones < stoneCost then
		return { ok = false, message = string.format("Need %d Stones", stoneCost) }
	end
	if profile.blueprints < bpCost then
		return { ok = false, message = string.format("Need %d Blueprints", bpCost) }
	end
	profile.enhanceStones -= stoneCost
	profile.blueprints -= bpCost
	profile.gearSlotLevels[slotName] = lv + 1
	ProfileManager.SaveImmediate(player, false)
	return { ok = true, message = string.format("%s Slot LV.%d", slotName, lv + 1) }
end

function EconomyService.FuseGear(player: Player, payload: any): ActionResult
	local profile, err = ensureReadWrite(player)
	if profile == nil then
		return { ok = false, message = err or "Error" }
	end
	if typeof(payload) ~= "table" then
		return { ok = false, message = "Invalid fuse args" }
	end
	local uid1 = payload.uid1
	local uid2 = payload.uid2
	local uid3 = payload.uid3
	if typeof(uid1) ~= "string" or typeof(uid2) ~= "string" or typeof(uid3) ~= "string" then
		return { ok = false, message = "Select 3 gear items" }
	end
	-- Strict Distinct UID check (anti-duplication security rule)
	if uid1 == uid2 or uid1 == uid3 or uid2 == uid3 then
		return { ok = false, message = "Must use 3 distinct UIDs" }
	end

	local idx1 = findGearIndex(profile, uid1)
	local idx2 = findGearIndex(profile, uid2)
	local idx3 = findGearIndex(profile, uid3)
	if idx1 == nil or idx2 == nil or idx3 == nil then
		return { ok = false, message = "Gear item missing" }
	end

	local g1 = profile.gearInventory[idx1]
	local g2 = profile.gearInventory[idx2]
	local g3 = profile.gearInventory[idx3]
	if g1.slot ~= g2.slot or g1.slot ~= g3.slot or g1.grade ~= g2.grade or g1.grade ~= g3.grade then
		return { ok = false, message = "Need 3 matching slot & grade" }
	end
	local nextGrade = MetaCatalog.getNextGearGrade(g1.grade)
	if nextGrade == nil then
		return { ok = false, message = "Already Mythic" }
	end

	-- Remove consumed items (highest index first)
	local indices = { idx1, idx2, idx3 }
	table.sort(indices, function(a, b)
		return a > b
	end)
	for i = 1, #indices do
		table.remove(profile.gearInventory, indices[i])
	end

	local fused: GearItem = {
		uid = allocUid(profile, "g"),
		slot = g1.slot,
		name = nextGrade .. " " .. g1.slot,
		grade = nextGrade,
		isSEpic = g1.isSEpic or g2.isSEpic or g3.isSEpic,
		enhance = math.max(g1.enhance, g2.enhance, g3.enhance),
		atkBonus = g1.atkBonus,
		hpBonus = g1.hpBonus,
		blockBonus = g1.blockBonus,
	}
	table.insert(profile.gearInventory, fused)

	-- Keep preset reference safe if consumed item was equipped
	for p = 1, #profile.presets do
		local pr = profile.presets[p]
		local eq = pr.gearUids[g1.slot]
		if eq == uid1 or eq == uid2 or eq == uid3 then
			pr.gearUids[g1.slot] = fused.uid
		end
	end

	ProfileManager.SaveImmediate(player, true)
	return { ok = true, message = string.format("Fused %s!", fused.name) }
end

function EconomyService.GearReset(player: Player, gearUid: any): ActionResult
	local profile, err = ensureReadWrite(player)
	if profile == nil then
		return { ok = false, message = err or "Error" }
	end
	if typeof(gearUid) ~= "string" then
		return { ok = false, message = "Invalid gear UID" }
	end
	local idx = findGearIndex(profile, gearUid)
	if idx == nil then
		return { ok = false, message = "Gear not found" }
	end
	local gear = profile.gearInventory[idx]
	if gear.enhance <= 0 then
		return { ok = false, message = "No enhancement to reset" }
	end
	local refund = gear.enhance
	gear.enhance = 0
	profile.scrolls[gear.grade] = (profile.scrolls[gear.grade] or 0) + refund
	ProfileManager.SaveImmediate(player, false)
	return { ok = true, message = string.format("Reset -> +%d %s Scroll", refund, gear.grade) }
end

function EconomyService.LevelUpPet(player: Player, petUid: any): ActionResult
	local profile, err = ensureReadWrite(player)
	if profile == nil then
		return { ok = false, message = err or "Error" }
	end
	if typeof(petUid) ~= "string" then
		return { ok = false, message = "Invalid pet UID" }
	end
	for i = 1, #profile.ownedPets do
		local pet = profile.ownedPets[i]
		if pet.uid == petUid then
			if pet.level >= MetaCatalog.MAX_PET_LEVEL then
				return { ok = false, message = "Pet at MAX LV.100" }
			end
			local cost = MetaCatalog.getPetTreatCost(pet.level)
			if profile.petTreats < cost then
				return { ok = false, message = string.format("Need %d Treats", cost) }
			end
			profile.petTreats -= cost
			pet.level += 1
			ProfileManager.SaveImmediate(player, false)
			return { ok = true, message = string.format("%s LV.%d", pet.petId, pet.level) }
		end
	end
	return { ok = false, message = "Pet not found" }
end

function EconomyService.ResetPetLevel(player: Player, petUid: any): ActionResult
	local profile, err = ensureReadWrite(player)
	if profile == nil then
		return { ok = false, message = err or "Error" }
	end
	if typeof(petUid) ~= "string" then
		return { ok = false, message = "Invalid pet UID" }
	end
	for i = 1, #profile.ownedPets do
		local pet = profile.ownedPets[i]
		if pet.uid == petUid then
			if pet.level <= 1 then
				return { ok = false, message = "Already LV.1" }
			end
			local refunded = 0
			for lv = 1, pet.level - 1 do
				refunded += MetaCatalog.getPetTreatCost(lv)
			end
			pet.level = 1
			profile.petTreats += refunded
			ProfileManager.SaveImmediate(player, false)
			return { ok = true, message = string.format("Refunded +%d Treats", refunded) }
		end
	end
	return { ok = false, message = "Pet not found" }
end

function EconomyService.UpgradeTraining(player: Player, statKey: any): ActionResult
	local profile, err = ensureReadWrite(player)
	if profile == nil then
		return { ok = false, message = err or "Error" }
	end
	if statKey ~= "hp" and statKey ~= "atk" and statKey ~= "block" then
		return { ok = false, message = "Invalid stat" }
	end
	local tr = profile.trainingLevels :: any
	local lv = tr[statKey] :: number
	if lv >= MetaCatalog.MAX_TRAINING_LEVEL then
		return { ok = false, message = "Already MAX LV.1500" }
	end
	local cost = MetaCatalog.getTrainingCoinCost(lv)
	if profile.coins < cost then
		return { ok = false, message = string.format("Need %d Coins", cost) }
	end
	profile.coins -= cost
	tr[statKey] = lv + 1
	ProfileManager.SaveImmediate(player, false)
	return { ok = true, message = string.format("Train %s -> LV.%d", string.upper(statKey), lv + 1) }
end

function EconomyService.PullGacha(player: Player, chestId: any): ActionResult
	if KillSwitchService.IsDisabled("gachaDisabled") then
		return { ok = false, message = "Gacha temporarily paused" }
	end
	local profile, err = ensureReadWrite(player)
	if profile == nil then
		return { ok = false, message = err or "Error" }
	end
	if typeof(chestId) ~= "string" then
		return { ok = false, message = "Invalid chest" }
	end
	local chest = MetaCatalog.GachaById[chestId]
	if chest == nil then
		return { ok = false, message = "Unknown chest" }
	end

	local keyCount = profile.keys[chest.keyType] or 0
	if keyCount > 0 then
		profile.keys[chest.keyType] = keyCount - 1
	elseif chest.costGems ~= nil and profile.gems >= chest.costGems then
		profile.gems -= chest.costGems
	else
		return { ok = false, message = if chest.costGems == nil then "Need Gold Key" else "Need Key or Gems" }
	end

	local rolledTier = rollGachaTier(chest)
	local pity = profile.gachaPity[chestId]
	if pity ~= nil then
		pity.pullsToEpic += 1
		pity.pullsToSEpic += 1
		pity.cumulativeSpecial += 1
		if chest.pitySEpic ~= nil and pity.pullsToSEpic >= chest.pitySEpic then
			rolledTier = "S-Epic"
			pity.pullsToSEpic = 0
			pity.pullsToEpic = 0
		elseif chest.pityEpic ~= nil and pity.pullsToEpic >= chest.pityEpic then
			if rolledTier ~= "S-Epic" then
				rolledTier = "Epic"
			end
			pity.pullsToEpic = 0
		end
		if rolledTier == "S-Epic" then
			pity.pullsToSEpic = 0
			pity.pullsToEpic = 0
		elseif rolledTier == "Epic" then
			pity.pullsToEpic = 0
		end
	end

	local msg: string
	if chestId == "pet_nest" then
		local candidates: { string } = {}
		for i = 1, #MetaCatalog.Pets do
			if MetaCatalog.Pets[i].rarity == rolledTier then
				table.insert(candidates, MetaCatalog.Pets[i].id)
			end
		end
		local chosenPet = if #candidates > 0 then candidates[math.random(1, #candidates)] else "mini_mimic"
		table.insert(profile.ownedPets, {
			uid = allocUid(profile, "p"),
			petId = chosenPet,
			level = 1,
			stars = 0,
		})
		msg = string.format("[%s] Hatched %s!", rolledTier, chosenPet)
	else
		local isSEpic = rolledTier == "S-Epic"
		local grade = if isSEpic then "Epic" else rolledTier
		local item = createRandomGear(profile, grade, isSEpic)
		table.insert(profile.gearInventory, item)
		msg = string.format("[%s] %s", rolledTier, item.name)
	end

	ProfileManager.SaveImmediate(player, true)
	return { ok = true, message = msg }
end

function EconomyService.BuyBackpackTier(player: Player, tierId: any): ActionResult
	if KillSwitchService.IsDisabled("shopDisabled") then
		return { ok = false, message = "Shop temporarily paused" }
	end
	local profile, err = ensureReadWrite(player)
	if profile == nil then
		return { ok = false, message = err or "Error" }
	end
	if tierId ~= "Rare" and tierId ~= "Legendary" then
		return { ok = false, message = "Invalid tier" }
	end
	local preset = getActivePreset(profile)
	local heroDef = if preset ~= nil then MetaCatalog.HeroById[preset.heroId] else nil
	local heroClass = if heroDef ~= nil then heroDef.heroClass else "Warrior"
	local owned = profile.unlockedBackpackTiers[heroClass] or "Base"
	if owned == "Legendary" or owned == tierId then
		return { ok = false, message = "Already unlocked" }
	end
	local cost = MetaCatalog.BackpackTierCosts[tierId]
	if not cost then
		return { ok = false, message = "Invalid tier" }
	end

	if tierId == "Legendary" then
		if profile.gems < cost then
			return { ok = false, message = string.format("Need %d Gems", cost) }
		end
		profile.gems -= cost
	else
		if profile.coins < cost then
			return { ok = false, message = string.format("Need %d Coins", cost) }
		end
		profile.coins -= cost
	end

	profile.unlockedBackpackTiers[heroClass] = tierId
	ProfileManager.SaveImmediate(player, true)
	return { ok = true, message = string.format("%s Bag: %s!", heroClass, tierId) }
end

function EconomyService.RedeemPromoCode(player: Player, rawCode: any): ActionResult
	local profile, err = ensureReadWrite(player)
	if profile == nil then
		return { ok = false, message = err or "Error" }
	end
	if typeof(rawCode) ~= "string" then
		return { ok = false, message = "Enter a code" }
	end
	local code = string.upper(string.gsub(rawCode, "%s+", ""))
	if code == "" then
		return { ok = false, message = "Enter a code" }
	end
	if profile.redeemedCodes[code] then
		return { ok = false, message = "Code already redeemed" }
	end
	local def = MetaCatalog.PromoCodes[code]
	if def == nil then
		return { ok = false, message = "Invalid code" }
	end
	profile.redeemedCodes[code] = true
	profile.gems += def.gems
	profile.coins += def.coins
	profile.energy += def.energy
	if def.keys ~= nil then
		for k, v in def.keys do
			profile.keys[k] = (profile.keys[k] or 0) + v
		end
	end
	ProfileManager.SaveImmediate(player, true)
	return { ok = true, message = string.format("Redeemed %s: +%d Gems!", code, def.gems) }
end

function EconomyService.ClaimAttendance(player: Player): ActionResult
	local profile, err = ensureReadWrite(player)
	if profile == nil then
		return { ok = false, message = err or "Error" }
	end
	local today = math.floor(os.time() / 86400)
	if profile.attendance.lastClaimDayKey == today then
		return { ok = false, message = "Already claimed today" }
	end
	local nextDay = (profile.attendance.claimedDays % 7) + 1
	local reward = MetaCatalog.Attendance7Day[nextDay]
	if reward == nil then
		return { ok = false, message = "Attendance error" }
	end
	profile.attendance.claimedDays = nextDay
	profile.attendance.lastClaimDayKey = today
	profile.gems += reward.gems
	profile.coins += reward.coins
	profile.energy += reward.energy
	if reward.keyType ~= nil and reward.keyCount ~= nil then
		profile.keys[reward.keyType] = (profile.keys[reward.keyType] or 0) + reward.keyCount
	end
	ProfileManager.SaveImmediate(player, true)
	return { ok = true, message = string.format("Day %d: %s!", nextDay, reward.label) }
end

function EconomyService.ClaimQuest(player: Player, questId: any): ActionResult
	local profile, err = ensureReadWrite(player)
	if profile == nil then
		return { ok = false, message = err or "Error" }
	end
	if typeof(questId) ~= "string" then
		return { ok = false, message = "Invalid quest" }
	end
	if profile.claimedQuests[questId] then
		return { ok = false, message = "Quest already claimed" }
	end
	for i = 1, #MetaCatalog.Quests do
		local q = MetaCatalog.Quests[i]
		if q.id == questId then
			local pts = if q.scope == "Daily" then profile.dailyPoints else profile.weeklyPoints
			if pts < q.pointsRequired then
				return { ok = false, message = string.format("Need %d pts", q.pointsRequired) }
			end
			profile.claimedQuests[questId] = true
			profile.gems += q.gems
			profile.coins += q.coins
			profile.enhanceStones += q.enhanceStones
			if q.holyFire ~= nil and q.holyFire > 0 then
				profile.holyFire += q.holyFire
			end
			ProfileManager.SaveImmediate(player, false)
			local fireNote = if q.holyFire ~= nil and q.holyFire > 0
				then string.format(" +%d Holy Fire", q.holyFire)
				else ""
			return {
				ok = true,
				message = string.format("Quest: +%d Gems, +%d Stones%s", q.gems, q.enhanceStones, fireNote),
			}
		end
	end
	return { ok = false, message = "Quest not found" }
end

function EconomyService.ClaimMailbox(player: Player, mailId: any): ActionResult
	local profile, err = ensureReadWrite(player)
	if profile == nil then
		return { ok = false, message = err or "Error" }
	end
	if typeof(mailId) ~= "string" then
		return { ok = false, message = "Invalid mail" }
	end
	for i = 1, #profile.mailbox do
		local m = profile.mailbox[i]
		if m.id == mailId then
			if m.claimed then
				return { ok = false, message = "Already claimed" }
			end
			m.claimed = true
			profile.gems += m.gems
			profile.coins += m.coins
			profile.energy += m.energy
			ProfileManager.SaveImmediate(player, true)
			return { ok = true, message = string.format("Mail: +%d Gems, +%d Coins", m.gems, m.coins) }
		end
	end
	return { ok = false, message = "Mail not found" }
end

function EconomyService.RegisterProcessReceipt()
	MarketplaceService.ProcessReceipt = function(receiptInfo: any)
		local player = game:GetService("Players"):GetPlayerByUserId(receiptInfo.PlayerId)
		if player == nil then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		local profile = ProfileManager.GetProfile(player)
		if profile == nil or ProfileManager.IsReadOnly(player) then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end

		local purchaseId = tostring(receiptInfo.PurchaseId)
		local decision = PlayerMutex.run(player, function()
			return HandoffSecurity.applyReceiptTransactional(
				profile,
				purchaseId,
				receiptInfo.ProductId,
				os.time(),
				function()
					return ProfileManager.SaveImmediate(player, true)
				end
			)
		end)
		if decision == "PurchaseGranted" then
			return Enum.ProductPurchaseDecision.PurchaseGranted
		end
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
end

function EconomyService.SyncGamepasses(player: Player)
	if RunService:IsStudio() and game.GameId == 0 then
		return
	end
	local profile = ProfileManager.GetProfile(player)
	if profile == nil or ProfileManager.IsReadOnly(player) then
		return
	end
	local changed = false
	for i = 1, #MetaCatalog.RobuxCatalog do
		local prod = MetaCatalog.RobuxCatalog[i]
		if prod.kind == "Gamepass" and prod.productId ~= 0 then
			local ok, owns = pcall(function()
				return MarketplaceService:UserOwnsGamePassAsync(player.UserId, prod.productId)
			end)
			if ok and owns then
				if prod.id == "pass_speed_3x" and not profile.speed3xUnlocked then
					profile.speed3xUnlocked = true
					changed = true
				elseif prod.id == "pass_lifetime_vip" and not profile.lifetimeVipOwned then
					profile.lifetimeVipOwned = true
					changed = true
				elseif prod.id == "pass_legendary_bag" then
					for _, cls in { "Warrior", "Ranger", "Wizard" } do
						if profile.unlockedBackpackTiers[cls] ~= "Legendary" then
							profile.unlockedBackpackTiers[cls] = "Legendary"
							changed = true
						end
					end
				end
			end
		end
	end
	if changed then
		ProfileManager.SaveImmediate(player, true)
	end
end

return EconomyService
