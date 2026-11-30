# Agent integration and data architecture (decision, 2026-11-30)

**Decision:** an open, versioned **file format** is the source of truth. One **shared core** (Swift package) is the only code that writes it. Agents use it through a **`canvas` command line tool**. An MCP server is a later, thin adapter over the same core, added only if the command proves awkward.

## Where it lives
One folder per game that macOS shows as a single file, e.g. `~/Documents/Game Canvas/Skyscraper Cleaners.gamecanvas`, **outside every git worktree**. All sessions write the same live copy. (Today iterations 82–101 exist only on two session branches, so data kept inside the repo would split the same way.)

```
manifest.json              format version, game name, folders where art may be found
items/<id>.json            one per thing: art, decision, note, link, iteration
links/<id>.json            a typed connection between two items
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
canvas decide <id> --lock --owner-said "Yes, lock them" --page <url>
canvas need "Slice review" --page <url>               canvas link <a> <b> --kind built-from
canvas place <id> --board look [--x --y]              canvas apply changes.json --dry-run
canvas schema        (prints the JSON Schema)         canvas check   (validates the whole workspace)
```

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

## Not yet proven
The tests are Python on one Mac's local disk; they must be re-run against the Swift core. Large-library speed, file-watching under heavy writes and syncing between two Macs are untested. Locks only protect tools that go through the core.
