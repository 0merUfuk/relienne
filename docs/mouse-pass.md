# Real-mouse pass (F6): things to check

- Test copy, 2026-12-08: the top Library / Purpose / Canvas switch highlighted "Canvas" while Library was on screen (seen only in background screenshots).

## F6 checklist

Use the signed test copy and disposable boards. Record the input used and the result for each group.

- [x] Import and game switching. Add a fixture game, switch both ways, restart, and verify its view and settings return.
- [x] Second monitor. Move and resize the window, then reopen it. Check Library, Purpose and Canvas on the narrow and short layouts, with and without the inspector.
- [ ] Library and Purpose. Use typing and clear search, version groups, Same Round, Looks Like This, and Purpose navigation. Try drag-to-approach and the right-click actions on the copied board.
- [ ] Canvas. Check tabs reflect the displayed view. Try Graph modes, a labelled join, and layouts with dragging, note editing, grouping, shortcuts and Undo/Redo.
- [x] Media and source links. Try Space and double-click for video and models, then Open Folder, Decision Page and Comparison Page.
- [ ] Owner actions. Try Finder drag-and-drop and the Add, Choose, Lock, Replace, Archive and Undo interactions on the copies.
- [ ] Activity and Settings. Check Session notes, arrival counts, Needs You, conflict handling, appearance, change boards folder, paused watching, worktree scanning, locked copies and old-file review. Verify the Dock badge and a silent notification while the test app is in the background.

## Screen pass on 8 December 2026

Signed test app and isolated preferences at `build/f6/`, with a copied Skyscraper Cleaners board and disposable Second Game. The installed app and live board were outside this pass.

| Area | Verified in the real window | Still open |
|---|---|---|
| Games | Imported Second Game (1 round, 1 picture), switched both ways, and reopened on Second Game’s Purpose with worktree scanning still off. Returning to Skyscraper Cleaners restored My Layouts. | — |
| Window | macOS Top Left tiling produced an 800 × 572 point window. Captured Library, Purpose and Canvas with and without Inspector. Relaunch restored the compact size and Canvas with Inspector hidden. | Second physical display. System Information listed the built-in LCD only. |
| Library and Purpose | Typed `iter-111` (8 results); cleared to the full Library with the keyboard. Same Round opened `iter-101`. Looks Like This showed ranked results and the two-version strip. Purpose showed its three levels. | Version selection, search clear button, drag-to-approach and right-click actions. |
| Canvas | Main view selection matched Library, Purpose and Canvas. Opened Graph Overview and My Layouts. Note shortcut, entry, Undo (8 → 7) and Redo (7 → 8) worked. The note returned after restarting. | Other Graph modes, labelled join, card drag and grouping. |
| Media and links | Space opened a real Quick Look panel with the fixture MP4 in its movie preview. | Double-click, both model inputs and source links. |
| Owner actions | — | Finder drag-and-drop, Add, Choose, Lock, Replace, Archive and its Undo. |
| Activity and Settings | Selected the fixture’s own markdown file and saw its dated entry under Session notes. A fixture question counted as exactly one in Needs You. Two added media records produced the arrival line “…and 1 more change.” | Conflict handling, appearance, boards folder, paused watching, locked copies, old-file review, Dock badge and silent background notification. |

Both disposable boards returned zero problems from `canvas check`. The full F6 checklist is open. The screen control returned `input_required did not complete within 10 MRTR rounds` during the first double-click attempt, so that interaction has no pass.

## Relienne Release screen pass on 9 December 2026

The guarded Release build succeeded, all 148 Swift tests passed, and macOS verified both the production bundle and the separately signed `build/f6/Relienne F6.app`. The approved icon file matches its bundled resource byte for byte. Relienne opened a disposable board and appeared in the app menu.

