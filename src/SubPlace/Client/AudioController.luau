--!strict
-- AudioController (v3.5): 4 SoundGroups (Master -> BGM, CombatSFX, UISFX),
-- 0.06s cue cooldown, max polyphony 6, pitch RNG 0.93-1.07, 1.15x speed cap.
-- Safely no-ops cues with empty asset IDs so MVP runs with zero console spam.

local SoundService = game:GetService("SoundService")

local CUE_COOLDOWN_SEC = 0.06
local MAX_POLYPHONY = 6
local MAX_PLAYBACK_SPEED = 1.15

-- Populate rbxassetid://<id> once original SFX assets are uploaded.
local CUE_ASSET_IDS: { [string]: string } = {
	ui_pick = "",
	ui_drop_ok = "",
	ui_drop_err = "",
	ui_rotate = "",
	ui_socket_link = "",
	ui_merge_done = "",
	ui_buy = "",
	ui_sell = "",
	ui_reroll = "",
	atk_slash = "",
	atk_blunt = "",
	atk_bow = "",
	atk_magic = "",
	hit_crit = "",
	hit_block = "",
	hit_dodge = "",
	fx_poison = "",
	fx_burn = "",
	fx_freeze = "",
	fx_heal = "",
	fx_berserk = "",
}

local AudioController = {}

local masterGroup: SoundGroup? = nil
local bgmGroup: SoundGroup? = nil
local combatGroup: SoundGroup? = nil
local uiGroup: SoundGroup? = nil

local lastPlayed: { [string]: number } = {}
local activeVoices: { Sound } = {}
local masterVol = 0.8
local bgmVol = 0.6
local sfxVol = 0.8

local function ensureGroup(name: string, parent: Instance): SoundGroup
	local existing = parent:FindFirstChild(name)
	if existing ~= nil and existing:IsA("SoundGroup") then
		return existing
	end
	local sg = Instance.new("SoundGroup")
	sg.Name = name
	sg.Volume = 1
	sg.Parent = parent
	return sg
end

local function applyVolumes()
	if masterGroup ~= nil then
		masterGroup.Volume = masterVol
	end
	if bgmGroup ~= nil then
		bgmGroup.Volume = bgmVol
	end
	if combatGroup ~= nil then
		combatGroup.Volume = sfxVol
	end
	if uiGroup ~= nil then
		uiGroup.Volume = sfxVol
	end
end

function AudioController.Init()
	local master = ensureGroup("Master", SoundService)
	masterGroup = master
	bgmGroup = ensureGroup("BGM", master)
	combatGroup = ensureGroup("CombatSFX", master)
	uiGroup = ensureGroup("UISFX", master)
	applyVolumes()
end

function AudioController.PlaySFX(cueName: string, isCombat: boolean?, battleSpeedMult: number?)
	local assetId = CUE_ASSET_IDS[cueName]
	if assetId == nil or assetId == "" then
		return
	end

	local now = os.clock()
	if lastPlayed[cueName] ~= nil and (now - lastPlayed[cueName]) < CUE_COOLDOWN_SEC then
		return
	end

	-- Prune finished voices
	local i = 1
	while i <= #activeVoices do
		if not activeVoices[i].IsPlaying then
			activeVoices[i]:Destroy()
			table.remove(activeVoices, i)
		else
			i += 1
		end
	end
	if #activeVoices >= MAX_POLYPHONY then
		return
	end

	lastPlayed[cueName] = now
	local sound = Instance.new("Sound")
	sound.SoundId = assetId
	sound.SoundGroup = if isCombat then combatGroup else uiGroup
	local pitchRng = 0.93 + math.random() * 0.14
	local speedBoost = math.min(MAX_PLAYBACK_SPEED, math.max(1.0, battleSpeedMult or 1.0))
	sound.PlaybackSpeed = math.clamp(pitchRng * speedBoost, 0.8, MAX_PLAYBACK_SPEED)
	sound.Parent = SoundService
	table.insert(activeVoices, sound)
	sound:Play()
end

function AudioController.SetMasterVolume(v: number)
	masterVol = math.clamp(v, 0, 1)
	applyVolumes()
end

function AudioController.SetBGMVolume(v: number)
	bgmVol = math.clamp(v, 0, 1)
	applyVolumes()
end

function AudioController.SetSFXVolume(v: number)
	sfxVol = math.clamp(v, 0, 1)
	applyVolumes()
end

function AudioController.GetVolumes(): (number, number, number)
	return masterVol, bgmVol, sfxVol
end

return AudioController
