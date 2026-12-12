# Game Canvas: working notes for any agent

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

## Right now (2026-12-11)

- The owner approved the **Relienne** name and the five-node logo. The guarded Release candidate is `build/DerivedData-release/Build/Products/Release/Relienne.app` in the `f4-screens` worktree (with **Copy for Chat**, the Search/Purpose/Needs You tab+focus fix, and expanded `PictureDrop` URL loading), and the Release `canvas` binary is `core/.build/release/canvas`. All 148 Swift tests passed (`45 + 86 + 17`).
- F1–F3 are installed. Keep the installed app at F1–F3 until the remaining F6 real-pointer checks complete and the pre-install backup is taken. [Screen checklist and evidence](docs/mouse-pass.md).
- Search/Purpose/Needs You tab sync + live `NSSearchField` focus preservation passed Debug `ClickCheck` with rendered captures. Real-pointer Finder drop, dragging a picture onto a Purpose approach, and live Dock badge / silent notification observation remain open (this shell lacks Accessibility permission).
- F6 uses separately signed test apps under `build/f6/` (`build/f6/f6-test/Relienne F6.app`) and disposable boards (`build/f6/verify-boards/`). Never use the fixture settings on the live board.
- The guard is admitting work (exit 75 occurs briefly when another session's Unity/build job runs on this Mac; wait and retry). Dated recovery backup: `~/Library/Application Support/local-resource-guard/backup-2026-12-08-missing-caches-181936`.
- On 12 December the owner approved game-scoped instructions for Skyscraper Cleaners and private GitHub backups of Relienne source and its board. Game instruction files were added; the CLI workflow was checked on a disposable board, but fresh-session instruction loading is unverified. Private backups were separately restored and checked; F6 remains open, see `docs/mouse-pass.md`. F9 installs Release `Relienne.app` in `/Applications` after F6 and backups.