| Area | Verified | Still open |
|---|---|---|
| Window | System Information still listed only the built-in LCD. The 800 × 572 compact pass above already covers the window size. | Move and reopen on a second physical display. |
| Media and links | Space opened the converted model from the older test build. Relienne double-click opened `02-f6-video.mp4` and `03-f6-model.usdz` in real Quick Look panels. Open Folder selected `iter-01` in Finder. Safari received the exact public fixture Decision Page and the synthetic Comparison Page URL. | — |
| Owner actions | Chosen persisted for the fixture video. Lock changed the fixture decision to Locked. Archiving the fixture model removed it, and Cmd-Z brought it back. | Add, Finder drop and completing Replace. |
| Activity and Settings | Paused watching, changed the locked-copy setting, chose Light, picked an alternate fixture boards folder, and saw that folder and appearance restored after relaunch. The empty old-file review showed a clear result. | Conflict handling, review with pending items, verifying a protected original after moving it, Dock badge and silent background notification. |

The screen integration timed out during testing and reported user interaction during the Replace attempt. No pass was recorded for Replace. All three fixture boards were checked after this pass. The installed app and live board were outside this pass.

## Additional fixture pass on 10 December 2026

- Add Pictures imported `f6-picker.png`, confirmed with `canvas find`.
- Replace changed the disposable model to superseded and created a `replaces` link to the fixture picture.
- A concurrent CLI edit while the note was being edited produced a conflict sheet with both texts. Keep Both produced two visible note cards.
- Shift-selected both note cards and Command-G created a frame containing both. Right-click exposed Edit Note and Remove from Canvas.
- Graph Outline rendered the selected Tools topic. Around it reported that a selection was required.
- Old-file review listed the synthetic fixture decision unchecked.
- Coordinate clicks and drags returned `noWindowsAvailable` even when the accessibility tree showed the window. A later window query returned `timeoutReached`, including after reconnecting the computer-use session. Finder drop, graph join, card dragging, and the silent-notification check remain open.
- The second physical display check remains open. All activity used the disposable fixture; `canvas check` reported no problems afterward.

## Second-display retry on 10 December 2026

macOS reported two external displays, G24F 2 and portrait G25F2. Window → Move to G25F2 moved the fixture app onto the portrait display and its graph was visible there. After quitting and reopening, the Window menu again offered Move to G25F2, suggesting the app reopened on the main display. Retried once with the same result. The recorded frame after the second move identified G25F2. The restore-to-display check remains open.

## Further pass on 10 December 2026

- Fixed secondary-display restore in the Release candidate. Moving the signed fixture window to G25F2, quitting and reopening left it on G25F2, as shown by Window → Move to G24F 2. An invalid off-screen saved frame reopened visibly on an available display.
- A real mouse drag moved a fixture note. A drag between graph dots created “F6 visual reference”; `canvas graph --around f6-page` returned the labelled drawn connection.
- Enabled protected copies on the disposable board, verified the protected video matched its original, moved the fixture original, and opened the protected copy in Quick Look.
- Clicked the real search-clear button and saw six results return to the full Library. Clicked a second version and the inspector changed to its distinct filename.
- Starting in Purpose, entering a search and selecting Purpose can leave search results visible beneath the Purpose tab. An attempted fix interrupted typing, so it was reverted. This remains open.
- Dragging a picture onto a Purpose approach did not produce a recorded move in the first attempt. A retry returned `noWindowsAvailable`; it remains unverified.
- A fixture background activity increased Needs You to 4. A silent notification and Dock badge were not observed and remain unverified.
- All 148 Swift tests passed (45 + 86 + 17). Both modified fixture boards returned zero problems.

## Finder drop retry on 10 December 2026

Finder and an experimental test app were tiled alongside one another, and the fixture image was dragged toward the disposable Second Game library twice. No import appeared: `canvas find --text f6-finder-drop` returned `total: 0`. These attempts do not establish whether the drop handler failed or the screen-control drag missed its target; Finder drop remains unverified. The experimental app was not installed.

## Fixes and verified checks on 11 December 2026

