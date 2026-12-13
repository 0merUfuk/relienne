# Relienne — Antigravity closure handoff

Prepared 2026-12-13 for the owner to give to Antigravity agents. This is a work handoff, not proof of completion or permission to contact other sessions. Recheck the repository and current user instructions before acting.

## Assignment

Finish the remaining Relienne verification and closure work. The owner wants a simple shared, game-aware creative workspace that agents use in the background without loading the skill on unrelated work. Work autonomously within the approved scope, fix demonstrated defects, preserve existing work and report evidence. Do not call the project complete while required checks are unresolved.

The app is a native macOS SwiftUI app backed by a shared Swift core, a per-game board on disk and the `canvas` CLI. It is not just a skill. No MCP server, automatic updater or telemetry should be introduced as part of this work. Skyscraper Cleaners is active; other games are paused and outside the integration scope.

## Read first

1. `/Users/omerufuk/Repositories/game-canvas/AGENTS.md` — owner rules, build/install procedure and current state. User instructions take precedence over stale statements about approvals.
2. `/Users/omerufuk/Repositories/game-canvas/docs/mouse-pass.md` — full F6 checklist and chronological test evidence.
3. `/Users/omerufuk/Repositories/game-canvas/docs/final-review-2026-12-12.md` — F1–F9 requirements, verified evidence and open gaps; read alongside the newer December 13 entries in `mouse-pass.md`.
4. `/Users/omerufuk/Repositories/game-canvas/docs/final-plan.md` and `docs/relienne-guide.md` — approved scope and user guide.
5. `/Users/omerufuk/Repositories/game/games/skyscraper-cleaners/RELIENNE.md` — game-scoped agent contract; `/Users/omerufuk/Repositories/skyscraper-cleaners-sessions.md` — existing session bridge.

For historical Claude context, project `AGENTS.md` points to Claude memory and `../game-canvas-agent/docs/continuity/`. Consult what is necessary; do not assume a historical session has acknowledged a new instruction.

## Current verified state

- App project: `/Users/omerufuk/Repositories/game-canvas`, branch `main`, recorded HEAD `4bb1172b824e71afb905b804abd960e7ee71d1c8` before this handoff. Check for newer commits and concurrent work. `build/f4-worktree` is an older `f4-screens` worktree and contains the F6 fixtures; do not confuse it with main.
- The approved name is **Relienne** and the approved icon is the five-node mark. `/Applications/Relienne.app` and `~/.local/bin/canvas` are installed. On December 12, signature verification passed, installed executables matched main's Release build hashes, and a read-only live-board `canvas check` returned `problems: []`. Recheck current status instead of assuming those facts remain current.
- On December 12, a guarded run passed 148 Swift tests (45 + 86 + 17), and the agent fallback helper passed 7 Python tests. These do not prove real pointer behavior, visible notifications, or fresh Claude session routing.
- On December 13, `codex debug prompt-input` in the Skyscraper Cleaners **game-context directory** included its game-specific instruction and `game-canvas` skill catalog entry; the same inspection in the unrelated `know-how` directory included neither. This proves prompt assembly for those working directories only, not actual skill invocation or routing in Claude or an existing game session.
- The owner approved the SC-only instruction integration and private GitHub backups. The session bridge has a narrow Relienne pointer. No game chat was sent a message or resumed by Codex. The skill is read-only; the separate game instructions describe when explicitly authorized candidate, relationship and question writes are appropriate.
- Private backups: `0merUfuk/relienne` main contains app Git history; its `closure-snapshot-2026-12-12` branch contains the scoped agent integration and approved icon artwork. `0merUfuk/relienne-board-backup` contains a board snapshot, including `keep/`, previews and `empty-directories.txt`/`RESTORE.md`. Separate restores were compared and the restored board passed `canvas check`. These are snapshots, not automatic ongoing backups; the board backup does not contain original assets outside the board.
- Pre-install backup: `/Users/omerufuk/Repositories/game-canvas/build/backups/2026-12-12-before-relienne/`. A second pre-install copy exists in `build/f4-worktree/build/backups/2026-12-12-pre-relienne/`.
- Untracked `design/identity/app-icon-iter-*` and `app-name-iter-*` in the app checkout are pre-existing user work. Preserve them. The game ecosystem repository also has substantial unrelated changes; do not reset, clean, overwrite, or commit unrelated files.

## Critical safety and permissions

- The real board is `~/Documents/Game Canvas/Skyscraper Cleaners.gamecanvas`. **Never edit its decisions waiting in Needs You, Purpose suggestions, settings, or session-notes choice.** Do not write to it unless the owner specifically authorizes the write; the existing exception is the installed app's automatic imports.
- All behavioral testing and agent writes use disposable boards with isolated app preferences. Game source folders and assets are read-only except the previously approved, narrowly scoped SC agent instructions. Leave other games untouched.
- Before any replacement of the app, CLI or real board, create and verify dated backups of all three; quit the actual running app via its menu and confirm its PID is gone. Follow the current project's `AGENTS.md`, preserve the real board and provide rollback. Do not replace a running app in place.
- Every Swift or Xcode build must use `resource-guard`; never build into the owner's `build/DerivedData`. Exit 75 is not success: read the guard's reason, wait/retry if capacity is occupied, and never kill another process or bypass the guard. Use the Release derived-data path in `AGENTS.md`.
- Respect the active agent harness's computer-use and security permission rules. Do not change macOS privacy/security settings, accept notification prompts, send external messages, or disclose private content without the permission required by that harness. Do not contact/resume existing game sessions merely because this handoff mentions them; the owner explicitly requested no messages as part of the closure plan.
- Test GUI interaction on actual visible windows; simulated or background accessibility activation alone is not proof of mouse behavior. Distinguish a screen-control failure from an app defect. Never mark a checklist item passed without evidence.

