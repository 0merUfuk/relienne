# Relienne: working notes for any agent

Read this before working here, and again after your context is compacted. Written 2026-12-08 by the Claude session that built the app, when the work moved to Codex.

Plan: [docs/final-plan.md](docs/final-plan.md) (F1–F9). History: [README.md](README.md), [docs/search-plan.md](docs/search-plan.md), [docs/mouse-pass.md](docs/mouse-pass.md). Hand-over records: `../game-canvas-agent/docs/continuity/`.

## Rules the owner set

- **Never write to the real board** (`~/Documents/Game Canvas/Skyscraper Cleaners.gamecanvas`) without the owner's yes. The one approved exception: the installed app brings new pictures, models and rounds in by itself.
- On that board, leave these to the owner: the decisions waiting in Needs You (24 on 2026-12-08), the 55 Purpose approaches (suggestions, not confirmed), and every setting, including which session-notes file is shown.
- Back up board, app and `canvas` command before replacing the installed app or changing the board.
- Game folders are only read.
- Never build into `build/DerivedData`: the owner's running app lives there.
- Never bypass `resource-guard`, not even for a quick compile. Exit 75 often means wait for capacity. Read the guard output before deciding whether waiting will help.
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

Test copy of the app (`build/uitest/Relienne Test.app`, its own bundle id). The script is not in git:

```bash
sh build/uitest/rebuild.sh
```

Open it on a **copy** of a board. A test copy looks for other games only beside that board:

```bash
open -g -n "build/uitest/Relienne Test.app" --args --board "<copy>.gamecanvas" --no-sync
```

Drop `--no-sync` to test sync. Release app and command:

```bash
cd app && xcodegen generate && resource-guard run -- xcodebuild -project Relienne.xcodeproj -scheme Relienne -configuration Release -derivedDataPath ../build/DerivedData-release build
```

```bash
cd core && resource-guard run -- swift build -c release --product canvas
```

Install, in this order:

1. Copy the board, the installed app and `~/.local/bin/canvas` into `build/backups/<date>-before-<what>/`; check with `diff -rq`.
2. Quit Relienne from its menu and confirm with `pgrep` that it is gone.
3. Replace `/Applications/Relienne.app` and `build/DerivedData/Build/Products/Debug/Relienne.app` with the Release app (`ditto`), then `codesign --verify --deep` it.
4. `install -m 755 core/.build/release/canvas ~/.local/bin/canvas`, reopen with `open -g`, run `canvas check`.

Checking by screen:

- Simulated clicks are not proof. A background accessibility press on the search field's ✕ does not clear it, and click checks fail under a locked screen even on good builds.
- The Debug click check's `graph` step fits the view itself, so judge centring with real clicks.

## Right now (2026-12-12)

- Merged `f4-screens` (`3a99c5c`) into `main`, rebuilt Release `Relienne.app` (`build/DerivedData-release/Build/Products/Release/Relienne.app`) and Release `canvas` (`core/.build/release/canvas`), and ran the full Swift suite: all 148 tests passed (`45 + 86 + 17`).
- Backed up the prior board, installed app, and `~/.local/bin/canvas` into `build/backups/2026-12-12-before-relienne/` (`diff -rq` verified).
- Installed `/Applications/Relienne.app` and updated `build/DerivedData/Build/Products/Debug/Game Canvas.app` and `~/.local/bin/canvas`; verified signatures (`codesign --verify --deep`) and launched `/Applications/Relienne.app`. Live board `canvas check` returned `problems: []`.
- Remaining open real-pointer checks in [mouse-pass.md](docs/mouse-pass.md): Finder drop, Purpose drag-to-approach, and observing the live Dock badge / silent notification in the background (this shell lacks Accessibility permission).
- The final review retry on 12 December produced inconclusive pointer results; a fixture need reached the app but the Dock and system notification were not observed. See `docs/final-review-2026-12-12.md`; do not claim closure while the checklist and fresh-session routing remain open.
- F7: `../game/games/skyscraper-cleaners/RELIENNE.md` (linked by `AGENTS.md` and `CLAUDE.md`) and the project-scoped `relienne` skill (`../game-canvas-agent/skills/relienne/SKILL.md`, linked into `.claude/skills/` and `.agents/skills/` under `games/skyscraper-cleaners/`) are wired for Skyscraper Cleaners. Fresh-session instruction loading in a newly launched SC chat remains unverified here.
- On 13 December, `codex debug prompt-input` confirmed fresh Codex prompt assembly includes the game-scoped instruction and skill in the game-context directory, but not in `know-how`. The existing game-session bridge now points to the scoped instructions; actual Claude routing and existing-session receipt remain unverified. See `docs/mouse-pass.md`.
- F8: Private GitHub backups live at `0merUfuk/relienne` (source) and `0merUfuk/relienne-board-backup` (Skyscraper Cleaners board).
- F6/testing artifacts still live under `build/f6/` and `build/f4-worktree/`. Keep `resource-guard` active on all Swift/Xcode builds.