- Fixed the Search/Purpose/Needs You tab mismatch (`AppModel.swift`, `LibraryViews.swift`, `RootView.swift`): typing a search from Purpose switches `kind` to `.library`, selecting Purpose or Needs You clears active search, and `LibraryContent` no longer steals `@FocusState` on appear or selection updates while text editing is active.
- Hardened `PictureDrop.url(from:)` (`AppModel+Owner.swift`) to resolve `public.file-url` payloads delivered as `URL`, `Data`, or `String` in addition to `loadObject(ofClass: URL.self)`. Verified non-blocking `NSItemProvider` decoding on macOS.
- Implemented **Copy for Chat** (`AppModel.swift`, `Inspector.swift`, `LibraryViews.swift`, `CanvasViews.swift`, `GameCanvasApp.swift`, shortcut `⌥⌘C`) to copy `[game] title (status) — id`, round/topic, file path, purpose path, page link, and `canvas get <id> --game "<game>" --json`.
- Verified via Debug `ClickCheck` + rendered captures (`build/f6/f6-debug/`) on the disposable Skyscraper Cleaners board: live `NSSearchField` character-by-character typing from Purpose (`"buc"` + 500 ms pause + `"ket"`) kept field-editor focus without selecting text and switched the tab to Library; selecting Purpose cleared search and restored Purpose; `Needs You` ↔ Search stayed consistent; **Copy for Chat** wrote the expected text to `NSPasteboard` and showed the notice.
- Rebuilt Release `Relienne.app` (`DerivedData-release`), Release `canvas` CLI (`core/.build/release/canvas`), and ran the full Swift test suite: all 148 tests passed (`45 + 86 + 17`). All disposable boards passed `canvas check`.
- Real-pointer / screen checks not run here (this shell lacks macOS Accessibility permission, `osascript` `-25211`): live pointer Finder drop, dragging a picture card onto a Purpose `ApproachChip`, and visually observing the Dock badge and silent background notification without `--no-sync`.

## Closure pass on 12 December 2026

- Signed test app: `build/f6/f6-test/Relienne F6.app` (`com.omerufuk.gamecanvas.f6`), opened with `--no-sync` on `build/f6/verify-boards/Skyscraper Cleaners.gamecanvas`.
- In Purpose, typed `buc`, paused, and typed `ket`: Library became selected, 45 results appeared, and the field still held `bucket` with focus. Moved the caret left twice and typed `z`: the field read `buckzet` and showed zero results. Selecting Purpose cleared the field and restored the Purpose view.
- Clicked Copy for Chat on the selected fixture picture; the clipboard contained the game, picture name and status, round, source file, Purpose path, and a game-scoped `canvas get` command.
- Two attempts to drag a fixture picture onto an approach failed at screen control with `noWindowsAvailable`; no application result is claimed. Finder drop, Purpose drag, Dock badge and silent notification remain open.
- A separate copy of Second Game under `build/f6/agent-integration/` was used for `canvas find`, `add note`, `need`, `activity`, and `check`: the two writes were attributed to `relienne-closure` and check returned `problems: []`. This tests the CLI workflow, not fresh-session instruction loading.
- Both private source and board backups were cloned and compared with their prepared snapshots. Git does not preserve empty directories, so the board backup records them separately; restoring the recorded empty directory produced a matching board and `canvas check` returned `problems: []`.

## Final review retry on 12 December 2026

- An attempted Finder drag from `f6-finder-drop.png` into the disposable Second Game app returned without an input error, but `canvas find --text f6-finder-drop` returned `total: 0`; the result is inconclusive.
- A Purpose drag selected the Platform sidebar topic and no association was verified. This is not a passing drag check.
- A fixture `need` with sync enabled increased Needs You from 2 to 3 and appeared in the app's activity notice. The Dock inspection timed out and Notification Center did not show the system notification; badge and silent system delivery remain unverified.
- The installed app signature verified, and app and CLI SHA-256 hashes matched the main worktree Release outputs. The live board's read-only `canvas check` returned `problems: []`.

## Routing and screen retry on 13 December 2026

