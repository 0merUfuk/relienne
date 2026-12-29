# Relienne

Relienne gathers a game's pictures, rounds and decisions into a board. The screenshot shows a disposable example game.

![Relienne showing the Library and Inspector for an example game](images/relienne-library-example.jpg)

- **Library** shows the pictures and decisions. Search by typing, open a picture to inspect it, and use Same Round or Looks Like This to find related work.
- **Purpose** organizes pictures by what they do for the player, part of the game and approach. Agent suggestions wait for your confirmation.
- **Canvas → Connections** shows pictures, rounds and decisions as a constellation web (Overview, Around it, and Outline). Click a dot to explore its connections, or drag between two dots to add a labelled line. **Studio Wall** gives you a space to arrange cards, frames and notes.
- **Needs You** shows questions and decisions waiting for your review. Questions open for 3 or more days are flagged as stale. Closing a question asks for an answer (which can become a decision in the same step) or a "no longer needed" reason. Reviewing decisions from game files groups likely duplicates together so you can confirm one group at a time. The Activity tab shows recent changes and session notes when you choose a notes file.
- **Add Game…** opens another game's folder. The sidebar switches between games. Add pictures with the + button or Shift-Command-A.
- **Candidate**, **Chosen** and **Locked** record your decisions. Archive puts an item away. Command-Z undoes your recent change.
- **Settings** controls appearance, game watching, session branches and protected copies of locked originals.

For the command line, run `canvas help`. Key commands for staying current with the app closed:

- `canvas sync --if-stale --no-models --quiet --as session-start` (default freshness window: 15 minutes; good for a session-start hook; imports new pictures and rounds headlessly and reminds about waiting decisions and stale questions).
- `canvas status [--short]` and `canvas find ...` report last synced time, waiting items/decisions, stale open questions, and matching decisions waiting for owner review.
- `canvas export decisions [--format markdown|json] [--since YYYY-MM-DD] [--status s]` generates a readable or JSON copy of decisions straight from the board (single source of truth).
- `canvas need --done <id> --if-rev n --answer "..." [--decision "<title>" --choose|--lock --owner-said "..."]` or `--not-needed "<reason>"`.

Skyscraper Cleaners has game-scoped instructions in its own folder; agents use focused queries and record relevant work as candidates or questions.

## Backups

The public source repository is `0merUfuk/relienne` (app history on `main`; scoped agent integration and approved icon artwork on `closure-snapshot-2026-12-12`), and the private board repository is `0merUfuk/relienne-board-backup` (a board snapshot). These are snapshots, not automatic ongoing backups. Dated local pre-install copies of the board, prior app and CLI are in `build/backups/2026-12-25-before-relienne-release/` and `build/backups/2026-12-25-before-relienne-audit/` (with earlier copies in `2026-12-12-before-relienne/` and `2026-12-13-before-closure-fixes/`).

To restore the board, clone the private board repository to a new location, then recreate the paths listed in `empty-directories.txt` inside `Skyscraper Cleaners.gamecanvas`. Run `canvas check --file '<restored path>/Skyscraper Cleaners.gamecanvas'` before using the copy. The board retains source file paths; game assets outside the board are not included. Protected `keep/` copies and previews are included. Never overwrite the live board without the owner's approval.
