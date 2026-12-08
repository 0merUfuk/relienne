# Game Canvas: working notes for any agent

Read this before working here, and again after your context is compacted. Written 2026-12-08 by the Claude session that built the app, when the work moved to Codex.

Plan: [docs/final-plan.md](docs/final-plan.md) (F1–F9). History: [README.md](README.md), [docs/search-plan.md](docs/search-plan.md), [docs/mouse-pass.md](docs/mouse-pass.md). Hand-over records: `../game-canvas-agent/docs/continuity/`.

## Rules the owner set

- **Never write to the real board** (`~/Documents/Game Canvas/Skyscraper Cleaners.gamecanvas`) without the owner's yes. The one approved exception: the installed app brings new pictures, models and rounds in by itself.
- On that board, leave these to the owner: the decisions waiting in Needs You (24 on 2026-12-08), the 55 Purpose approaches (suggestions, not confirmed), and every setting, including which session-notes file is shown.
- Back up board, app and `canvas` command before replacing the installed app or changing the board.
- Game folders are only read.
- Never build into `build/DerivedData`: the owner's running app lives there.
- Never bypass `resource-guard`, not even for a quick compile. Exit 75 means wait; see "Right now" for the case where waiting does not help.
- The final plan is approved: work through it without asking at each step. Stop only for F6 (needs the screen), F7 (changes game chats' instructions), F8 (uploads), F9 (the owner picks name and icon).
- Do not tell game chats about `canvas` before the owner says yes. No MCP plug-in unless `canvas` proves awkward, and ask before adding its library.
- No name or icon proposals before the build is finished.
- Anything that runs a game on this Mac starts silent.

## How the owner likes to work

- Plain, short language. Say what is not done and what you did not check.
- Tests prove that it works, not that it looks right. Look at the real window before saying so, and show captures after a big milestone.
- Choices for the owner go on a visual comparison first, then one question with your recommendation.
- References are sources of ideas, never things to copy.
- Cross-game rules: `/Users/omerufuk/Repositories/know-how/game-dev-playbook/RULES.md`. Record corrections and reasons in its `JOURNAL.md`.
- Claude's memory notes, which Codex does not load by itself: `/Users/omerufuk/.claude/projects/-Users-omerufuk-Repositories-game/memory/` (start with `MEMORY.md` and `game-canvas-app.md`).

## Build, test, install

Tests:

```bash
cd core && resource-guard run -- swift test
```

Test copy of the app (`build/uitest/Game Canvas Test.app`, its own bundle id). The script is not in git:

```bash
sh build/uitest/rebuild.sh
```

Open it on a **copy** of a board. A test copy looks for other games only beside that board:

```bash
open -g -n "build/uitest/Game Canvas Test.app" --args --board "<copy>.gamecanvas" --no-sync
```

Drop `--no-sync` to test sync. Release app and command:

```bash
cd app && xcodegen generate && resource-guard run -- xcodebuild -project GameCanvas.xcodeproj -scheme GameCanvas -configuration Release -derivedDataPath ../build/DerivedData-release build
```

```bash
cd core && resource-guard run -- swift build -c release --product canvas
```

Install, in this order:

1. Copy the board, the installed app and `~/.local/bin/canvas` into `build/backups/<date>-before-<what>/`; check with `diff -rq`.
2. Quit Game Canvas from its menu and confirm with `pgrep` that it is gone.
3. Replace `build/DerivedData/Build/Products/Debug/Game Canvas.app` with the Release app (`ditto`), then `codesign --verify --deep` it.
4. `install -m 755 core/.build/release/canvas ~/.local/bin/canvas`, reopen with `open -g`, run `canvas check`.

Checking by screen:

- Simulated clicks are not proof. A background accessibility press on the search field's ✕ does not clear it, and click checks fail under a locked screen even on good builds.
- The Debug click check's `graph` step fits the view itself, so judge centring with real clicks.

## Right now (2026-12-08)

- F1–F3 are installed. F4's core is on `main`; its screens are on `f4-screens` (f9c1f39) and **have never been compiled**. `main` has moved on by this file only: rebase the branch onto it.
- Check F4 with a made-up second game: add it, switch both ways, reopen. Then pause watching, session branches, locked copies, old-file review, session notes, appearance, boards folder, Dock badge, and a notification (no sound, only while the app is in the background).
- F4 adds a "Session notes" list under Activity. It does **not** add decision evidence to the inspector (the final audit says it does); the Decision Page button was already on `main`.
- Not checked by real mouse or keyboard: Space and double-click on videos and 3D models, Open Folder, Comparison Page, the arrival notice's count, and the Canvas tab staying highlighted while Library is shown.
- **The guard is broken, not busy.** `~/Library/Caches/local-resource-guard` was emptied around 08:17; the cause is unknown. Eight old records (2 completion receipts, 6 abandonment receipts) are checked against folders that are gone, so every build on this Mac gets exit 75. Recreating the folders will not match their recorded identity.
- Claude recommended moving those eight run records and their receipts from `~/Library/Application Support/local-resource-guard/` into a dated backup folder there. **The owner has not answered.** Ask first, and check for live runs again: one Skyscraper Cleaners run was active that morning.
- Before the guard broke, the owner was told: daily use about 8 December, finished about 10 December.
