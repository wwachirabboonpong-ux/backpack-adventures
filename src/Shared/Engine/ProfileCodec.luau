--!strict
-- Stable short keys for persistence only. Keep unrecognized fields on migrations.
local keys: { [string]: string } = {
	schemaVersion = "v",
	coins = "c",
	gems = "g",
	energy = "e",
	energyUpdatedAt = "et",
	processedMatchIds = "mi",
	processedPurchaseIds = "pi",
	pendingMatch = "pm",
	bestChapter = "bc",
	bestRound = "br",
	activePresetIndex = "ai",
	presets = "ps",
	unlockedBackpackTiers = "bt",
	ownedHeroes = "h",
	gearInventory = "gi",
	gearSlotLevels = "gs",
	ownedPets = "pt",
	trainingLevels = "tl",
	gachaPity = "gp",
	heroBlessings = "hb",
	discoveredCodexIds = "dc",
	ownedArtifacts = "oa",
	ownedSkins = "os",
	nextUidCounter = "uc",
}
local names: { [string]: string } = {}
for name, key in keys do
	assert(not names[key], "Duplicate profile key: " .. key)
	names[key] = name
end
local Codec = {}
function Codec.pack(profile: any): { [string]: any }
	local result: { [string]: any } = {}
	for k, v in profile do
		result[keys[k] or k] = v
	end
	return result
end
function Codec.unpack(saved: any): any
	local result: { [string]: any } = {}
	for k, v in saved do
		result[names[k] or k] = v
	end
	return result
end
return table.freeze(Codec)
