# Agent integration and data architecture (decision, 2026-11-30)

**Decision:** an open, versioned **file format** is the source of truth. One **shared core** (Swift package) is the only code that writes it. Agents use it through a **`canvas` command line tool**. An MCP server is a later, thin adapter over the same core, added only if the command proves awkward.

## Where it lives
One folder per game that macOS shows as a single file, e.g. `~/Documents/Relienne/Skyscraper Cleaners.gamecanvas` (or `~/Documents/Game Canvas/Skyscraper Cleaners.gamecanvas` for existing boards), **outside every git worktree**. All sessions write the same live copy. (Today iterations 82–101 exist only on two session branches, so data kept inside the repo would split the same way.)

```
manifest.json              format version, game name, folders where art may be found
items/<id>.json            one per thing: art, decision, note, link, iteration
links/<id>.json            a typed connection between two items
purposes/<id>.json         one approach: job, part, name, picture ids; candidate = suggested, chosen = the owner confirmed it
boards/<id>/board.json     a canvas
boards/<id>/place/<item>.json   where one item sits on that canvas (x, y, width)
activity/log.jsonl         append-only: who changed what, with the old value
thumbs/<fingerprint>.jpg   previews, so the board never goes blank
keep/<fingerprint>.png     a protected copy of every locked original
```

## One set of data, two views
Items exist once. **Library** is a query over items (by topic, by date). **Canvas** adds only placements and links. Removing a card deletes its placement, never the item. An item can sit on several canvases. New items wait in a "Not on this board" tray; nothing is auto-scattered or lost. Selection is shared when you switch.

## Write rules
- Every record has an `id`, a `rev` and the format version. A change must name the `rev` it read; a stale change is refused and the agent re-reads.
- Writes are validated, atomic (temp file, then rename) and logged. Nothing is hard-deleted: records are archived.
- Readers keep fields they don't know, so newer tools can add data (extensibility).
- Status: `candidate → chosen → locked → superseded`. Locking needs your words (`--owner-said`) and copies the original into `keep/`. **This is a record, not security:** any program that can write files could fake it. Every lock appears in Activity so you can undo it. The app writes through the same core (adding art, layout, notes, status). Whether sessions may lock at all is a setting; its default (on) awaits the owner's confirmation.

## Agent interface
```
canvas find --topic tower --status locked --json      canvas get <id> --json
canvas add art <file> --iter iter-101                 canvas update <id> --if-rev 3 ...
canvas decide <id> --if-rev 3 --lock --owner-said "Yes, lock them" --page <url>
canvas need "Slice review" --page <url>               canvas link <a> <b> --label "built from"
canvas place <id> --board look [--x --y]              canvas apply changes.json --dry-run
canvas schema        (prints the JSON Schema)         canvas check   (validates the whole workspace)
```
Built 2026-12-01; `canvas help` is the full list. Stricter than first drawn: `decide` also names a revision, and `--choose` needs the owner's words too, because a session never decides. `--dry-run` applies the batch to a throwaway copy. A real batch is not all-or-nothing: it stops at the first problem and says how far it got.

## Evidence (`spikes/storage/`, raw output in `results.txt`)
| Test | Result |
|---|---|
| 8 sessions × 40 writes, one shared file, no lock | **9 of 320 kept** |
| Same, one file per record / append log / locked file | 320 of 320 |
| Two branches each add a record: one shared file, plain log, SQLite | **merge conflict** |
| Same: one file per record | clean |
| Both branches change the same record | conflict (wanted: a real disagreement) |
| One branch moves a card, the other renames it | clean |
| 8 writers edit the same record: overwrite / revision check | **40** / 320 of 320 |
| Reading today's files: headline entries in one predictable shape | 36 of 128 |
| Iterations with a recorded decision line | 9 of 24 |

## Rejected
- **One big JSON file:** loses writes without a lock and collides on every merge.
- **SQLite as truth:** binary, can't merge, unreadable in a diff. It may be a rebuildable search index later.
- **A server inside the app:** agents would fail whenever the app is closed.
- **Parsing Markdown as live truth:** too irregular. A **one-time importer** proposes records from `gen-contents` and the direction log; you confirm them. The log stays your readable story.

## Repeated on the real core (step 1, 2026-11-30)
29 rule tests and the stress suite pass (`core/stress-results.txt`). To show they measure something, three rules were removed one at a time (stale-save check, owner's words, hand-edit detection): each made tests fail. With the cross-process lock removed, the same-record stress test kept 51 of 320 and failed.

| Real core | Result |
|---|---|
| 8 processes × 40 adds / × 40 edits of one record | 320 of 320 / 320 of 320 |
| 120 force quits during writes | no broken or lost records; leftovers reported as warnings |
| Git branches: both add, or move + rename / both change one thing | clean / conflict |
| 3,000 items: search / health check | 0.13 s / 0.24 s |

Found and fixed while testing: a change logged but never saved (force quit) appeared in Activity, and undoing it reverted the next real change; a picture under a locked decision could be swapped.

Choices made in the core: records are never deleted (removing a card archives its placement, so revisions never restart); each change is logged **before** the file is replaced, so the old value can't be lost; a picture's contents can't change.

## Not yet proven
Tested on one Mac's local disk. Force quits are covered; power loss is not (`fsync` doesn't force the drive's own cache). Syncing between two Macs is untested. Locks only protect tools that go through the core, and a program that edits files directly is detected by the health check, not prevented. 
## Command and live updates (step 4, 2026-12-01)
Eight `canvas` processes wrote to one board at once (80 adds and 80 edits of one record): none lost, health check clean. With the app open, 60 changes in 0.4 s all appeared. Idle, the watching app used no measurable CPU and wrote nothing.
