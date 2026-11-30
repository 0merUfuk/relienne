# Game Canvas

A native macOS app that shows a game's decisions, iterations and live session activity on a second monitor. Humans and agents both read and write it. Its files stay the source of truth; there's no database.

**Status:** design phase. The complete native walkthrough (28 screens, `design/walkthrough/`) is waiting for the owner's final approval: https://claude.ai/artifact/9JphHUktDjeQCY22fQJvkF. The app isn't built yet.

- Design walkthrough: https://claude.ai/artifact/FkEZXytUTnh6ZaKhdVp4Bs
- Identity: a gallery wall, neutral paper and graphite, one signature colour (Vermilion `#E8432A` light / `#FF5A3C` dark). Type: **B · System** (SF Pro, evenly spaced digits), chosen by the owner on 2026-11-30.
- Views over one set of data: **Library** (by topic, by date) and **Canvas** (freeform boards with connections).
- Agent integration and data format: `docs/agent-architecture.md` (tests in `spikes/storage/`).
- Review page (type, views, agents): https://claude.ai/artifact/Encvb5hX6xERunkRSAEwqB
- Stack (planned): SwiftUI for macOS, built with XcodeGen. Agents use a `canvas` command line tool and an MCP tool (the official MCP Swift SDK needs the owner's approval first).

## Folders

- `design/walkthrough/`: the current screens. Renderer: `design/native/Walkthrough.swift`. Older folders (`screens`, `screens-bw`, `native/screens`) are earlier rounds, kept as history.

- `design/native/`: the SwiftUI design renderer (`Render.swift`) and its screens. **Use these for type.** The older HTML mock-ups silently rendered Georgia and Helvetica.
- `design/screens/`: rendered screens in the Vermilion palette (design system, every view and state).
- `design/screens-bw/`: the same screens in pure black, grey and white, for comparison (https://claude.ai/artifact/Cy2ua1a7XJarm1nDomqhot).
- `design/mockups/`: the mock-up renderer (`ds.css` tokens and components, `gen.py` screens, `sys.py` the system sheet). The images it reads aren't kept here; they come from the game's `gen-contents`.
