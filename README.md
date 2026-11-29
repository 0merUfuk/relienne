# Game Canvas

A native macOS app that shows a game's decisions, iterations and live session activity on a second monitor. Humans and agents both read and write it. Its files stay the source of truth; there's no database.

**Status:** design phase. The complete walkthrough is waiting for the owner's final approval. Nothing is built yet.

- Design walkthrough: https://claude.ai/artifact/FkEZXytUTnh6ZaKhdVp4Bs
- Identity: a gallery wall, neutral paper and graphite, one signature colour (Vermilion `#E8432A` light / `#FF5A3C` dark). New York for art names, SF Pro for the interface, SF Mono for facts.
- Modes: **Now** (what's true, by topic) and **Timeline** (every iteration, by day), plus an iteration view.
- Stack (planned): SwiftUI for macOS, built with XcodeGen. Agents use a `canvas` command line tool and an MCP tool (the official MCP Swift SDK needs the owner's approval first).

## Folders

- `design/screens/`: rendered screens in the Vermilion palette (design system, every view and state).
- `design/screens-bw/`: the same screens in pure black, grey and white, for comparison (https://claude.ai/artifact/Cy2ua1a7XJarm1nDomqhot).
- `design/mockups/`: the mock-up renderer (`ds.css` tokens and components, `gen.py` screens, `sys.py` the system sheet). The images it reads aren't kept here; they come from the game's `gen-contents`.