- Added a narrow Relienne pointer to the existing Skyscraper Cleaners session bridge; no game session was messaged or resumed. The bridge instructs its sessions to read it each turn, but receipt by existing sessions is not established.
- `codex debug prompt-input` in `game/games/skyscraper-cleaners` included both the game-specific `AGENTS.md` instruction and the `game-canvas` skill catalog entry. The same inspector in `know-how` included neither. This proves fresh Codex prompt assembly for those working directories, not actual skill invocation or Claude routing.
- On the isolated test app, two Purpose drag attempts returned `noWindowsAvailable`. A tiled Finder drag toward the Second Game fixture produced no matching record (`canvas find` returned `total: 0`), so neither drag is a pass. Dock inspection returned `timeoutReached`.
- Retried background notification with sync enabled: fixture `need-26e49a0e34c149c1` was created after backgrounding the test app. Notification Center did not show it, and the subsequent app inspection failed with ScreenCaptureKit `-3811` (audio/video capture failure). Neither delivery nor silence was verified.

## Screen-control diagnosis on 13 December 2026

- Finder accessibility and screenshot capture worked; a pointer drag over an empty Finder area returned normally. The Mac reported both G24F 2 and G25F2 online.
- Reset the computer-use kernel and moved the isolated fixture window to G25F2 and back to G24F 2. An earlier drag returned `windowNotFoundAtPosition((-217.0, 770.0))`. After the reset, a coordinate click selected the expected Tools sidebar row, showing that clicks could reach this fixture window.
- A subsequent drag from the visible fixture picture to another approach returned normally but did not change the approach counts or add a board activity record. This remains inconclusive: the exercise does not establish whether the automated drag gesture was accepted by the app. A later attempt to switch to the canvas returned a screen-control report that the user had changed the app.
- Finder drop, a successful Purpose drag, Dock badge, silent notification and actual Claude session receipt remain open. No screen permission was changed and the live board was not touched.

## Antigravity closure pass and fixes on 13 December 2026

- **Screen control / computer-use:** Antigravity has no macOS desktop computer-use tool, and this shell reports `AXIsProcessTrusted() == false` (`CGPreflightScreenCaptureAccess() == true`). Per security and handoff rules, no macOS privacy/security settings were altered. Real-pointer Finder drag, Purpose card drag-to-approach, and live Dock badge / Notification Center visual observation remain open.
- **Finder drop root cause & fix:** An isolated `NSHostingView` + `NSDraggingInfo` diagnostic reproduced why `PictureDrop.performDrop` (`AppModel+Owner.swift`) could fail after returning `true`: deferring `NSItemProvider.loadItem` into an async `Task` runs after AppKit clears/invalidates the drag pasteboard (`NSItemProviderErrorDomain Code=-1000`). Replaced `.onDrop(of: [.fileURL], delegate: PictureDrop(...))` in `app/Sources/RootView.swift` with synchronous `.dropDestination(for: URL.self)` filtering `isFileURL`, and removed dead `PictureDrop`. Diagnostic verification confirmed `.dropDestination(for: URL.self)` extracts dropped file URLs synchronously across drag pasteboard teardown and coexists cleanly with `ApproachChip`'s inner `.dropDestination(for: String.self)`.
- **Background notification root cause & fix:** `~/Library/Preferences/com.apple.ncprefs.plist` showed neither `com.omerufuk.gamecanvas` nor `com.omerufuk.gamecanvas.f6` registered for notifications because `UNUserNotificationCenter.requestAuthorization(options: [.alert])` was only called inside `Games.swift` `attention()` while `!NSApplication.shared.isActive`. Added foreground `prepareNotifications()` (called on board open, app activation, and toggling the `notify` preference when `options.syncs` is active and not running `--click-script`), switched `attention()` from `needs.first` (oldest) to `needs.last` (newest), and set `content.sound = nil` explicitly.
- **Verification after fixes:**
  - Guarded Swift core suite (`cd core && resource-guard run -- swift test`): **149 tests passed** (`45 + 87 + 17`, including new `needsAreOrderedOldestFirstSoNewestIsLast()` in `LibraryTests.swift`).
  - Python fallback helper (`../game-canvas-agent/tests/test_find_assets.py`): **7 tests passed**; tested `find_assets.py` read-only against `games/skyscraper-cleaners/gen-contents/manifest.json`.
  - Isolated Debug `ClickCheck` on a disposable copy of `Skyscraper Cleaners.gamecanvas`: verified `Purpose` navigation (`Do the work > Tools > Bucket and water`), `move-to Extra gear` (31 → 30), `undo` (30 → 31), `drop-count` overlay capture (`drop-cover.png`), `type-search bucket`, and `copy-chat`; `canvas check` returned `problems: []`.
  - Backed up the live board, installed app, and `~/.local/bin/canvas` into `build/backups/2026-12-13-before-closure-fixes/` (`diff -rq` verified); built Release `Relienne.app` (`DerivedData-release`) and Release `canvas` under `resource-guard`; installed `/Applications/Relienne.app`, `build/DerivedData/Build/Products/Debug/Game Canvas.app`, and `~/.local/bin/canvas` (identical SHA-256 hashes and `codesign --verify --deep --strict` passed); launched `/Applications/Relienne.app` with `open -g` (PID `95082`); live board `canvas check` returned `problems: []` with 55 Purpose approaches, 0 needs, and `manifest.json` untouched.
