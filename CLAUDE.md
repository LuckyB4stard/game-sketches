# Game sketches

Quick game prototypes, played in a phone browser. Every push is auto-merged
into main and published to GitHub Pages (one page per game, plus an index).

## Layout
- `template/` – starter Godot project. Don't edit unless asked.
- `games/<name>/` – one complete Godot project per game (own project.godot).
- `.github/workflows/` – build + auto-merge. Don't edit unless asked.

## Rules
- Godot 4.7, GDScript, Godot 4 syntax only (CharacterBody2D, @export,
  @onready, signal.connect(callable), etc. – no Godot 3 APIs).
- Only change files in the game folder you were asked about.
- New game: copy `template/` to `games/<name>/` (lowercase-with-dashes),
  then set `config/name` in its project.godot.
- Keep the Compatibility renderer and the "Web" export preset unchanged –
  the web build depends on them.
- Players are on a phone: design for touch (tap, drag, on-screen buttons).
  Keyboard controls are an optional extra. The template is portrait
  720x1280 with stretch mode canvas_items / aspect expand; change the
  viewport size per game if landscape fits better.
- You can't run the game, so double-check node paths, signal names and
  scene/script references. When unsure, build nodes in code rather than
  writing complex .tscn files.
- Commit and push when done. No pull request needed.
