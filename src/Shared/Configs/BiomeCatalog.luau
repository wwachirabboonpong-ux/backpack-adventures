--!strict
-- Pure-Luau Biome Catalog (5 Biomes spanning Chapters 1-50+).
-- Zero Roblox globals so headless Lune tests can require this module.

export type BiomeDef = {
	id: string,
	name: string,
	chapterMin: number,
	chapterMax: number,
	skyHex: string,
	farHex: string,
	midHex: string,
	groundHex: string,
	stageModifier: string,
	bossTrait: string,
}

local BIOMES: { BiomeDef } = table.freeze({
	{
		id = "overgrown_forest",
		name = "Overgrown Forest",
		chapterMin = 1,
		chapterMax = 10,
		skyHex = "#120E1D",
		farHex = "#1D2A24",
		midHex = "#243B2E",
		groundHex = "#1B2E22",
		stageModifier = "Balanced Growth",
		bossTrait = "Forest Regeneration",
	},
	{
		id = "scorched_caldera",
		name = "Scorched Caldera",
		chapterMin = 11,
		chapterMax = 20,
		skyHex = "#1E0F12",
		farHex = "#3A1718",
		midHex = "#57211C",
		groundHex = "#2B110F",
		stageModifier = "+15% Burn Potency",
		bossTrait = "Molten Carapace",
	},
	{
		id = "frostpeak_citadel",
		name = "Frostpeak Citadel",
		chapterMin = 21,
		chapterMax = 30,
		skyHex = "#0D1726",
		farHex = "#1A2E47",
		midHex = "#244263",
		groundHex = "#15263B",
		stageModifier = "+10% Freeze Slow",
		bossTrait = "Permafrost Block",
	},
	{
		id = "venomous_mire",
		name = "Venomous Mire",
		chapterMin = 31,
		chapterMax = 40,
		skyHex = "#141021",
		farHex = "#261E38",
		midHex = "#2D3624",
		groundHex = "#1A2117",
		stageModifier = "Toxic Mist (Poison+)",
		bossTrait = "Blighted Thorns",
	},
	{
		id = "astral_sanctum",
		name = "Astral Sanctum",
		chapterMin = 41,
		chapterMax = 999,
		skyHex = "#0F0C24",
		farHex = "#24194A",
		midHex = "#3B2470",
		groundHex = "#1A1238",
		stageModifier = "Astral Haste (+12%)",
		bossTrait = "Celestial Bleed",
	},
}) :: any

local BiomeCatalog = {
	Biomes = BIOMES,
}

function BiomeCatalog.getBiomeForChapter(chapterId: number): BiomeDef
	local ch = math.max(1, math.floor(chapterId))
	for i = 1, #BIOMES do
		local b = BIOMES[i]
		if ch >= b.chapterMin and ch <= b.chapterMax then
			return b
		end
	end
	return BIOMES[#BIOMES]
end

return table.freeze(BiomeCatalog)
