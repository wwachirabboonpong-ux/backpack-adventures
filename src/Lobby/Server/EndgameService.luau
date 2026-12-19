--!strict
-- Phase 6 Endgame Service (Lobby Authority):
-- Artifact & Pray (NO Showcase), Gear Disassembly & Crafting (Ch.50+),
-- Auras (LV.1-80), Skins (0★-5★ + Quest->Reward), and Artifact Rush Milestone.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Phase6Catalog = require(Shared.Configs.Phase6Catalog)
local Phase6Engine = require(Shared.Engine.Phase6Engine)
local ProfileTypes = require(Shared.Types.ProfileTypes)

local ProfileManager = require(script.Parent.ProfileManager)

type PlayerProfile = ProfileTypes.PlayerProfile

export type ActionResult = {
	ok: boolean,
	message: string,
}

local EndgameService = {}

local function getWritableProfile(player: Player): (PlayerProfile?, string?)
	local profile = ProfileManager.GetProfile(player)
	if profile == nil then
		return nil, "Profile not loaded"
	end
	if ProfileManager.IsReadOnly(player) then
		return nil, "Read-Only Safe Mode"
	end
	return profile, nil
end

function EndgameService.PrayArtifact(player: Player, useGems: any): ActionResult
	local profile, err = getWritableProfile(player)
	if profile == nil then
		return { ok = false, message = err or "Error" }
	end
	local ok, msg = Phase6Engine.prayArtifact(profile, useGems == true, function()
		return math.random()
	end)
	if ok then
		ProfileManager.SaveImmediate(player, false)
	end
	return { ok = ok, message = msg }
end

function EndgameService.RestoreArtifact(player: Player, artifactId: any): ActionResult
	local profile, err = getWritableProfile(player)
	if profile == nil then
		return { ok = false, message = err or "Error" }
	end
	if typeof(artifactId) ~= "string" then
		return { ok = false, message = "Invalid artifact" }
	end
	local ok, msg = Phase6Engine.restoreArtifact(profile, artifactId)
	if ok then
		ProfileManager.SaveImmediate(player, false)
	end
	return { ok = ok, message = msg }
end

function EndgameService.UpgradeArtifact(player: Player, artifactId: any): ActionResult
	local profile, err = getWritableProfile(player)
	if profile == nil then
		return { ok = false, message = err or "Error" }
	end
	if typeof(artifactId) ~= "string" then
		return { ok = false, message = "Invalid artifact" }
	end
	local ok, msg = Phase6Engine.upgradeArtifactStar(profile, artifactId)
	if ok then
		ProfileManager.SaveImmediate(player, false)
	end
	return { ok = ok, message = msg }
end

function EndgameService.EquipArtifact(player: Player, artifactId: any): ActionResult
	local profile, err = getWritableProfile(player)
	if profile == nil then
		return { ok = false, message = err or "Error" }
	end
	if typeof(artifactId) ~= "string" then
		return { ok = false, message = "Invalid artifact" }
	end
	local owned = profile.ownedArtifacts[artifactId]
	if owned == nil or not owned.unlocked then
		return { ok = false, message = "Artifact locked" }
	end
	profile.equippedArtifactId = artifactId
	ProfileManager.MarkDirty(player)
	return { ok = true, message = "Equipped " .. artifactId }
end

function EndgameService.DisassembleEpicGear(player: Player, gearUid: any): ActionResult
	local profile, err = getWritableProfile(player)
	if profile == nil then
		return { ok = false, message = err or "Error" }
	end
	if typeof(gearUid) ~= "string" then
		return { ok = false, message = "Invalid gear UID" }
	end
	local ok, msg = Phase6Engine.disassembleEpicGear(profile, gearUid)
	if ok then
		ProfileManager.SaveImmediate(player, true)
	end
	return { ok = ok, message = msg }
end

function EndgameService.CraftLegendaryPrototype(player: Player): ActionResult
	local profile, err = getWritableProfile(player)
	if profile == nil then
		return { ok = false, message = err or "Error" }
	end
	local ok, msg = Phase6Engine.craftLegendaryPrototype(profile)
	if ok then
		ProfileManager.SaveImmediate(player, true)
	end
	return { ok = ok, message = msg }
end

function EndgameService.UpgradeAura(player: Player, auraId: any): ActionResult
	local profile, err = getWritableProfile(player)
	if profile == nil then
		return { ok = false, message = err or "Error" }
	end
	if typeof(auraId) ~= "string" then
		return { ok = false, message = "Invalid aura" }
	end
	local ok, msg = Phase6Engine.upgradeAura(profile, auraId)
	if ok then
		ProfileManager.SaveImmediate(player, false)
	end
	return { ok = ok, message = msg }
end

function EndgameService.UpgradeSkin(player: Player, skinId: any): ActionResult
	local profile, err = getWritableProfile(player)
	if profile == nil then
		return { ok = false, message = err or "Error" }
	end
	if typeof(skinId) ~= "string" then
		return { ok = false, message = "Invalid skin" }
	end
	local ok, msg = Phase6Engine.unlockOrUpgradeSkin(profile, skinId)
	if ok then
		ProfileManager.SaveImmediate(player, false)
	end
	return { ok = ok, message = msg }
end

function EndgameService.EquipSkin(player: Player, skinId: any): ActionResult
	local profile, err = getWritableProfile(player)
	if profile == nil then
		return { ok = false, message = err or "Error" }
	end
	if typeof(skinId) ~= "string" then
		return { ok = false, message = "Invalid skin" }
	end
	local owned = profile.ownedSkins[skinId]
	if owned == nil or not owned.unlocked then
		return { ok = false, message = "Skin locked" }
	end
	profile.equippedSkinId = skinId
	ProfileManager.MarkDirty(player)
	return { ok = true, message = "Equipped " .. skinId }
end

function EndgameService.ClaimArtifactRush(player: Player): ActionResult
	local profile, err = getWritableProfile(player)
	if profile == nil then
		return { ok = false, message = err or "Error" }
	end
	if profile.artifactRushClaimed then
		return { ok = false, message = "Artifact Rush claimed" }
	end
	if profile.artifactRushPulls < Phase6Catalog.ARTIFACT_RUSH_TARGET then
		return {
			ok = false,
			message = string.format("Need %d/%d Prays", profile.artifactRushPulls, Phase6Catalog.ARTIFACT_RUSH_TARGET),
		}
	end
	profile.artifactRushClaimed = true
	profile.holyFire += Phase6Catalog.ARTIFACT_RUSH_HOLY_FIRE
	ProfileManager.SaveImmediate(player, true)
	return { ok = true, message = string.format("Artifact Rush: +%d Holy Fire!", Phase6Catalog.ARTIFACT_RUSH_HOLY_FIRE) }
end

return EndgameService
