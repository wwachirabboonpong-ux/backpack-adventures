--!strict
-- Server-built run loadout. No references to the player's mutable inventory.
local Meta = require("../Configs/MetaCatalog")
local Types = require("../Types/ProfileTypes")
local Combat = require("../Types/CombatTypes")
local Items = require("../Configs/ItemCatalog")
local Prep = require("./StagePrep")
local Stamina = require("./StaminaMath")
local Loadout = {}
local gearForms: { [string]: string } = {
	Weapon = "training_blade",
	Shield = "oak_buckler",
	Ring1 = "quick_crystal",
	Ring2 = "iron_whetstone",
	Glove1 = "iron_dagger",
	Glove2 = "heavy_club",
}
function Loadout.tier(grade: string, enhance: number): number?
	if grade == "Mythic" then
		return 6
	end
	if grade == "Legendary" then
		return 4 + math.clamp(enhance, 0, 1)
	end
	if grade == "Epic" then
		return 1 + math.clamp(enhance, 0, 2)
	end
	return nil
end

function Loadout.build(profile: Types.PlayerProfile): Types.RunLoadout
	local preset = profile.presets[profile.activePresetIndex] or profile.presets[1]
	local hero = Meta.HeroById[preset.heroId] or Meta.Heroes[1]
	local owned = profile.ownedHeroes[hero.id]
	local stars = if owned then owned.stars else 0
	local powers: { [string]: boolean } = { [hero.id] = true }
	if owned then
		for i = 1, 2 do
			local donor = owned.skillLinks[i]
			if
				donor
				and stars >= 4 * i
				and profile.ownedHeroes[donor]
				and Meta.HeroById[donor]
				and Meta.HeroById[donor].heroClass == hero.heroClass
			then
				powers[donor] = true
			end
		end
	end
	local pets: { string } = {}
	for i = 1, math.min(3, #preset.petUids) do
		for _, pet in profile.ownedPets do
			if pet.uid == preset.petUids[i] and Meta.PetById[pet.petId] then
				table.insert(pets, pet.petId)
				powers[pet.petId] = true
				break
			end
		end
	end
	local gear: { Types.RunGear } = {}
	for _, slot in Meta.GearSlots do
		for _, piece in profile.gearInventory do
			if piece.slot == slot and piece.uid == preset.gearUids[slot] then
				table.insert(
					gear,
					{ slot = slot, configId = gearForms[slot], tier = Loadout.tier(piece.grade, piece.enhance) }
				)
				break
			end
		end
	end
	local draft = Prep.draft(profile, profile.activePresetIndex)
	local stats = Stamina.computeMetaStats(profile)
	return {
		heroId = hero.id,
		powers = powers,
		pets = pets,
		gear = gear,
		skillTierBonus = stars * 0.02,
		maxHp = stats.maxHp,
		totalAtk = stats.totalAtk,
		initialBlock = stats.initialBlock,
		crit = stats.crit,
		tier = draft.tier,
		unlockedTier = Prep.unlocked(profile, hero.id),
		supplies = draft.supplies,
		presetIndex = profile.activePresetIndex,
	}
end

function Loadout.apply(actor: Combat.CombatantState, loadout: Types.RunLoadout)
	local p = loadout.powers
	actor.powers = table.clone(p)
	if p.scout then
		actor.stats.bonusCritChance += 0.05
	end
	if p.shadow_blade then
		actor.stats.bonusCritDmg += 0.12
	end
	if p.dreadnought then
		actor.stats.dmgReduction += 0.06
	end

	if p.bastion then
		actor.waterdropCushion = math.round(actor.stats.maxHp * 0.15)
	end
	for _, item in actor.items do
		local tags = Items.get(item.configId).tags
		if table.find(tags, "Spell") then
			item.isSpell = true
			if p.apprentice then
				item.hastePct += 0.08
			end
		end
		if p.blade_master and item.isWeapon then
			item.hastePct += 0.10
		end
		if p.storm_archer and table.find(tags, "Bow") then
			item.bonusCritPct += 0.05
		end
		if item.isPermanentGear and item.activeSkillTier then
			if
				item.configId == "training_staff"
				or item.configId == "short_bow"
				or item.configId == "training_blade"
				or item.configId == "iron_dagger"
			then
				item.activeSkillMode = "GaugeCharge"
				item.activeSkillGaugeRequired = 4
			elseif
				item.configId == "quilted_jerkin"
				or item.configId == "oak_buckler"
				or item.configId == "heavy_club"
			then
				item.activeSkillMode = "BerserkTrigger"
			else
				item.activeSkillMode = "TimeCooldown"
				item.activeSkillCooldownTicks = 100
				if item.configId == "iron_whetstone" then
					item.statusOnHit = { status = "Focus", stacks = item.activeSkillTier, target = "Self" }
				end
			end
		end
	end
end
return table.freeze(Loadout)
