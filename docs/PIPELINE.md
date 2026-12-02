# How this repo works

Background for anyone (human or Claude) changing the setup: the build, the
workflows, the room server, or settings outside the repo. For writing games,
CLAUDE.md is enough.

## The flow

```
Phone: Claude app → Code → "make/change game X"
  → Claude Code (cloud) pushes a claude/<something> branch
  → auto-merge.yml merges it into main, then starts web.yml
  → web.yml rebuilds only the games whose folder changed
  → GitHub Pages: https://luckyb4stard.github.io/game-sketches/

Push to main touching server/
  → Cloudflare Workers Builds deploys the room server
  → https://game-rooms.ilijasoskic19.workers.dev  (GET / shows status + games)
```

A change is playable about 3 minutes after Claude pushes.

## The pieces

### Games
- `template/` is the starter project: Godot 4.7, Compatibility renderer,
  portrait 720x1280, stretch `canvas_items` / `expand`, and a "Web" export
  preset with Thread Support **off**.
- Each `games/<name>/` is a full, independent Godot project copied from the
  template. Godot projects can't share files, so shared code is copied in
  (see room_client below).

### Web build (`.github/workflows/web.yml`)
- Godot plus only the two `web_nothreads_*` templates are cached in the
  Actions cache, keyed by `GODOT_VERSION`. The full template download is ~1 GB.
- The previous site is restored from the Actions cache together with
  `site/.hashes`, which holds each game's git tree hash from its last good
  build. A game is rebuilt only when `git rev-parse HEAD:games/<name>`
  differs. The new site is saved back under a new cache key every run.
- If a game fails to build but an older build exists, the old one stays
  online, the launcher marks it "Older version", and its hash isn't
  recorded, so it is retried next run. A brand-new game that fails shows
  "Build failed" and can't be opened.
- **Home page** (`launcher/`): after the games are built,
  `launcher/build.py site` writes `site/index.html` (copied from
  `launcher/index.html`), `site/games.json` and `site/covers/`. Per game it
  reads `launcher/games/<name>.json` (title, description, tags) and a cover
  `launcher/games/<name>.svg/.png/.jpg/.webp`, both optional. It takes the
  "updated" time from `git log` on the game folder (so checkout uses
  `fetch-depth: 0`) and the build status from `site/.hashes`. The page
  fetches games.json and handles search and sorting (name / recently
  updated) in the browser. The `items` variable in the build loop is no
  longer used.
- **Sharing**: each playable card has a share icon that opens the phone's
  share sheet with the game's title and its plain link (`<site>/<game>/`,
  no `?v=`), or copies the link. Inside the games, `share/share.gd` (master
  copy in `template/share/`, copied into every game) does the same from a
  Share button on each game's first screen. Unlike room_client, CI doesn't
  check that the copies match.
