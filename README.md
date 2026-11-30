# Game Canvas (working name)

A native macOS app that shows a game's decisions, iterations and live session activity on a second monitor. People and agents both read and write it. Its board files are the source of truth; there's no database. **The name and app icon come after the app is finished.**

## Status

| Step | What | State |
|---|---|---|
| Design | 28-screen native walkthrough ([page](https://claude.ai/artifact/9JphHUktDjeQCY22fQJvkF)) | approved 2026-11-30 |
| 1 | Core: file format, safe writes, lock rules, undo, health check (`core/`) | approved 2026-11-30 |
| 2 | Library window, read-only, from imported files (`app/`, `core/Sources/BoardImport`) | built, waiting for review |
| 3 | Canvas | not started |
| 4 | `canvas` command for agents, live updates | not started |

## Run the app

```bash
cd app && xcodegen generate && resource-guard run -- xcodebuild -project GameCanvas.xcodeproj -scheme GameCanvas -configuration Debug -derivedDataPath ../build/DerivedData build
```
```bash
open "build/DerivedData/Build/Products/Debug/Game Canvas.app"
```

First run: pick a game, check what the importer found, press Import. The board is created in `~/Documents/Game Canvas/`. Game folders are only read.

**What the importer reads:** every copy of the game folder (main checkout and git worktrees), pictures at the top of each `gen-contents/iter-NN/` (not subfolders; git-lfs placeholder files are skipped), `Decision (owner, …)` lines in `_notes.md`, and headline entries of `docs/direction-log.md`. It never guesses: unclear records go to "Needs your eye". Only clear records that name their pictures, or are locks, start ticked.

Developer checks: `board-stress preview <game>` (reads only), `board-stress import <game> <new test board>`. Debug builds accept `--board`, `--game`, `--snapshot <folder>` and `--auto-import` (only with `--board`). Offscreen snapshots don't draw system glass, so the sidebar and the selected toolbar tab appear blank in them.

**Click check (Debug):** `--click-script <file> --board <test board>` makes the app send clicks and keys to its own window and print what changed (steps are listed in `app/Sources/ClickCheck.swift`). It needs neither the screen nor the pointer. Add `--as-focused`: a background window ignores the first click on its content, as Mac apps do by default, and this makes the views take it. It stands in for a window in front; it isn't a real mouse. Run it from a copy of the app with its own bundle identifier, built into another `-derivedDataPath`, so the copy you're using isn't replaced.

## Build and test

On this Mac, builds go through the resource guard (never bypass it; exit 75 means wait).

```bash
cd core && resource-guard run -- swift test
```
```bash
cd core && resource-guard run -- swift run -c release board-stress
```

`board-stress sample <new-board-folder> <path/to/gen-contents>` makes a small real board to look at; `board-stress schema` prints the JSON Schema (published in `docs/board.schema.json`). Last stress output: `core/stress-results.txt`.

## Design

- Look: **B · System** type (SF Pro, evenly spaced digits), Vermilion `#E8432A` light / `#FF5A3C` dark, native macOS.
- Views over one set of data: **Library** (by topic, by date) and **Canvas** (freeform, with connections).
- Data and agent access: `docs/agent-architecture.md`.
- Current screens: `design/walkthrough/` (renderer `design/native/Walkthrough.swift`). Other `design/` folders are earlier rounds; the HTML-drawn ones silently used Georgia and Helvetica.
