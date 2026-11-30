# Game Canvas (working name)

A native macOS app that shows a game's decisions, iterations and live session activity on a second monitor. People and agents both read and write it. Its board files are the source of truth; there's no database. **The name and app icon come after the app is finished.**

## Status

| Step | What | State |
|---|---|---|
| Design | 28-screen native walkthrough ([page](https://claude.ai/artifact/9JphHUktDjeQCY22fQJvkF)) | approved 2026-11-30 |
| 1 | Core: file format, safe writes, lock rules, undo, health check (`core/`) | built, waiting for review |
| 2 | Library, read-only, from imported files | not started |
| 3 | Canvas | not started |
| 4 | `canvas` command for agents, live updates | not started |

No app window exists yet.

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
