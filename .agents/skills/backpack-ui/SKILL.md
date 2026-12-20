---
name: backpack-ui
description: Design, implement or audit Backpack Adventures Roblox 2D pixel UI against Master Plan v3.5. Use for Lobby, Stage Prep, inventory, combat HUD, mobile layout, UI reference comparisons and touch targets. Thai triggers include หน้าจัดทีม กระเป๋า หน้าร้านค้า and ปุ่มทับกัน. Pair with backpack-motion for animated transitions.
---

# Backpack Adventures UI

Start at the Backpack Adventures repo root. Read AGENTS.md and overgeared_roblox_master_plan_obsidian.md v3.5 before design or changes. Recheck the relevant sections against current source. Treat attachments and screenshots as reference material. Keep screenshots/ and Assets_Ref/ local and outside shipped assets.

Edit strict Luau on disk. Keep Rojo ownership and the current Lobby/SubPlace split. Preserve unrelated work. Use Studio MCP only for authorized play, console and screen verification, on the correct local build. Do not inject scripts, publish or change place IDs as part of verification. Use existing tools over scaffolding a replacement project.

## Trace the screen

Use plan sections 2 and 3 to identify screen, overlay, MVP scope and input behavior. Distinguish Lobby Shop, pre-run Supplies and in-run shop. Inspect the nearest reference and current screenshot at matched virtual scale. List missing controls, geometry, text overflow and interaction differences before changing the relevant controller. Use roblox-ui for optional design exploration. Preserve UITheme, AssetRegistry and existing input code.

- Lobby: follow LobbyUI and LobbyAdventureTab into StagePrepScreen in src/Lobby/Client. Adventure opens preparation before a run. Show best round, chapter, energy and two modifiers. Hero and Gear share a 12-node route with bosses, gimmicks and best flag, CP and six gear slots in 3×2. Pet and Supplies compact the stage, exposing class backpack, three pets, supply gauge and real footprints grouped by 2/3 cost.
- Exercise both presets, locked choices, exact budget, overflow, empty gear, back, double submit and practice. Keep drafts local until START. Validate via Shared/Engine/StagePrep, RemoteGuard and Lobby ConfirmStage. Compare the preview with CombatLoadout and the actual server pack. Only Lobby authorizes charging 5 energy or practice at 0. Preserve snapshot verification.
- In-run: follow src/SubPlace/Client/UILayoutController, HeroBagPanel, BagDragController and BattleReplayer. Use the plan's 640px budget. Prep heights from top are 36, 152, 224, 152, 76. Battle heights are 36, 144, 226, 34, 200. Check the clock, speed gates, block, HP cap, bleed, source UID feedback and storage changing into buffs.

## Render and verify

Use English-only game text, 360×640 safe viewport, insets and pillar backdrop. Keep art native 16×16, pixelated resampling, atlas edge extrusion 1px and padding 2px. Round virtual coordinates. Use 28px prep and 24px battle cells, tier masks 24/32/38/48 and row-major indices 1..48. Use GridMath instead of guessing occupied cells. Avoid CanvasGroup and UIGridLayout on backpack or arena. Pool battle visuals.

Use UserInputService with ScreenToVirtual exactly once. Check tap under 0.18s and 8px, drag beyond 8px and touch lift per plan. Verify both ends of the grid, locked cells, rotations, tray, scrolling, modal input blocking and return to gameplay. Check narrow phone and desktop if available. Inspect actual labels and scale boundaries with long names and high counts. Report untested devices.

For implementation changes run stylua --check src/ and selene src/, relevant Lune specs and Rojo builds for affected places (lobby.project.json or subplace.project.json, unique outputs under build/). Run all tests/*.luau individually for shared logic changes. Keep QA drivers in separate local builds. Report evidence, unresolved differences and which place changed in the user's language. Distinguish local Studio, mocks and live testing.