- **Game-session routing check:**
  - `codex debug prompt-input` and `claude -p --no-session-persistence --model haiku --tools "" --output-format stream-json --verbose` (`system/init`) both discover `game-canvas` in `/Users/omerufuk/Repositories/game/games/skyscraper-cleaners` (`init skills has game-canvas: True`) and neither loads it in `/Users/omerufuk/Repositories/know-how` (`False`).
  - **Gap:** Actual session working directories in the bridge and repo — `/Users/omerufuk/Repositories/skyscraper-cleaners` (main Unity checkout), `-live`, `-look`, `-look-arms`, and `game/games/skyscraper-cleaners/.claude/worktrees/code-game-kickoff-981e1f` (and sibling worktrees) — do **not** have `CLAUDE.md`/`AGENTS.md`/`RELIENNE.md` or `.claude/skills/game-canvas` (Claude `init skills has game-canvas: False`, Codex `(no match)`). `skyscraper-cleaners-sessions.md` also still lists the deleted `/Users/omerufuk/Repositories/skyscraper-cleaners-slice` worktree. Claude's account hit its weekly limit (`resets Dec 16 at 1pm (Europe/Istanbul)`), preventing live Claude model replies.
  - Disposable-fixture `canvas` CLI checks verified `--as` required, `--as owner` refused, `--lock` without `--owner-said` refused, stale `--if-rev` exit `3`, `need` + `need --done`, `--game "Skyscraper Cleaners"` targeting, and `canvas check` `problems: []`.

## Rebrand, UI audit, F6 staging & F7 routing pass on 24–25 December 2026

- **Rebrand & Release baseline (`ac232bb`, `fc91183`):** Repository and companion folder renamed to `/Users/omerufuk/Repositories/relienne` and `/Users/omerufuk/Repositories/relienne-agent`, introducing Studio Wall, Dark Mode (`⇧⌘D`), and Constellation Space Map (`Connections`). Release install backed up to `build/backups/2026-12-25-before-relienne-release/`; live board auto-synced `iter-168` (`2026-12-25T14:34:02Z`) cleanly.
- **R1 performance caching & 27-file UI audit:**
  - Cached `ConstellationLayout.compute(graph)` and `graphNeedIDs` in `app/Sources/AppModel+Graph.swift` & `AppModel.swift` (`ClickCheck` `bench` on `1,074` nodes / `1,089` edges: Constellation `19.70 ms` → `2.55 ms`, `graphNeedIDs` `6.10 ms` → `1.56 ms`).
  - Audited and fixed all 27 files in `app/Sources/` across Light Mode, Dark Mode (`⇧⌘D`), and compact (`800×520`) windows (`AppHost.applyAppearance()` subtree sync, `ToolbarPillPicker` & `.glassEffect` Dark Mode ink, `detailWidth` toolbar compaction, `SidebarView` `GameList` divider/header, `InspectorView` scheme & wrapping, `RoundRow`/`LookAlikeView`, `PurposeViews`, `GraphViews` `LookPicker`/`Back`/clamping/`Tooltip`/`Legend`, `CanvasViews` bottom-dock thresholds & `CanvasTabs` scrolling, `CanvasExtras`, `SessionViews`, `DecisionReviewSheet`, `SettingsTabs`).
