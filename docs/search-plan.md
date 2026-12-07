# Finding pictures: typing and purpose (plan, 2026-12-07)

**Status: plan only. Nothing here is built. Each step needs the owner's yes.**

The owner tried five ways on real data and said they would use **purpose**, then asked for this plan with **typing** beside it. "Looks like this" and "Same round" become buttons on a picture.

## What typing does today (checked in the code and on the real board)
- It only searches decided things unless "Show Candidates" is on. Typing `bucket` shows **nothing**, though 28 pictures have it in their name. `squeegee` shows 1 of 29.
- The words must appear together, in order.

## Part A: typing
Changes only what the app shows. The board is not written.

| Step | You get | Done when |
|---|---|---|
| **A1. Typing finds everything** | While you type, unchosen pictures are included. Every word must match, in any order, including the topic. Decided ones come first. | `bucket` and `side bucket` show pictures; clearing the box restores the screen as it was. |
| **A2. Less clutter** | One tile per picture with "+2 versions". Texture files (7 by name) are hidden, with a line to show them. | No repeated tiles for `bucket`; the hidden ones can still be reached. |
| **A3. Two buttons on a picture** | **Same round** and **Looks like this** (colour and layout, no AI). | Both work on the real board's pictures; you judge whether "looks like" is useful. |

**One change to an earlier design:** results fill the main area as pictures (what you tried in the preview). The earlier mock-up had a small drop-down list (`design/walkthrough/22-search.jpg`); this plan drops it.

## Part B: purpose
Levels: **job → part → approach → pictures**.

| Step | You get | Done when |
|---|---|---|
| **B1. Judge the sorting first** | An agent sorts the 106 Tools pictures on a preview page. No app change, nothing on the board. You rename jobs and correct mistakes. | You say the sorting is good enough to build on. |
| **B2. Somewhere to keep it** | The core and the `canvas` command can store approaches. Tried on a copy of the board. | Tests pass; the copy's health check is clean; the older command still reads the copy. |
| **B3. The purpose view** | A third view beside Library and Canvas: levelled rows, the chosen path lit, the rest faded, pictures at the bottom. Read only. | You find a picture with it in the test app. |
| **B4. Correct it in the app** | Move a picture to another approach, confirm a path, see a "Not sorted yet" pile. Undo works. | You fix a wrong one without asking an agent. |
| **B5. Real board** | The confirmed sorting is written to your board (backup first), then the other parts are sorted the same way. | Needs your yes before anything is written. |

## How purpose is stored (technical choice)
One small file per approach, `purposes/<id>.json`: job, part (`topic`), name, picture ids, status.
- Matches the existing rule: one file per record, one writer, revision-checked, nothing deleted.
- `candidate` means an agent suggested it; `chosen` means you confirmed it, which a session cannot do without your words.
- Renaming an approach is one change. A picture can sit under several.
- A new folder and no new item type, because older tools reject unknown types. That older tools ignore the folder is **not yet tested** (B2 tests it).

## Order
A1, A2, then B1 (cheap, and it tells us whether purpose is worth building), then A3 and B2–B5.

## Not in this plan
- Searching the text of the rounds' prompts, so typing could match what was asked for and not only file names. Worth trying if A1 still misses things.
- New pictures sorting themselves. Game chats would have to know the `canvas` command, which needs a separate yes.

## Each build step
Built into the test copy of the app and a copy of the board, checked with real clicks, shown with captures. It replaces the app you use only after your yes, with the previous one kept.
