--!strict
-- 12 MVP Merge Recipes (pure Luau, deterministic order).

export type RecipeDef = {
	id: string,
	resultId: string,
	ingredients: { string }, -- Exactly 2 item config IDs (order-independent match)
}

local All: { RecipeDef } = {
	{ id = "r_spiked_club", resultId = "spiked_club", ingredients = { "club", "iron_fang" } },
	{ id = "r_tempered_blade", resultId = "tempered_blade", ingredients = { "wooden_sword", "whetstone" } },
	{ id = "r_flame_staff", resultId = "flame_staff", ingredients = { "apprentice_staff", "fire_scroll" } },
	{ id = "r_arcane_barrage", resultId = "arcane_barrage", ingredients = { "energy_bolt", "energy_bolt" } },
	{ id = "r_spiked_buckler", resultId = "spiked_buckler", ingredients = { "buckler", "iron_fang" } },
	{ id = "r_frost_bow", resultId = "frost_bow", ingredients = { "hunter_bow", "frost_shard" } },
	{ id = "r_venom_quiver", resultId = "venom_quiver", ingredients = { "quiver", "venom_vial" } },
	{ id = "r_venom_dagger", resultId = "venom_dagger", ingredients = { "steel_dagger", "venom_vial" } },
	{ id = "r_vampiric_axe", resultId = "vampiric_axe", ingredients = { "battle_axe", "health_potion" } },
	{ id = "r_plated_vest", resultId = "plated_vest", ingredients = { "leather_vest", "buckler" } },
	{ id = "r_chrono_gem", resultId = "chrono_gem", ingredients = { "swift_gem", "frost_shard" } },
	{ id = "r_runed_thorns", resultId = "runed_thorns", ingredients = { "thorns_armor", "whetstone" } },
}

local RecipeCatalog = {
	All = table.freeze(All),
}

function RecipeCatalog.findMatchingRecipe(configIdA: string, configIdB: string): RecipeDef?
	for i = 1, #All do
		local r = All[i]
		local ing1 = r.ingredients[1]
		local ing2 = r.ingredients[2]
		if (configIdA == ing1 and configIdB == ing2) or (configIdA == ing2 and configIdB == ing1) then
			return r
		end
	end
	return nil
end

function RecipeCatalog.getRecipesUsing(configId: string): { RecipeDef }
	local out: { RecipeDef } = {}
	for i = 1, #All do
		local r = All[i]
		if r.ingredients[1] == configId or r.ingredients[2] == configId then
			table.insert(out, r)
		end
	end
	return out
end

return table.freeze(RecipeCatalog)
