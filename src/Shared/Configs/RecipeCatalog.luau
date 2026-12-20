--!strict
-- 60 Deck Merge Recipes (pure Luau, deterministic order).

export type RecipeDef = {
	id: string,
	resultId: string,
	ingredients: { string }, -- Exactly 2 item config IDs (order-independent match)
}

local All: { RecipeDef } = {
	{ id = "r1", resultId = "tempered_longsword", ingredients = { "training_blade", "iron_whetstone" } },
	{ id = "r2", resultId = "runic_excalibur", ingredients = { "tempered_longsword", "mithril_bar" } },
	{ id = "r3", resultId = "twin_duelist", ingredients = { "training_blade", "training_blade" } },
	{ id = "r4", resultId = "phantom_rapier", ingredients = { "twin_duelist", "focus_band" } },
	{ id = "r57", resultId = "warlord_banner", ingredients = { "heavy_club", "runic_anvil" } },
	{ id = "r5", resultId = "barbed_pike", ingredients = { "soldier_spear", "thorn_fang" } },
	{ id = "r6", resultId = "spiral_lance", ingredients = { "barbed_pike", "quick_crystal" } },
	{ id = "r7", resultId = "spiked_targe", ingredients = { "oak_buckler", "thorn_fang" } },
	{ id = "r8", resultId = "plated_cuirass", ingredients = { "quilted_jerkin", "oak_buckler" } },
	{ id = "r9", resultId = "juggernaut_plate", ingredients = { "spiked_hauberk", "spiked_targe" } },
	{ id = "r10", resultId = "aegis_bulwark", ingredients = { "bastion_shield", "mithril_bar" } },
	{ id = "r56", resultId = "iron_colossus", ingredients = { "tower_pavise", "plated_cuirass" } },
	{ id = "r11", resultId = "spiked_maul", ingredients = { "heavy_club", "thorn_fang" } },
	{ id = "r12", resultId = "molten_warhammer", ingredients = { "spiked_maul", "ember_cinder" } },
	{ id = "r13", resultId = "crimson_dirk", ingredients = { "iron_dagger", "ember_cinder" } },
	{ id = "r14", resultId = "blood_cleaver", ingredients = { "war_cleaver", "red_flask" } },
	{ id = "r15", resultId = "executioner_axe", ingredients = { "blood_cleaver", "blood_chalice" } },
	{ id = "r16", resultId = "swift_shortbow", ingredients = { "short_bow", "quick_crystal" } },
	{ id = "r17", resultId = "gale_longbow", ingredients = { "swift_shortbow", "focus_band" } },
	{ id = "r18", resultId = "frost_longbow", ingredients = { "hunting_bow", "frost_arrow" } },
	{ id = "r19", resultId = "starshot_bow", ingredients = { "hunting_bow", "mithril_bar" } },
	{ id = "r20", resultId = "blazing_quiver", ingredients = { "leather_quiver", "ember_cinder" } },
	{ id = "r21", resultId = "frostbite_quiver", ingredients = { "frost_arrow", "chrono_prism" } },
	{ id = "r22", resultId = "twin_kunai", ingredients = { "throwing_knife", "throwing_knife" } },
	{ id = "r23", resultId = "viper_stiletto", ingredients = { "throwing_knife", "venom_phial" } },
	{ id = "r24", resultId = "cobra_fangs", ingredients = { "viper_stiletto", "twin_kunai" } },
	{ id = "r25", resultId = "venom_quiver", ingredients = { "leather_quiver", "venom_phial" } },
	{ id = "r58", resultId = "viper_sanctum", ingredients = { "bear_trap", "venom_quiver" } },
	{ id = "r26", resultId = "plaguefrost_bow", ingredients = { "frost_longbow", "venom_quiver" } },
	{ id = "r27", resultId = "snare_arbalest", ingredients = { "hand_crossbow", "thorn_fang" } },
	{ id = "r28", resultId = "solar_arbalest", ingredients = { "snare_arbalest", "blazing_quiver" } },
	{ id = "r29", resultId = "nightshade_mantle", ingredients = { "ranger_cloak", "venom_phial" } },
	{ id = "r30", resultId = "phantom_shroud", ingredients = { "nightshade_mantle", "quick_crystal" } },
	{ id = "r31", resultId = "wyrdwood_staff", ingredients = { "training_staff", "training_staff" } },
	{ id = "r32", resultId = "archmage_staff", ingredients = { "wyrdwood_staff", "mana_crystal" } },
	{ id = "r33", resultId = "leyline_conduit", ingredients = { "mana_crystal", "quick_crystal" } },
	{ id = "r34", resultId = "arcane_barrage", ingredients = { "arcane_bolt", "arcane_bolt" } },
	{ id = "r35", resultId = "astral_nova", ingredients = { "arcane_barrage", "leyline_conduit" } },
	{ id = "r59", resultId = "sanctum_sigil", ingredients = { "astral_astrolabe", "arch_vestments" } },
	{ id = "r36", resultId = "fireball_scroll", ingredients = { "fire_scroll", "fire_scroll" } },
	{ id = "r37", resultId = "meteor_spell", ingredients = { "fireball_scroll", "ember_cinder" } },
	{ id = "r38", resultId = "flame_scepter", ingredients = { "apprentice_rod", "fire_scroll" } },
	{ id = "r39", resultId = "pyromancer_rod", ingredients = { "flame_scepter", "ember_cinder" } },
	{ id = "r40", resultId = "inferno_codex", ingredients = { "rune_grimoire", "sunfire_core" } },
	{ id = "r60", resultId = "cataclysm_orb", ingredients = { "meteor_spell", "astral_nova" } },
	{ id = "r41", resultId = "icicle_summon", ingredients = { "frost_orb", "arcane_bolt" } },
	{ id = "r42", resultId = "blizzard_spell", ingredients = { "icicle_summon", "frost_orb" } },
	{ id = "r43", resultId = "glacial_scepter", ingredients = { "apprentice_rod", "frost_orb" } },
	{ id = "r44", resultId = "permafrost_rod", ingredients = { "glacial_scepter", "chrono_prism" } },
	{ id = "r45", resultId = "arch_vestments", ingredients = { "arcane_robe", "mithril_bar" } },
	{ id = "r46", resultId = "vitality_elixir", ingredients = { "red_flask", "red_flask" } },
	{ id = "r47", resultId = "purify_locket", ingredients = { "vitality_elixir", "quick_crystal" } },
	{ id = "r48", resultId = "blood_chalice", ingredients = { "red_flask", "thorn_fang" } },
	{ id = "r49", resultId = "garnet_signet", ingredients = { "focus_band", "iron_whetstone" } },
	{ id = "r50", resultId = "sovereign_seal", ingredients = { "garnet_signet", "mithril_bar" } },
	{ id = "r51", resultId = "chrono_prism", ingredients = { "quick_crystal", "quick_crystal" } },
	{ id = "r52", resultId = "sunfire_core", ingredients = { "ember_cinder", "ember_cinder" } },
	{ id = "r53", resultId = "starforged_plate", ingredients = { "quilted_jerkin", "mithril_bar" } },
	{ id = "r54", resultId = "citadel_heart", ingredients = { "starforged_plate", "runic_anvil" } },
	{ id = "r55", resultId = "arcane_ring_frame", ingredients = { "chrono_prism", "sunfire_core" } },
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
