# Game sketches

Quick Godot game prototypes, made from a phone with Claude Code and played
in the browser.

**Play:** https://luckyb4stard.github.io/game-sketches/

## Making a sketch
1. On the phone, open the Claude app → **Code** and pick this repo.
2. Describe it: *"New game called cave-jumper: tap to jump between floating
   rocks."* For multiplayer, where every player uses their own phone:
   *"Multiplayer game called crazy-eights: …"*
3. About 3 minutes later it's on the page above. If the old version still
   shows, open it in a private tab (the browser caches the old build for a
   few minutes).

Iterate the same way (*"in cave-jumper, make the jump less floaty"*). To
undo: *"revert your last change to cave-jumper"*.

## What's where
- `games/<name>/`: one Godot project per game
- `template/`: the starter project new games are copied from
- `server/`: the room server for multiplayer games (Cloudflare Worker)
- `lib/multiplayer/`: the Godot client for that server
- `.github/workflows/`: auto-merge and the web build

`CLAUDE.md` has the rules for writing games. `docs/PIPELINE.md` explains
how everything fits together, the settings that live outside the repo,
known gotchas, and open issues.