## Fixture locations and safe launch

The signed isolated test app is `/Users/omerufuk/Repositories/game-canvas/build/f4-worktree/build/f6/f6-test/Relienne F6.app` with bundle identifier `com.omerufuk.gamecanvas.f6`, distinct from the installed app. Test boards are under `build/f4-worktree/build/f6/verify-boards/`; they are disposable copies and may contain fixture changes from prior passes. The Finder input is `build/f4-worktree/build/f6/inputs/f6-finder-drop.png`. Verify the app, board argument and process identity each time: the visual app title can look like the live app. At handoff, fixture process PID 88930 was running with the copied SC board and `--no-sync`; it may change.

From `/Users/omerufuk/Repositories/game-canvas`:

```sh
codesign --verify --deep --strict 'build/f4-worktree/build/f6/f6-test/Relienne F6.app'
open -g -n 'build/f4-worktree/build/f6/f6-test/Relienne F6.app' --args --board "$PWD/build/f4-worktree/build/f6/verify-boards/Second Game.gamecanvas" --no-sync
core/.build/release/canvas check --file "$PWD/build/f4-worktree/build/f6/verify-boards/Second Game.gamecanvas" --json
```

For sync/notification checks use the copied **Second Game** board and omit `--no-sync`; verify its configured source paths are fixture paths first. Never change real-board settings to facilitate a test. Use a new copied fixture when needed and preserve original game sources.

## Work to finish

### 1. Fix or work around the screen-control problem

Reproduce and diagnose with Antigravity's supported computer-use capability; use the active harness's documented mechanism rather than borrowing Codex's implementation or bypassing access control. Two displays were online: G24F 2 (main) and portrait G25F2. Prior failures included `noWindowsAvailable`, `windowNotFoundAtPosition((-217.0, 770.0))`, ScreenCaptureKit `-3811`, and Dock `timeoutReached`. Resetting the Codex computer-use kernel and moving the test window across displays restored screenshot capture and a coordinate click, and a blank-area Finder drag returned normally. A picture drag then returned normally but produced no board change. This is **not enough evidence** to classify a Relienne bug or a successful drop. Also respect real user activity: the control service once reported the user changed the app.

### 2. Complete F6 pointer and notification checks

- **Purpose:** on the copied SC board, select Tools and the suggested “Bucket and water” approach; drag the fixture “Bucket 3d” card to “Extra gear.” Record before/after UI counts and inspect the copied board's Purpose data and Activity. Confirm the intended association and persistence across reopen. A matching real drag that fails despite verified input is a bug to investigate in `app/Sources/PurposeViews.swift` and `AppModel+Purpose.swift`.
- **Finder drop:** on disposable Second Game, drag `f6-finder-drop.png` from Finder into the test window. Verify exactly one imported record, source and persistence using `canvas find --file <fixture-board> --text f6-finder-drop --json`, plus UI. Previous attempts returned `total: 0`; the gesture might have missed. Relevant handlers are `app/Sources/RootView.swift` and `AppModel+Owner.swift` (`PictureDrop`).
- **Dock and silent notification:** background a sync-enabled isolated app on the Second Game fixture, create a uniquely named fixture `need` with `--as`, and observe the Dock badge and system notification. Verify no sound with actual observation; record notification authorization and do not change permissions without the applicable gate. Prior fixture needs reached the in-app count and activity notice, but the system notification and badge were not observed. Relevant code is `app/Sources/Games.swift` (`attention`).
- Finish every still-unchecked group in `docs/mouse-pass.md` against existing evidence; do not redo already valid checks unless relevant code changes. Record app/board paths, input, expected and actual results, and use `canvas check` on modified fixtures. Add meaningful regression tests for actual defects; run appropriate guarded tests and build after changes.

### 3. Verify game-session routing

Use fresh-session inspection or a safe, owner-authorized test appropriate to the active harness to prove the SC `CLAUDE.md`/skill are discoverable from the **actual game session working directories**, not only the game-context folder. The shared bridge states the main Unity checkout is `/Users/omerufuk/Repositories/skyscraper-cleaners` and may reference historical worktrees that no longer exist; verify current paths. Do not infer that active Claude sessions read the bridge or skill merely because the files exist. Confirm unrelated/non-game tasks do not load or invoke it. Check `canvas` targets the intended game and follows revision/owner-approval protections on a fixture. Do not message other sessions.

### 4. Close only with evidence

After fixes and checks: run the full guarded Swift suite and any necessary targeted tests; verify signed app and CLI. If binaries change, follow the verified-backup, quit, install and rollback process in `AGENTS.md`, including `/Applications/Relienne.app`; then run a non-destructive live-board `canvas check` and verify owner-controlled state is untouched. Update `docs/mouse-pass.md`, the final review and the guide with exact results. If source changes, update the existing private backup without force-pushing or replacing concurrent work; verify a restore and document any gaps. Review F1–F9 and the owner's original requirements; identify open items and separate a technical test pass from the owner's visual acceptance. Ask the owner for the final F9 open/acceptance where necessary.

Return one concise report: what passed with commands/counts, fixes, app/backup locations, any unresolved limitation and the exact next action. Do not present partial work as full closure.
