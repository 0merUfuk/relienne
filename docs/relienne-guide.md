# Relienne

Relienne gathers a game's pictures, rounds and decisions into a board. The screenshot shows a disposable example game.

![Relienne showing the Library and Inspector for an example game](images/relienne-library-example.jpg)

- **Library** shows the pictures and decisions. Search by typing, open a picture to inspect it, and use Same Round or Looks Like This to find related work.
- **Purpose** organizes pictures by what they do for the player, part of the game and approach. Agent suggestions wait for your confirmation.
- **Canvas → Graph** shows pictures, rounds and decisions as a web. Click a dot to explore its connections, or drag between two dots to add a labelled line. **My Layouts** gives you a space to arrange cards and notes.
- **Needs You** shows questions and decisions waiting for your review. The Activity tab shows recent changes and session notes when you choose a notes file.
- **Add Game…** opens another game's folder. The sidebar switches between games. Add pictures with the + button or Shift-Command-A.
- **Candidate**, **Chosen** and **Locked** record your decisions. Archive puts an item away. Command-Z undoes your recent change.
- **Settings** controls appearance, game watching, session branches and protected copies of locked originals.

For the command line, run `canvas help`. Skyscraper Cleaners has game-scoped instructions in its own folder; agents use focused queries and record relevant work as candidates or questions.

## Backups

The private repositories are `0merUfuk/relienne` (app history on `main`; scoped agent integration and approved icon artwork on `closure-snapshot-2026-12-12`) and `0merUfuk/relienne-board-backup` (a board snapshot). These are snapshots, not automatic ongoing backups. A dated local pre-install copy of the board, old app and CLI is in `build/backups/2026-12-12-before-relienne/`.

To restore the board, clone the private board repository to a new location, then recreate the paths listed in `empty-directories.txt` inside `Skyscraper Cleaners.gamecanvas`. Run `canvas check --file '<restored path>/Skyscraper Cleaners.gamecanvas'` before using the copy. The board retains source file paths; game assets outside the board are not included. Protected `keep/` copies and previews are included. Never overwrite the live board without the owner's approval.
