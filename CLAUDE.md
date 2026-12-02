# Game sketches

Quick game prototypes, played in a phone browser. Every push is auto-merged
into main and published to GitHub Pages (one page per game, plus an index).

Before changing the workflows, the server, the build, or anything about the
setup itself, read `docs/PIPELINE.md` (how it fits together, settings outside
the repo, gotchas, past decisions). Keep it up to date when you change those.

## Layout
- `template/` – starter Godot project. Don't edit unless asked.
- `games/<name>/` – one complete Godot project per game (own project.godot).
- `.github/workflows/` – build, auto-merge, checks. Don't edit unless asked.
- `tools/check.sh` – pre-push check for games and the server (see Rules).
- `server/` – room server for multiplayer games (see below).
- `lib/multiplayer/room_client.gd` – Godot client for that server.
- `launcher/` – the site's home page (game grid with search and sorting).
  Built by `launcher/build.py`, which the web workflow runs. It also
  version-stamps each game (`launcher/stamp.py`: `?v=` links, new-version banner).

## Rules
- Godot 4.7, GDScript, Godot 4 syntax only (CharacterBody2D, @export,
  @onready, signal.connect(callable), etc. – no Godot 3 APIs).
- Only change files in the game folder you were asked about.
- New game: copy `template/` to `games/<name>/` (lowercase-with-dashes),
  then set `config/name` in its project.godot.
- Every game gets a launcher entry: `launcher/games/<name>.json`
  (`{"title", "description", "tags": [...]}`) and a square cover image
  `launcher/games/<name>.svg` (or .png/.jpg/.webp). Both are optional: without
  them the game gets its initials on a coloured tile and the name from project.godot. These files live
  outside the game folder so they don't end up in the game's build.
- Keep the Compatibility renderer and the "Web" export preset unchanged –
  the web build depends on them.
- Every game has a Share button on its first screen/menu (the template
  shows one). Wire any button with `Share.attach(button)` from
  `share/share.gd` (`const Share = preload("res://share/share.gd")`); it
  shares the game's title and plain link. Pass a title if `config/name`
  isn't the nice one: `Share.attach(b, "High Card")`. Don't change
  `config/name` of an existing game: `user://` save data is stored under it.
  In a Node2D scene, put Controls in a CanvasLayer so anchors work.
- Players are on a phone: design for touch (tap, drag, on-screen buttons).
  Keyboard controls are an optional extra. The template is portrait
  720x1280 with stretch mode canvas_items / aspect expand; change the
  viewport size per game if landscape fits better.
- You can't see or play the game, so double-check node paths, signal names
  and scene/script references. When unsure, build nodes in code rather than
  writing complex .tscn files.
- The default font has no symbols or emoji (♠ ♥ ★ ✓ ⚠ ...): draw shapes or
  use plain text. games/highcard/card_view.gd draws card suits as shapes.
- **Before pushing, run `tools/check.sh <game>`** for every game you changed
  (and `tools/check.sh server` if you changed `server/`), fix everything it
  reports, and run it again until it passes. It imports the game, parses
  every script and runs the main scene briefly with headless Godot (installed
  automatically at session start). If it says Godot isn't available, tell
  the user the game couldn't be checked. It can't catch gameplay bugs –
  only errors.
- Commit and push when done. No pull request needed.

## Multiplayer games
Turn-based games where each player uses their own phone. One shared room
server (`server/`, a Cloudflare Worker + one Durable Object per room) holds
every room's state; Cloudflare deploys it automatically when `server/`
changes on main. `games/highcard` is the reference example – copy its
patterns (menu, invite button, rejoin, redraw from view).

A multiplayer game has two parts:
1. **Rules on the server**: `server/src/games/<name>.ts`, registered in
   `server/src/games/index.ts` under the game's folder name. Implement
   `GameRules` from `server/src/rules.ts`:
   - The server is the authority: validate every action and throw
     `RuleError("...")` for illegal moves (shown to that player only).
   - `view(state, playerId)` is all that player's phone receives – never
     include other players' hidden information (hands, the deck, ...).
   - Use `ctx.shuffle` / `ctx.random`; keep state JSON-serializable and
     return new state from `action` rather than mutating.
   - Don't change `server/src/index.ts` or `rules.ts` unless asked.
2. **The Godot game**: copy `lib/multiplayer/room_client.gd` to
   `games/<name>/net/room_client.gd`. Create a `RoomClient` in code, set
   `game_id` to the folder name, and redraw the whole screen from `view`
   on every `state_changed`. Send moves with `send_action({...})`. No game
   logic on the client beyond what's needed for display.
   - JSON numbers arrive as floats: use `int()`.
   - Text input: use `await client.ask_text("Question")` (an HTML text box
     over the game); LineEdit doesn't open the phone keyboard in web builds.
     Don't use the browser's `prompt()` – it can leave the keyboard stuck.
   - Reading the room from the link, reconnecting, and keep-alive are
     handled by RoomClient.
   - Show a "Can't reach the server - retrying..." hint while
     `not client.online and client.trying_for > 4.0` (see highcard).

Testing: open the game on two devices, or in two browser tabs with `&p=2`
added to the second tab's link (gives that tab a separate player).
Locally (PC): `cd server && npm install && npm run dev`, then run the game
with `-- --server=ws://127.0.0.1:8787`.