- **R2 builds, isolated `ClickCheck` & `Relienne F6.app`:**
  - Guarded `swift test` passed **153/153** (`45 + 91 + 17`); `relienne-agent` `pytest` passed **16/16**; Debug (`DerivedData-uitest`) and Release (`DerivedData-release`) builds succeeded. Backed up to `build/backups/2026-12-25-before-relienne-audit/` (`diff -rq` verified), installed Release `/Applications/Relienne.app` & `~/.local/bin/canvas` (`codesign --verify --deep --strict` passed), removed stale `UserDefaults` key (`windowView./Users/omerufuk/Repositories/game-canvas/build/ui-verify/Skyscraper Cleaners.gamecanvas`), and verified live board `canvas check --json` -> `problems: []`.
  - Isolated `build/uitest/Relienne Test.app` (`com.omerufuk.gamecanvas.uitest`) `ClickCheck` (31 Light, Dark, and `800×520` compact screenshots, `rc=0`) verified Library (`By Topic`/`By Date`/`Same Round`/`Looks Like This`), live `NSSearchField` typing from Purpose, Purpose `move-to Extra gear` (31 → 30) & `undo` (30 → 31), Studio Wall, PureRef Seamless Wall, Focus Mode, Minimap, Notes/Grouping/Connections + Undo/Redo, Constellation hover illumination (`Tools`, `146` nodes) / `Around It` (`iter-97`) / labelled joins (`M2 reference`), Lock/Replace/AgentSettings/SettingsTabs sheets, and `800×520` compact menus on a disposable copy (`canvas check` -> `problems: []`).
  - Staged `build/f6/f6-test/Relienne F6.app` (`com.omerufuk.gamecanvas.f6`) from Release `/Applications/Relienne.app` (`codesign --verify --deep --strict` passed; background launch verified on disposable copy).
  - Notification Center launch of `/Applications/Relienne.app` on disposable `Fixture.gamecanvas` processed external `canvas need` writes cleanly, but an active fullscreen game prevented foreground activation so no OS notification prompt appeared (`com.apple.ncprefs.plist` still has `[]` for `com.omerufuk.gamecanvas`).
- **R3 F7 routing & verification:**
  - Wired `CLAUDE.md`, `AGENTS.md`, `RELIENNE.md`, and `.claude`/`.agents` `relienne` symlinks in `/Users/omerufuk/Repositories/skyscraper-cleaners`, `-old`, `-visuals`, skill symlinks in `game/games/skyscraper-cleaners`, and scoped files + symlinks inside `<wt>/games/skyscraper-cleaners/` across all 6 `game` worktrees. `codex debug prompt-input` and `claude` `system.init` confirmed `relienne` skill & instruction discovery across all 10 SC directories and absence in `know-how` (and worktree root); live Claude replies were blocked by Claude's 5-hour usage limit.
- **Exact remaining owner-only physical steps:**
  1. Launch `/Applications/Relienne.app` (or `build/f6/f6-test/Relienne F6.app` on a board copy) outside fullscreen and accept the macOS notification authorization prompt.
  2. Background the app and create a fixture `need` on a disposable copy to visually observe the Dock badge and silent banner/Notification Center entry.
  3. Perform real-pointer Finder file drop onto the window (`DropCover` / `.dropDestination(for: URL.self)`).
  4. Perform real-pointer Purpose card drag-to-approach (`Bucket 3d` → `Extra gear`).
  5. Complete F9 final owner visual/workflow acceptance.
