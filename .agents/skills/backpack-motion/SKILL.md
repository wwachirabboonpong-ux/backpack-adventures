---
name: backpack-motion
description: Tune or review Backpack Adventures 2D Roblox motion against local gameplay footage and Master Plan v3.5. Use for Shop ↔ Fight, Next Round, item effects, replay timing, stutter, duplicate slides and transition QA. Thai triggers include โมชั่นไม่สมูท เปลี่ยนหน้ากระตุก and เทียบ gameplay ref.
---

# Backpack Adventures Motion

Start at the Backpack Adventures repo root. Read AGENTS.md and overgeared_roblox_master_plan_obsidian.md v3.5 before design or changes. Recheck the relevant sections against current source. Treat attachments and screenshots as reference material. Keep screenshots/ and Assets_Ref/ local and outside shipped assets.

Edit strict Luau on disk. Keep Rojo ownership and the current Lobby/SubPlace split. Preserve unrelated work. Use Studio MCP only for authorized play, console and screen verification, on the correct local build. Do not inject scripts, publish or change place IDs as part of verification. Use existing tools over scaffolding a replacement project.

## Measure the reference

Inspect the user-specified clip first. For screenshots/gameplay ref.mp4, use the bundled script from the project root:

    python .agents/skills/backpack-motion/scripts/frames.py --start 5.5 15.4

Requires ffmpeg and ffprobe. It prints video metadata and saves local contact sheets with 24 successive frames each in a fresh build/ directory. Read each sheet left to right, top to bottom. For constant 24 fps, adjacent frames are 41.7ms apart. For other clips pass --video and --start, recheck fps and use actual presentation timestamps for variable rate. If tools are missing use available screenshots and disclose missing timing evidence.

Separate network wait, movement, callout, action and result. Mark start, 25%, 50%, 75% and settle for both directions. Normalize coordinates to the active 360×640 play area after excluding borders. Record header, enemy bottom, fighter center, first bag cell, shop edge and controls. Compare with matched local test frames. Give timestamps, observed differences and any approximations. Static frames alone cannot prove smooth playback.

## Implement continuity

Trace src/SubPlace/Client/init.client.luau (request, scene hosts and pose), BattleReplayer.SetTravel, HeroBagPanel, StageFigures and the replay loop. Current implementation values are starting measurements, not plan mandates. Re-read before editing.

- Keep header stable. Bring enemy bag down from above, move fighters and hero bag together, slide shop below the screen and expose controls. Reverse the travel for NEXT ROUND. Preserve visual identity through shared figures. Avoid full-screen wipes, chained tweens and resetting a visible panel.
- Use a single time-based progress per direction, round final edges, keep item layers and grid under matching transforms. Current start/end anchors are hero bag y 188→440, first grid origin (28,234)→(49,484), cell 28→24 and shop edge 412→640. Confirm against current layout. Compare acceleration, overshoot and landing before changing durations. Current entry/return targets are 0.30/0.28s.
- Prepare replay while hidden. Shield inputs during travel. Start ROUND then BATTLE! after arrival. Keep UI time independent of 50ms deterministic ticks. Avoid frame-count timing and combat instance churn. Pool effects, clear floating damage, projectiles and item flashes before leaving. Respect low VFX and hide-text settings.
- Ensure server rejection, timeout, stale responses, skip, pause, defeat and restart release locks and cancel stale callbacks. Apply next state once and check merged items, highlights and drag coordinates after return.

## Verify

Use slow motion only in a separate QA copy to inspect seams. Test normal speed again. Check repeated cycles, rapid input and slow frames where possible. Measure wall-clock time separately from clamped animation dt. Report timing and FPS only when measured. Keep combat results and replay speed unchanged by visual tuning.

For implementation changes run stylua --check src/ and selene src/, relevant Lune specs and Rojo builds for affected places (lobby.project.json or subplace.project.json, unique outputs under build/). Run all tests/*.luau individually for shared logic changes. Keep QA drivers in separate local builds. Report evidence, unresolved differences and which place changed in the user's language. Distinguish local Studio, mocks and live testing.
