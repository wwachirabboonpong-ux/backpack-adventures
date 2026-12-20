--!strict
-- Reject unknown routes, malformed payloads and non-finite numbers before dispatch.
local Prep = require("./StagePrep")
local Guard = {}
local lobby: { [string]: string } = {}
local run: { [string]: string } = {}
local function routes(target: { [string]: string }, kind: string, names: string)
	for name in string.gmatch(names, "%S+") do
		target[name] = kind
	end
end
routes(
	lobby,
	"none",
	"RequestState ResumeRecoveryRun AbandonRecoveryRun ClaimExpedition QuickExpedition ClaimAttendance ChallengeTower RollBlessing ChallengeEndless CraftLegendaryPrototype ClaimArtifactRush"
)
routes(
	lobby,
	"id",
	"EquipHero EquipGear TogglePet RankUpHero UpgradeGearSlot GearReset LevelUpPet ResetPetLevel UpgradeTraining PullGacha BuyBackpackTier RedeemPromoCode ClaimQuest ClaimMailbox FightArena BuyArenaShop RunDungeon ClaimRushMilestone ClaimCodexSet RestoreArtifact UpgradeArtifact EquipArtifact DisassembleEpicGear UpgradeAura UpgradeSkin EquipSkin"
)
routes(lobby, "index", "SelectPreset SelectBlessingPreset ToggleBlessingLock InspectRanker")
lobby.PrayArtifact = "boolean"
lobby.FuseGear = "fuse"
lobby.SetHeroSkillLink = "link"
routes(run, "none", "RequestState RestartRun AbandonRun ReviveRun RerollShop UsePetMimic ArmPhoenix StartBattle")
routes(run, "id", "SellItem SetTier")
run.SyncBoard = "board"
run.ToggleShopLock = "index"
run.BuyShopSlot = "buy"

local function id(v: any): boolean
	return typeof(v) == "string" and #v > 0 and #v <= 128
end
local function integer(v: any): boolean
	return typeof(v) == "number" and math.abs(v) < 9e15 and v == math.floor(v)
end
local function flat(t: any): boolean
	if typeof(t) ~= "table" then
		return false
	end
	local count = 0
	for key, v in t do
		count += 1
		if count > 16 or not id(key) then
			return false
		end
		if typeof(v) == "number" then
			if not (math.abs(v) < 1e8) then
				return false
			end
		elseif typeof(v) ~= "boolean" and not id(v) then
			return false
		end
	end
	return true
end
function Guard.valid(isLobby: boolean, action: any, arg: any): boolean
	if not id(action) then
		return false
	end
	if isLobby and action == "ConfirmStage" then
		return Prep.validRequest(arg)
	end
	local kind = (if isLobby then lobby else run)[action]
	if kind == "none" then
		return arg == nil
	end
	if kind == "id" then
		return id(arg)
	end
	if kind == "boolean" then
		return typeof(arg) == "boolean"
	end
	if kind == "index" or (kind == "buy" and typeof(arg) == "number") then
		if not integer(arg) then
			return false
		end
		if action == "InspectRanker" then
			return arg ~= 0
		end
		local limit = if action == "SelectPreset"
			then 2
			elseif action == "SelectBlessingPreset" then 3
			elseif action == "ToggleBlessingLock" then 5
			else 4
		return arg >= 1 and arg <= limit
	end
	if kind == "board" then
		if typeof(arg) ~= "table" or #arg > 512 then
			return false
		end
		local seen: { [string]: boolean } = {}
		for i, item in arg do
			if not integer(i) or i < 1 or i > #arg or not flat(item) or not id(item.uid) or seen[item.uid] then
				return false
			end
			seen[item.uid] = true
		end
		return true
	end
	if not flat(arg) then
		return false
	end
	if kind == "link" then
		return id(arg.heroId)
			and id(arg.donorHeroId)
			and arg.heroId ~= arg.donorHeroId
			and (arg.slotIndex == 1 or arg.slotIndex == 2)
	end
	if kind == "fuse" then
		return id(arg.uid1)
			and id(arg.uid2)
			and id(arg.uid3)
			and arg.uid1 ~= arg.uid2
			and arg.uid2 ~= arg.uid3
			and arg.uid1 ~= arg.uid3
	end
	return kind == "buy" and integer(arg.slotIndex) and arg.slotIndex >= 1 and arg.slotIndex <= 4
end
return table.freeze(Guard)