- **Versions** (`launcher/stamp.py`, run by build.py): Pages lets browsers
  cache files for 10 minutes, so each successfully built game is stamped
  with a version (first 7 characters of its folder's git tree hash). Its
  data file is renamed to `index-<version>.pck` (`mainPack` and `fileSizes`
  in index.html updated), `version.json` is written, and a small script in
  index.html re-checks `version.json` without the cache (on load, when the
  tab comes back into view, every minute) and shows a "New version - tap to
  reload" banner that reloads with `?v=<new>`, keeping other parameters.
  The launcher links to `<game>/?v=<version>` and shows the version on the
  card. Reused games already carry their stamp; stamping is skipped when
  the version matches.
- **Installable app (PWA)**: build.py also copies `launcher/manifest.webmanifest`,
  `launcher/sw.js` and `launcher/icons/` to the site root, so Chrome can
  install the site as the "Sketches" app (scope: the whole site, so games
  open inside the app). The service worker caches nothing on purpose (it
  would undo the version stamping); it only shows an offline page when a
  page load fails. Icons are PNGs rendered from `launcher/icons/icon.svg`
  (the 512 one doubles as the maskable icon; keep content in the middle 60%).
- **Shared engine**: the engine files (`index.wasm` ~38 MB, `index.js`, two
  audio worklets) are identical for every game built with the same Godot
  version. `.github/scripts/share_engine.sh` moves them to
  `engine/<GODOT_VERSION>/` on the site and patches each game's index.html:
  the `<script src>` and `"executable"` point to `../engine/<v>/index`, and
  `"mainPack":"index.pck"` is added, because otherwise the loader looks for
  the pck next to the engine. A game folder is then ~60–90 KB. If a game's
  engine files ever differ from the shared copy, it keeps its own (with a
  warning). If the restored cache has no `engine/<v>/`, everything is
  rebuilt.
- The run summary lists Built / Unchanged / Failed games.
- To force a full rebuild, bump `SITE_CACHE_VERSION`. Changing
  `GODOT_VERSION` does it automatically. GitHub evicts caches after 7 days
  unused, which just means one full rebuild.

### Auto-merge (`.github/workflows/auto-merge.yml`)
Any push to `claude/**` is merged into main by github-actions[bot], which
then runs `gh workflow run web.yml`. That explicit trigger is required:
pushes made with `GITHUB_TOKEN` don't start other workflows. Cloudflare
isn't affected by this; it sees the bot's push like any other.

### Room server (`server/`)
- One Cloudflare Worker. Each room is a SQLite-backed Durable Object (the
  kind the free plan allows), named by its 4-letter code. It uses hibernating
  WebSockets, and `ping` is answered automatically without waking the room.
- `src/index.ts` handles routing, rooms, players, saving and broadcasting.
  `src/rules.ts` is the contract for game rules. `src/games/<name>.ts` holds
  each game's rules and is registered in `src/games/index.ts`.
- Protocol: `wss://…/ws?game=&room=<CODE|new>&player=&name=`. The server
  sends `welcome`, `state` (each player gets their own `view`) and `error`.
  The client sends `{"type":"action", action}` and `ping`.
- Close code **4000** means fatal (room missing or full, unknown game...),
  **4001** means the same player opened the game somewhere else. Clients
  don't reconnect after either. The message is also sent as the close
  reason (see Gotchas).
- Rooms delete themselves after 3 days without activity (an alarm in the
  Durable Object).
- There is no authentication or rate limiting. That's fine for sketches.

### Room client (`lib/multiplayer/room_client.gd`)
- This is the master copy. Each multiplayer game has a copy at
  `games/<name>/net/room_client.gd`.
- It handles the room code in the link (`?room=`), the player id and name
  in `user://player.cfg`, reconnecting with backoff, a ping every 15 s with
  a 6 s pong timeout, an 8 s connect timeout, `trying_for`, the invite link
  and share sheet, and `ask_text()` (an HTML text box).
- `?p=2` in a link gives that tab a separate identity, for testing two
  players in one browser.

### Checks
- **`tools/check.sh`** is the one script behind every check.
  - For a game: import, `--check-only` every `.gd` file, then run the main
    scene for 120 frames. Any `SCRIPT ERROR` / `ERROR:` / parse error fails it.
  - For `server`: `npm run check` (`wrangler types` + `tsc`).
  - Godot comes from `$GODOT`, else the `GODOT_VERSION` in web.yml installed
    under `~/.local/share/godot-<v>/`. It's downloaded automatically on Linux.
- **Cloud sessions**: `.claude/settings.json` has a SessionStart hook
  (`startup|resume`) that runs `tools/check.sh --setup-cloud`. It only acts
  when `CLAUDE_CODE_REMOTE=true`: it installs Godot and the server's npm
  packages, then prints one line telling Claude whether checks are
  available. It never fails the session. CLAUDE.md tells Claude to run the
  check before pushing.
- **CI (`.github/workflows/checks.yml`)**: runs on every push to any branch
  and doesn't block anything. It checks that every `room_client.gd` copy
  matches `lib/`, runs `tools/check.sh` on all games (the same Linux path
  cloud sessions use), and typechecks the server.
- **Deploy gate**: `server/wrangler.jsonc` has
  `"build": {"command": "node typecheck.mjs"}`, so Cloudflare (and
  `wrangler dev`) typecheck before every deploy, and a type error stops it.

## Settings outside the repo

Rebuild checklist. None of this is visible in the code.

**GitHub (repo Settings)**
- Repo is **public** (Pages is free only for public repos).
- Pages → Source: **GitHub Actions**.
- Actions → General → Workflow permissions: **Read and write** (auto-merge
  pushes to main).
- No branch protection on main (auto-merge pushes directly).

**Claude Code on the web**
- claude.ai/code → GitHub connected, the Claude GitHub app has access to
  this repo, and an environment exists with default settings. The default
  network level ("Limited", which allows package managers) already allows
  github.com release downloads and npm, which the SessionStart hook needs.
  Network "None" would break `tools/check.sh` in cloud sessions.

**Cloudflare (Workers & Pages → Create application → From Git repository)**
- Repo `LuckyB4stard/game-sketches`, project name **`game-rooms`** (must
  match `name` in `server/wrangler.jsonc`).
- Root directory `server`. Build command empty. Deploy command
  `npx wrangler deploy`.
- Preview builds **off**. Cloudflare Access **off** (otherwise phones get a
  login page).
- Build watch paths `server/*` (optional; it saves redeploys).
- Account subdomain `ilijasoskic19`. If the server URL ever changes, update
  `DEFAULT_SERVER` in `lib/multiplayer/room_client.gd` **and every copy** in
  `games/*/net/`.

**Upgrading Godot**
Change `GODOT_VERSION` in web.yml, the version in CLAUDE.md, and
`config/features` in `template/project.godot`. Then open each game once in
the new editor, or accept that Godot converts them on import.

## Gotchas (each cost a debugging round)

- **Black screen on the web**: Thread Support is on in the export preset,
  or the renderer isn't Compatibility. GitHub Pages can't send the headers
  that threaded builds need.
- **"Stuck" right after a deploy**: GitHub Pages lets browsers cache files
  for about 10 minutes, so the phone may run the previous build. Test in a
  private tab.
- **Workflows don't start workflows**: hence `gh workflow run` in
  auto-merge.
- **Godot drops the last message before a close**: a WebSocketPeer that goes
  to CLOSED in the same poll as a message loses the message. The server
  therefore puts the error text in the close reason too, and the client
  falls back to `get_close_reason()`.
- **A connect can hang instead of failing**, hence the 8 s connect timeout.
  Use `trying_for` for "can't reach the server" hints, not a failure count.
- **Browser `prompt()`** can leave the phone keyboard stuck open. Use
  `ask_text()`; it blurs a real `<input>` on close.
- **Godot `LineEdit` doesn't open the phone keyboard** in web builds (the
  experimental virtual keyboard is off in the preset).
