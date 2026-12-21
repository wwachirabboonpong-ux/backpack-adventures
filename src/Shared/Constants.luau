--!strict
-- Pure-Luau frozen constants for Overgeared Hero (Roblox) v3.5.
-- Keep free of Roblox globals (Color3, Enum, Vector2, etc.) so headless Lune tests work.

local Constants = {
	-- Virtual viewport & framing (9:16)
	VIRTUAL_WIDTH = 360,
	VIRTUAL_HEIGHT = 640,
	ASPECT_RATIO = 9 / 16,

	-- Native & virtual grid cell sizes
	NATIVE_CELL_SIZE = 16,
	PREP_CELL_SIZE = 28,
	BATTLE_CELL_SIZE = 24,
	STORAGE_CELL_SIZE = 16, -- Free-form side storage scale (fits any 1x4 / T / L shape)

	-- Grid dimensions
	GRID_MAX_COLS = 8,
	GRID_MAX_ROWS = 6,
	GRID_MAX_CELLS = 48,
	HOLDING_TRAY_COLS = 2,
	HOLDING_TRAY_ROWS = 6,
	ENEMY_GRID_COLS = 6,
	ENEMY_GRID_ROWS = 5,

	-- Pointer / touch micro-UX
	TOUCH_LIFT_OFFSET_VIRTUAL_Y = 52,
	TAP_MAX_DURATION_SEC = 0.18,
	TAP_MAX_MOVE_PX = 8,

	-- Deterministic integer-tick combat constants (v3.5)
	TICK_MS = 50,
	TICKS_PER_SECOND = 20,
	ICD_TICKS = 3,
	PERIODIC_BUCKET_TICKS = 40,
	ADVENTURE_TIMER_TICKS = 700, -- 35s, defeat on timeout
	ROUND_TIMER_TICKS = 600, -- 30.0s (UI counts down 30:00 -> 00:00)
	BERSERK_START_TICKS = 400, -- 20.0s elapsed (15s left in Adventure)
	HARD_MAX_BATTLE_TICKS = 1200, -- 60.0s overtime hard cap
	SPIKE_MAX_PROCS_PER_BUCKET = 5,
	MAX_CHAIN_DEPTH = 4,
	MAX_ACTIONS_PER_TICK = 16,

	-- Fixed-point charge scale
	CHARGE_SCALE = 100,
	MIN_TARGET_CHARGE = 300,

	-- Deterministic 4-way orthogonal direction order: Up -> Right -> Down -> Left
	ORTHOGONAL_DIRS = table.freeze({
		table.freeze({ col = 0, row = -1 }),
		table.freeze({ col = 1, row = 0 }),
		table.freeze({ col = 0, row = 1 }),
		table.freeze({ col = -1, row = 0 }),
	}),

	-- Dark Arcane palette (pure hex strings for Lune compatibility)
	PALETTE_HEX = table.freeze({
		BackgroundDeep = "#120E1D",
		PanelFill = "#1B162C",
		GridLine = "#2A2342",
		PixelOutline = "#09070F",
		BuffGreen = "#4ADE80",
		SocketGold = "#FACC15",
		MergeCyan = "#22D3EE",
		InvalidRed = "#EF4444",
	}),

	-- Rarity color tokens
	RARITY_HEX = table.freeze({
		Common = "#94A3B8",
		Uncommon = "#22C55E",
		Rare = "#38BDF8",
		Epic = "#C026D3",
		Legendary = "#F59E0B",
		Mythic = "#F43F5E",
	}),
}

return table.freeze(Constants)
