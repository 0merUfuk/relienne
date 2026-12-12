# Game Canvas (Relienne) agent integration

A shared game-scoped skill (`skills/game-canvas/SKILL.md`) and a read-only fallback manifest helper (`find_assets.py`) for when `canvas` or a game's board is unavailable.

The Relienne CLI (`~/.local/bin/canvas`) is installed and documented via `canvas help` and [Skyscraper Cleaners `RELIENNE.md`](../game/games/skyscraper-cleaners/RELIENNE.md). Keep `find_assets.py` as a partial, literal-metadata fallback when no board is available:

```sh
python3 find_assets.py \
  --game-dir ../game/games/skyscraper-cleaners --query bucket
python3 -B -m unittest discover -s tests -v
```

`--game-dir` must identify the game context directory containing `gen-contents/manifest.json` and match the manifest's game ID. Search is literal, metadata-only, limited to five results by default, and reports partial coverage. It does not determine current owner approval, search worktrees, resolve synonyms, or modify records. The user and agent should use current decisions and session evidence before relying on a potentially stale manifest.

## Scope of agent discovery

This skill is intended only for active game-development tasks (not non-game coding or unrelated projects). For Skyscraper Cleaners, game-scoped instructions live in `../game/games/skyscraper-cleaners/RELIENNE.md` (linked from `AGENTS.md` and `CLAUDE.md`) and use `canvas` with `--game "Skyscraper Cleaners"` and `--as <session-name>` / `CANVAS_SESSION`. Keep read-only defaults intact unless the task explicitly calls for recording a candidate, relationship, purpose suggestion, or `need`, and never choose, lock, or confirm owner approaches without the owner's exact `--owner-said` words.
