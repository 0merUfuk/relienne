import BoardCore

enum Help {
    static let text = """
    canvas — read and change the \(Product.name) board that the owner watches.

    THE RULES (the command enforces most of them)
    • Say which session you are on every change: --as <name>, or set CANVAS_SESSION. You never act as the owner.
    • Read before you change. update, decide, archive and need --done need --if-rev <the rev you read>.
      If someone changed it since, you get exit code 3: read it again, look at what changed, then retry.
    • Only the owner decides. --lock and --choose need --owner-said with the owner's exact words from this
      conversation. Never invent, paraphrase or reuse words said about something else. Attach --page if you have it.
    • Nothing is deleted. archive hides a thing; every change shows in the owner's Activity with Undo.
    • Use need when you are waiting on the owner, and need --done when you no longer are.

    READ
      canvas find [--type art|decision|note|iteration|need] [--topic t] [--status candidate|chosen|locked|superseded]
                  [--text words] [--iter iter-NN] [--limit n] [--archived]
      canvas get <id>            one thing, its file, canvases and connections
      canvas boards              the canvases
      canvas graph [--around id]  the board as a web: counts, or everything one line away from a thing
      canvas activity [--limit n]
      canvas check               validates the whole board
      canvas schema              the JSON Schema of every record

    ADD AND CHANGE
      canvas sync [--dry-run]    put pictures and rounds that are new in the game folders on the board. The app
                                 does this itself while it is open. Decisions are left for the owner.
      canvas add art <picture file> [--title t] [--topic t] [--iter iter-NN]
      canvas add decision <title> [--art id,id] [--topic t] [--quote words] [--page url] [--id id]
      canvas add note <words> [--topic t] [--id id]
      canvas update <id> --if-rev n [--title t] [--topic t] [--text t] [--quote words] [--page url]
      canvas decide <id> --if-rev n (--lock | --choose | --candidate | --supersede) [--owner-said words] [--page url]
      canvas archive <id> --if-rev n
      canvas need <title> [--text t] [--page url]        canvas need --done <id> --if-rev n
      canvas link <from> <to> [--label "built from"]     canvas unlink <link-id>
      canvas board new <name>
      canvas place <id> --board <canvas> [--x n --y n]   canvas unplace <id> --board <canvas>
      canvas undo <entry-id>

    PURPOSE (find a picture by what it's for: job → part → approach → pictures)
      canvas purpose                                     the tree, and how many pictures aren't sorted
      canvas purpose add <approach> --job <job> [--part topic] [--art id,id] [--id id]
      canvas purpose put <id> --art id,id                canvas purpose take <id> --art id,id
      canvas purpose edit <id> --if-rev n [--title t] [--job j] [--part p]
      canvas purpose confirm <id> --if-rev n --owner-said words     only the owner confirms
      canvas purpose archive <id> --if-rev n             canvas purpose jobs <job>…   the order they're shown in
      What you add is a suggestion. Changing an approach the owner confirmed needs their words too.
      canvas apply <changes.json> [--dry-run]            a JSON list of commands; stops at the first problem

    WHICH BOARD
      The only board in ~/Documents/Relienne (or ~/Documents/Game Canvas) is used. With several, add --game "<name>".
      CANVAS_GAME or CANVAS_FILE (a board's path), or --file, work too.

    OUTPUT
      Add --json for machine-readable output. Exit codes: 0 done, 1 refused or not found,
      2 written wrong, exit code 3 means stale: read again.
    """
}
