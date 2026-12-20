# AGENTS.md — Overgeared Hero (Roblox)

> **Single Source of Truth:** `overgeared_roblox_master_plan_obsidian.md` (**v3.5 — Wiki & Patch-Verified**).
> Read it before designing or modifying any gameplay, UI, combat, or persistence system.

## Hybrid Workflow: One-Way Ownership (Rojo + MCP)

- **Rojo / Git owns all code under `src/` and `tests/`.**
- **NEVER edit scripts directly inside Roblox Studio via MCP.** Always edit `.luau` files on disk and let Rojo sync them into Studio.
- **Use Roblox Studio MCP strictly for verification:** `start_stop_play`, `get_console_output`, and `screen_capture`.
- Keep changes minimal and scoped to the assigned module folder; run `stylua --check src/` and `selene src/` once Rokit is installed.

## Roblox Studio Windows and Build Cleanup

- Use **one Studio window** by default. Reuse the same QA window when switching builds with **Stop Play → Close Place → Open Place**. Open a second window only when Lobby and Battle need simultaneous verification.
- Stop only playtests you started. Close your QA places and extra QA windows after testing. Never interrupt the user's playtest, close a place the user is working on, or discard unsaved changes.
- Keep only the **latest verified Lobby and Battle place files** in `build/`. Reuse stable filenames for future builds. When rebuilding one place, preserve the other place's latest verified build.
- Verify the replacement before retiring a previous build. After testing, move obsolete generated place files and temporary QA copies in `build/` to the Recycle Bin. Skip open files, user-created backups, and files of uncertain origin. Never delete source code, test scripts, project files, plans, or reference assets during build cleanup.

## Non-Negotiable Golden Rules (v3.5)

1. **Strict Luau & Language:** Every `.luau` file begins with `--!strict`. MVP UI text is **English-Only**.
2. **Deterministic Integer-Tick Combat:** `1 Tick = 50ms` (`20 Ticks = 1s`), `ICD = 3 Ticks`, `Periodic Bucket = 40 Ticks`, `Round Clock = 600 Ticks (30s)`, `Berserk = 400 Ticks (10s left)`, `Overtime Hard Cap = 1,200 Ticks (60s)`, `Spike` max `5 procs / 40 Ticks`. Use Patch 1.34.0 damage order (`AdditionalDMG` before `FinalDmgMult`) and Patch 1.39.0 lethal priority (`Hero → Pet → Row-Major 1..48`).
3. **No `pairs()` in combat loops:** Iterate grid slots deterministically in Row-Major order (`1..48`). No combat stamina bar.
4. **2D Pixel Art & Virtual Viewport:** Virtual `360×640` (`9:16`), native `16×16` cell art, Prep `28×28` / Battle `24×24`, `ResampleMode = Enum.ResamplerMode.Pixelated`, 1px Edge Extrude + 2px Padding, `math.round()` coordinates.
5. **60 FPS Mobile Performance:** Zero Instance Churn during battle (use Object Pools). **NEVER** use `UIGridLayout` or `CanvasGroup` on backpack/arena panels. Use Custom Pointer State Machine (`UserInputService`) + `ScreenToVirtual()`.
6. **Zero 3D Character Overhead:** Both Places enforce `Players.CharacterAutoLoads = false`.
7. **Multi-Place Type B Security:** Only **Lobby** holds `ProfileStore:StartSessionAsync()`. **SubPlace** is Read-Only, must verify `Snapshot.UserId == player.UserId` from `MemoryStoreService` `MatchToken` (never trust raw `TeleportData`), and returns rewards via `ProfileStore:MessageAsync()`.
8. **Chat Compliance:** Use `TextChatService` only. Never use legacy `TextService:FilterStringAsync`.
9. **Reference Art Boundary:** `Assets_Ref/` and `screenshots/` are gitignored reference material only — never upload them to Roblox.

## Module Ownership Map (for Parallel Multi-AI Work)

- `src/Shared/Constants.luau` — Frozen pure-Luau constants (must remain Lune-compatible, no Roblox globals)
- `src/Shared/Types/` — Exported `--!strict` schemas (`ItemSchema`, `CombatTypes`, `ProfileTypes`)
- `src/Shared/Configs/` — Pure data tables (`BackpackTiers`, items, recipes, chapters, heroes, gear, pets)
- `src/Shared/Engine/` — Pure deterministic engine (`GridMath`, `SynergySolver`, `MergeEngine`, `BoardCompiler`, `CombatSimulator`, `EventLogCodec`) — keep Roblox-API-free for headless Lune testing
- `src/Lobby/Server/` — ProfileStore session authority, migrations, stamina, economy, `ProcessReceipt`
- `src/Lobby/Client/` — Lobby/Meta UI controllers and `TextChatService` UI
- `src/SubPlace/Server/` — Run session, simulation queue, arena snapshot handler, `BindToClose`
- `src/SubPlace/Client/` — `UILayoutController` (`SafeViewport 360×640`), `BagDragController`, inspector, `BattleReplayer`, audio
- `tests/` — Headless specs (`lune run tests/<name>.spec.luau`)
