# Final plan (2026-12-07)

The owner: "let's complete this… Create a last plan that will cover everything, and then you will proceed to that plan."

Checked against the original request (2026-11-29), the approved 28-screen design, the later requests (graph canvas, search, purpose) and the code.

## Steps, in order

| # | Step | You get | Done when |
|---|---|---|---|
| F1 | **New work arrives by itself** | New rounds, pictures and recorded decisions in the game folders (all copies) come onto the board when the app opens and while it runs. Nothing you changed is overwritten or removed. | The pictures missing today are on the board; a new file in a test game appears without a click. |
| F2 | **3D models and videos** | They appear in their rounds as cards with a still. Space or double-click opens them. Stills of models are rendered with the installed Blender. | A round with models and a video shows both, and they open. |
| F3 | **Round and decision details** (design 9, 25) | Date, who made it, model, cost, notes and prompt for a round; the comparison page a decision was made on, one click away. Only what the files actually say. | iter-101 shows its details; a decision with a page opens it. |
| F4 | **More than one game, and Settings** (design 26–28) | Add and switch games in the sidebar; General and Games settings; a notification when something needs you. | A second game is added, switched to and back. |
| F5 | **Second monitor** (design 24) | Library, Purpose and Canvas all work in a narrow or short window; the app reopens where you left it. | Checked at narrow sizes. |
| F6 | **Everything by real mouse** | Every button, menu, right-click, drag and shortcut tried in a real window; what breaks gets fixed. | A checklist with each item marked. Needs the screen for a short while. |
| F7 | **Game chats use it** | The chats of each game are told to record decisions, questions and new pictures' purpose on the board; "Copy for chat" on any picture. | **Needs the owner's yes** (it changes the game project's instructions). |
| F8 | **Backup** | A private GitHub copy of the app's code and of the board. | **Needs the owner's yes** (it uploads them). |
| F9 | **Finish** | Name and icon, chosen from a comparison page; a proper app in Applications; a short visual guide. | The owner picks and opens it from Applications. |

## Not in this plan
- Creating pictures inside the app (never asked).
- A plug-in for other AI tools (MCP): only if the `canvas` command proves awkward.
- The earlier monochrome-only palette and the search drop-down: replaced by choices the owner approved.

## How it is run
- No per-step approvals. Stops only where a choice is the owner's (F7, F8, F9, and the screen for F6).
- Built and tried on a copy of the board first. Before the installed app or the real board changes: a backup in `build/backups/`.
- Game folders are only read (F7 is the one exception, after a yes).
