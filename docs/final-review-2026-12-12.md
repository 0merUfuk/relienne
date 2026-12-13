# Relienne completion review — 12 December 2026

Scope: the owner's approved F1–F9 plan, the later closure plan, and the original goal of an easy, shared, game-aware workspace with appropriately scoped agent use. This review records evidence and gaps; it is not acceptance of untested behavior.

| Requirement | Evidence | Status |
|---|---|---|
| F1–F3: automatic arrivals, video/3D, round and decision information | Installed baseline and subsequent fixture evidence in `mouse-pass.md`; recent Release tests cover import and data behavior. | Implemented; original full live-game acceptance predates this review. |
| F4: multiple games, settings and attention | Fixture import, switching and settings were exercised. A new fixture question appeared in Needs You and in the app's activity notice on 12 December. | Notification and Dock badge remain unverified. |
| F5: compact layouts and second monitor | `mouse-pass.md` records narrow/short fixture checks and secondary-display restoration. | Checked; automatic fallback was tested with an off-screen saved frame, not a physical unplug. |
| F6: complete real-pointer checklist | Search, media, links, graph joining, layout edits and owner actions have recorded fixture evidence. | Open. Finder-to-app drop and Purpose drag lack successful evidence; several checklist groups remain unchecked. Dock badge and silent system notification were not observed. |
| F7: game sessions use Relienne | Game-scoped `AGENTS.md`, `CLAUDE.md`, `RELIENNE.md`, and linked skill exist; a fixture CLI workflow recorded attributed changes and passed `canvas check`. The fresh Codex prompt inspector included the scoped instruction and skill in the game directory, and neither in the unrelated know-how directory. A pointer was appended to the existing game session bridge. | Actual Claude routing, skill invocation, and end-to-end use by an existing game session have not been demonstrated. The skill is explicitly scoped away from non-game work. |
| F8: private backup | Source and board repositories were private; independent local clones matched snapshots and restored board passed `canvas check`. The source repository's main branch now also contains the app's Git history. | Backup is not automatic or continuous; the board snapshot excludes game assets outside the board. The separate closure-snapshot branch includes the scoped agent integration and approved icon artwork. |
| F9: identity, installed app, guide | Owner approved name and icon; `/Applications/Relienne.app` runs, its signature verifies, and app/CLI hashes match Release outputs. Live board `canvas check` reports no problems. | Installed; owner opening and accepting the app as the final F9 criterion is not evidenced here. |

The shared foundation is a local board format, Swift core, app, CLI, and narrowly scoped retrieval skill. The CLI is available without the app, and the UI supports multiple games. Automatic per-game session behavior is a desired workflow, not yet verified in real fresh game sessions. This scope does not include an MCP server, autonomous asset generation, or adaptations of all OpenGame skills.

## 12 December retry

- Signed test app `build/f4-worktree/build/f6/f6-test/Relienne F6.app`, isolated bundle `com.omerufuk.gamecanvas.f6`, used only disposable boards.
- Finder drag of `f6-finder-drop.png` to the disposable Second Game window returned without a tool error, but `canvas find` returned `total: 0`; this does not establish whether the input missed or the handler failed.
- Purpose drag did not create a verified association. The resulting view instead selected the Platform sidebar topic; treat the test as inconclusive.
- With the test app backgrounded and sync enabled, a fixture `need` increased Needs You from 2 to 3 and produced an in-app activity notice. Dock inspection timed out and Notification Center did not show the system notification; silent delivery remains unverified.
- `/Applications/Relienne.app` passed `codesign --verify --deep --strict`; its executable and the installed CLI had identical SHA-256 hashes to the main worktree's Release outputs. A read-only `canvas check` of the live board returned `problems: []`.
- A new guarded Swift test run passed 148 tests (45 + 86 + 17); the agent helper's Python suite passed 7 tests. These results do not establish real-pointer behavior or session routing.

Do not mark the project closed until the open real-pointer checks and fresh-session routing are verified or the owner explicitly changes the acceptance criteria. No owner choices or board settings were altered during this review.