- **The default font has no symbols or emoji** (♠ ♥ ★ ✓ ⚠). Draw shapes
  (see `games/highcard/card_view.gd`) or use text.
- **JSON numbers arrive in GDScript as floats**: use `int()`.
- **The web loader resolves everything from `"executable"`**: the wasm, the
  JS, the audio worklets and, without `"mainPack"`, the game's pck too. The
  shared-engine patch sets both.
- **`wrangler types` runs the custom build step itself.** A build command
  that calls `wrangler types` would call itself in a loop, so
  `typecheck.mjs` sets `GAME_ROOMS_TYPECHECK` and the nested run exits
  immediately.
- **`class_name` needs an import first**: CI runs `godot --import` before
  exporting. For local headless runs, import first too.

## Decisions (and why)

- **Folders per game, not branches.** Branches are made to be merged, so
  one wrong merge mixes games together. Folders let every game live on main,
  side by side, with one build and one index.
- **Auto-merge, no review.** These are sketches. Git history is the safety
  net ("revert your last change to X").
- **Build cache in Actions, not a `gh-pages` branch.** No build output in
  git, and if the cache is evicted the next run just rebuilds everything.
- **Git tree hashes, not "files changed since last push".** Builds are
  started by a manual trigger with no "before" commit, and merges bundle
  several commits. Comparing content hashes works however a change arrived.
- **Room server on Cloudflare Durable Objects, not Firebase or WebRTC.**
  The server deals and validates, so hidden cards stay hidden. State
  survives phones sleeping. There's no host phone that can drop out. It
  fits the free tier and deploys from the repo.
- **Rules per game on the server, the room logic shared.** Each new
  multiplayer game is one rules file plus the Godot side, and rooms,
  reconnecting and per-player views come for free.
- **Workers Builds (Cloudflare watches the repo), not a GitHub Action with
  an API token.** No secrets to manage, and the bot's merges deploy too.

## Open issues and ideas

- **GitHub Pages ~1 GB site limit**: solved by the shared engine. The site
  is ~38 MB of engine plus well under 0.1 MB per game, so this only matters
  again for games with big assets (audio, large textures).
- **room_client copies**: after changing the master copy, copy it to every
  `games/*/net/room_client.gd`. The Checks workflow fails if they differ.
- **CI checks every game on every push.** That's fine for dozens of games
  (seconds each). Limit it to changed games if it ever gets slow.
- `npm audit` warns about Wrangler's dependencies. That's build tooling
  only, not in the deployed Worker.
- No "your turn" push notifications. Players need the tab open.

## Working on it locally (PC)

- **Server**: needs Node.js. `cd server && npm install`, then `npm run dev`
  (local server on :8787 with Durable Objects) and `npm run check`
  (generate types + typecheck).
- **Checks**: `GODOT=/path/to/godot bash tools/check.sh all` (Git Bash on
  Windows works; point `GODOT` at the `_console.exe`).
- **A game against the local server**: run it with
  `-- --server=ws://127.0.0.1:8787`.
- **A web build locally** needs the 4.7.2 export templates (or just the
  `web_nothreads_*` zips, referenced through `custom_template/*` in a copy
  of the export preset).
