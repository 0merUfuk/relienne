# Relienne: working notes for any agent

Read this before working here, and again after your context is compacted. Written 2026-12-08 by the Claude session that built the app, when the work moved to Codex.

Plan: [docs/final-plan.md](docs/final-plan.md) (F1–F9). History: [README.md](README.md), [docs/search-plan.md](docs/search-plan.md), [docs/mouse-pass.md](docs/mouse-pass.md). Hand-over records: `../relienne-agent/docs/continuity/`.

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

Test copy of the app (`build/uitest/Relienne Test.app`, isolated bundle id `com.omerufuk.gamecanvas.uitest`). When needed for UI tests, build Debug into `../build/DerivedData-uitest`, copy `Relienne.app` to `build/uitest/Relienne Test.app`, set `CFBundleIdentifier` to `com.omerufuk.gamecanvas.uitest` (and display name `"Relienne Test"`), and ad-hoc sign it (`codesign --force --deep --sign -`). Remove `build/uitest/` and `build/DerivedData-uitest/` again during cleanup after tests finish.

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

## Right now (2026-12-29)

- Trust & freshness pass shipped on top of the Dec 25 performance/UI audit:
  - Closing a Needs You item requires `--answer` or `--not-needed` (CLI and `ResolveNeedSheet`), with optional decision creation in the same step (`--decision` + `--owner-said` for `chosen`/`locked`), `answer`/`notNeeded`/`decisionId`/`fromNeed` schema fields, and a reminder when `--answer` omits `--decision`.
  - Headless `canvas sync --if-stale [--max-age 15] --no-models --quiet` persists `lastSyncedAt` and compact `pending` summaries (waiting models, files, and decisions) in `.sync/state.json`.
  - `canvas find` and `canvas status [--short|--json]` report last synced time, waiting counts, stale open questions (≥ 3 days), and matching pending decisions waiting for owner review.
  - `canvas export decisions [--format markdown|json] [--since YYYY-MM-DD] [--status s]` generates a read-only decision copy from the board (single source of truth).
  - `DecisionGrouping` and `DecisionReviewSheet` group likely duplicate decisions together (`Keep Best`, `All`, `None`, per-group `Confirm N` / `Skip Group`) without dismissing the rest.
- Guarded checks passed: `cd /Users/omerufuk/Repositories/relienne/core && resource-guard run -- swift test` passed **158/158** (`47 + 93 + 18`), Debug/Release `Relienne.app` and Release `canvas` built cleanly.
- Verified pre-install backup (`diff -rq`) at `build/backups/2026-12-29-before-trust-fixes/`; installed Release `Relienne.app` (binary SHA-256 `29cd93988c7274b994f213724ab5f3e6bf9028876daf21fb7e5fae96bb7d4646`, `codesign --verify --deep --strict` OK) to `/Applications/Relienne.app` and `build/DerivedData/Build/Products/Debug/Relienne.app`, and Release `canvas` (`254d6202668dbed0cf35e0ea777f3e781014effd918260591239bcac4c5de09f`) to `~/.local/bin/canvas`. Temporary `build/uitest/` and `build/DerivedData-uitest/` removed. Live board `canvas check --json` returned `problems: []`.
- Earlier Dec 25 baseline: rebrand/Constellation (`ac232bb`, `fc91183`), `ConstellationLayout` + `graphNeedIDs` caching, Light/Dark/compact (`800×520`) UI audit across all 27 `app/Sources/` files, prior backups in `build/backups/2026-12-25-before-relienne-{release,audit}/`, F6 staging at `build/f6/f6-test/Relienne F6.app`, F8 repos `0merUfuk/relienne` (**public**) and `0merUfuk/relienne-board-backup` (**private**).
- Cross-repo follow-ups completed (2026-12-29): `SessionStart` hook (`canvas sync --if-stale --no-models --quiet --as session-start` + `status-line.ts --hook`) wired in `skyscraper-cleaners/.claude/settings.json`; `RELIENNE.md`, `relienne-agent/skills/relienne/SKILL.md`, and Leikhus `v0.4.1` updated so standalone `canvas` is the single board search (`relienne_*` MCP reads are opt-in); Leikhus Section 2 setup and GIS dossier library shipped (`v0.4.0`–`v0.4.1`). Note: Codex does not read `.claude/settings.json`, so auto-sync runs on Claude Code session start only.
- Open owner-only items remain in [mouse-pass.md](docs/mouse-pass.md) and [final-review-2026-12-12.md](docs/final-review-2026-12-12.md): foreground Notification Center prompt (outside fullscreen) + live Dock badge/silent notification, real-pointer Finder drop, real-pointer Purpose drag-to-approach (`AXIsProcessTrusted == false`), and F9 final owner acceptance.
