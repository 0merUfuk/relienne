# Game Canvas (working name)

A native macOS app that shows a game's decisions, iterations and live session activity on a second monitor. People and agents both read and write it. Its board files are the source of truth; there's no database. **The name and app icon come after the app is finished.**

## Status

| Step | What | State |
|---|---|---|
| Design | 28-screen native walkthrough ([page](https://claude.ai/artifact/9JphHUktDjeQCY22fQJvkF)) | approved 2026-11-30 |
| 1 | Core: file format, safe writes, lock rules, undo, health check (`core/`) | approved 2026-11-30 |
| 2 | Library window, read-only, from imported files (`app/`, `core/Sources/BoardImport`) | built, waiting for review |
| 3a | Canvas: see and arrange cards (several canvases, tray, drag, pan, zoom, remove, undo) | built, waiting for review |
| 3b | Canvas: frames, notes, labelled connections, selecting several, right-click group actions | built, waiting for review |
| 4 | `canvas` command for agents, live updates, Needs You, session notices with Undo, two-edits-at-once choice, agent permissions | built, waiting for review. The command is installed at `~/.local/bin/canvas` (2026-12-01). **No game session has been told about it yet** |
| 5 | Add pictures from inside the app (drop, ⇧⌘A, toolbar +), change status (Candidate / Chosen), Lock with confirmation and a reason, Replace With Another, Archive, all with Undo | built, waiting for review. Checked on copies of the board only; real Finder drag-and-drop and the menus have not been tried by hand |
| G1 | Graph Canvas, step 1 of 7: the board worked out as a web (pictures, rounds, decisions, topics and the lines between them), read only. `canvas graph` prints it. No screen yet; the clickable preview was approved 2026-12-06 | built, waiting for review |
| G2 | Graph Canvas, step 2 of 7: the Overview in the app. Canvas tab → Graph shows the whole board as a constellation (topics, decisions, rounds, pictures). Pan, zoom, hover to light up neighbours, click to select (shared with the inspector), click a topic to filter, search dims the rest. Your card canvases moved under "My Layouts" (nothing deleted). Test copy only: not yet in the app you use | built, waiting for review |
| G3 | Graph Canvas, step 3 of 7: Around it. Click a picture, round, decision or topic-less thing and the Graph shows it in the middle with what it touches in a ring and what those touch in an outer ring, pictures as thumbnails (locked and chosen first, big rounds show 30 and say how many are left out). Click any neighbour to re-centre, "Whole board" or Esc goes back, topic click filters. Test copy only | built, waiting for review |
| G4 | Graph Canvas, step 4 of 7: Outline. Choose a topic in the sidebar (or click a topic in the Graph) with nothing selected and the Graph shows a tidy tree: topic, its decisions (ones with pictures first, locked first), each decision's pictures in a row (up to 8) with the round name. Click a decision or picture to open Around it; Esc goes back one step (selection, then topic, then whole board). Test copy only | built, waiting for review |
| G5 | Graph Canvas, step 5 of 7: the one small control at the top right of the Graph: Auto / Overview / Around it / Outline. Auto follows selection and topic (as in G3 and G4). The others force a look; Around it with nothing selected says what it needs; Outline by hand shows the chosen topic, else the selected thing's topic, else every topic. Esc steps back: selection, then topic, then back to Auto. Test copy only | built, waiting for review |
| G6 | Graph Canvas, step 6 of 7: drag from one dot onto another to join them with an arrow. A small box asks for words (then, replaces, same light, better than, or type your own, or no label); the join shows as a dashed arrow with its words in Overview, Around it and Outline. Undo in the message below (or Cmd-Z) takes it back, redo brings it back; nothing is deleted. Joining the same pair the same way twice says "Already joined that way". Test copy only; real mouse drags not yet tried | built, waiting for review |
| G7 | Graph Canvas, step 7 of 7: polish, speed and a real-window check. Join box now sits beside the dropped-on picture. Narrow window: back button shrinks to its arrow and the key hides, so nothing overlaps the Auto / Overview / Around it / Outline control. Speed on the full board (730 dots, release build): first Overview layout 0.19 s, relayout after a join 0.04 s, Around it and Outline about 1 ms. Checked with real mouse drags, real Undo click, real pan, real window shrink and grow, and light mode. Test copy only | built, waiting for review |
| S | Finding pictures ([plan](docs/search-plan.md)): typing searches every picture, **Same Round** and **Looks Like This** on a picture, and a **Purpose** view (what it does for the player → part of the game → approach) you can confirm and correct. `canvas purpose` for agents. Installed with the real board sorted as suggestions | built 2026-12-07; owner kept the sorting |
| F1 | [Final plan](docs/final-plan.md), step 1: new work arrives by itself. New pictures and rounds in the game folders come onto the board when the app opens and while it runs; new decisions written in the game files wait in Needs You for your tick. `canvas sync` does the same from the command line | built 2026-12-08, checked on a board copy and a made-up game |
| F2 | Final plan, step 2: 3D models and videos are cards in their rounds, each with a still (the installed Blender draws the models, a few at a time in the background). Space or double-click plays a video, or opens a model as a 3D view you can turn. One card per model name per round (GLB first, then `.blend`, FBX, OBJ) | built 2026-12-08 |
| F3 | Final plan, step 3: round details in the side panel, read from the round's own files: date, who made it, model, cost, notes, prompt, its folder and comparison page. A line the files don't have is left out | built 2026-12-08 |

## Run the app

```bash
cd app && xcodegen generate && resource-guard run -- xcodebuild -project GameCanvas.xcodeproj -scheme GameCanvas -configuration Debug -derivedDataPath ../build/DerivedData build
```
```bash
open "build/DerivedData/Build/Products/Debug/Game Canvas.app"
```

The copy you use is `build/DerivedData/…/Game Canvas.app`. Don't rebuild into that folder while the app is open: build into `build/DerivedData-uitest` to test, then quit the app and copy the new one over it (it was switched this way on 2026-12-02). Since 2026-12-07 that copy is a **Release** build with the Graph (G1–G7), built into `build/DerivedData-release` and copied over: the Debug command above would replace it with a much slower graph. The app and board from before that install are in `build/backups/2026-12-07-before-graph/`; the app, board and command from before the search and Purpose install are in `build/backups/2026-12-07-before-search/`.

First run: pick a game, check what the importer found, press Import. The board is created in `~/Documents/Game Canvas/`. Game folders are only read.

**After that, new work arrives by itself.** While the app is open it watches the game folders (and looks again every two minutes). It only adds: pictures arrive as candidates, nothing you changed is overwritten, and something you archived stays away. A decision found in the game files is never recorded on its own; it waits in Needs You, and what you leave unticked isn't asked again.

**What the importer reads:** every copy of the game folder (main checkout and git worktrees), pictures, videos and 3D models at the top of each `gen-contents/iter-NN/` (not subfolders; git-lfs placeholder files are skipped), `Decision (owner, …)` lines in `_notes.md`, and headline entries of `docs/direction-log.md`. It never guesses: unclear records go to "Needs your eye". Only clear records that name their pictures, or are locks, start ticked.

Developer checks: `board-stress preview <game>` (reads only), `board-stress import <game> <new test board>`, `board-stress check <board>` (reads only). Debug builds accept `--board`, `--game`, `--snapshot <folder>` and `--auto-import` (only with `--board`). Offscreen snapshots don't draw system glass, so the sidebar and the selected toolbar tab appear blank in them.

**Click check (Debug):** `--click-script <file> --board <test board>` makes the app send clicks and keys to its own window and print what changed (steps are listed in `app/Sources/ClickCheck.swift`). It needs neither the screen nor the pointer. Add `--as-focused`: a background window ignores the first click on its content, as Mac apps do by default, and this makes the views take it. It stands in for a window in front; it isn't a real mouse. Run it from a copy of the app with its own bundle identifier, built into another `-derivedDataPath`, so the copy you're using isn't replaced.

## Canvas

Drag a thing up from the tray (or double-click it) to put it on the open canvas. Drag cards to move them, two-finger scroll or drag the background to pan, pinch or ⌘-scroll to zoom, ⌘0 to fit. Space is Quick Look, Return or double-click opens the card in Library, ⌫ takes it off the canvas (it stays in Library). Edit ▸ Undo covers placing, moving and removing. Double-click a canvas name to rename it; only an empty canvas can be removed. The tray follows the sidebar topic and Show Candidates. The card you moved last lies on top.

- **Notes:** double-click empty space (or ⇧⌘N, or New Note). Return keeps it, ⌥Return makes a new line, clicking away keeps it. An empty note is never created. A note taken off a canvas waits in the tray, because Library doesn't list notes.
- **Several cards:** Shift- or ⌘-click, or Shift-drag a box. They move and are removed together. ⌃⌘T tidies them.
- **Frames:** ⌘G puts the selection in a named frame. Drag the name to move the frame with the cards inside it, drag the corner to resize, double-click the name to rename. ⌫ removes the frame and keeps the cards. Zoomed out below 80%, double-clicking inside a frame zooms to it.
- **Connections:** drag from a dot on a card to another card, or select two and press ⌘L. Type words or pick common ones; they're optional. Click a line's words (or its dot) to change or remove it. A line shows on every canvas that has both of its ends.

## Changing things yourself

- **Add pictures:** drop files or a folder on the window, press ⇧⌘A, or use the + button. They arrive as candidates; the originals stay where they are. Pictures already on the board are reported, not added twice.
- **Status:** the status button in the inspector (or right-click a card) sets Candidate or Chosen, or locks. **Lock…** (⇧⌘L) asks first, shows the picture and takes an optional reason; a protected copy is kept. Unlocking asks again.
- **Replace With Another…** marks the old one superseded and links the new one to it. **Archive** puts a card away; nothing is deleted.
- Every one of these has Undo (⌘Z). An archive can also be undone later from the activity list.

## For agent sessions

```bash
cd core && resource-guard run -- swift build -c release --product canvas
```
```bash
core/.build/release/canvas help
```

To install or update the copy on this Mac (it doesn't update itself when the code changes), run this after the release build; `rm ~/.local/bin/canvas` removes it:

```bash
install -m 755 core/.build/release/canvas ~/.local/bin/canvas
```

`canvas help` is the guide agents read. The command always acts as a named session (`--as`), never as the owner. Every change names the `rev` it read (exit code 3 means someone changed it: read again). Marking something chosen or locked needs the owner's exact words (`--owner-said`). Nothing is deleted. This records who did what; it isn't security, since any program can edit the files, and `canvas check` reports that.

The app watches the board and updates as sessions work. A session's change shows a notice and an Activity entry with Undo (while nothing has changed it since). `canvas need` puts a request on top of Library and in Needs You. If a session changes or removes a note you're editing, nothing is overwritten: you choose. Settings ▸ Agents turns off sessions' locking or Needs You items.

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
- Views over one set of data: **Library** (by topic, by date), **Purpose** (job → part → approach → pictures) and **Canvas** (graph, and freeform layouts with connections).
- Data and agent access: `docs/agent-architecture.md`.
- Current screens: `design/walkthrough/` (renderer `design/native/Walkthrough.swift`). Other `design/` folders are earlier rounds; the HTML-drawn ones silently used Georgia and Helvetica.
