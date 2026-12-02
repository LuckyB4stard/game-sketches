#!/usr/bin/env bash
# Checks games and the room server before pushing.
#
#   tools/check.sh <game> [<game>...]  import, parse every script, run the main scene briefly
#   tools/check.sh server              typecheck the room server (server/)
#   tools/check.sh all                 every game + the server
#   tools/check.sh --setup             install headless Godot + server npm packages
#   tools/check.sh --setup-cloud       same, but only in Claude Code cloud sessions
#                                      (run by the SessionStart hook in .claude/settings.json)
#
# Godot: $GODOT if set, else the version from .github/workflows/web.yml installed
# in ~/.local/share/godot-<version>/ (downloaded on Linux if missing), else
# `godot` on PATH if it's that version. Exit code is non-zero if anything failed.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1

VERSION=$(sed -n 's/^ *GODOT_VERSION: *"\([^"]*\)".*/\1/p' .github/workflows/web.yml | head -1)
INSTALL_DIR="$HOME/.local/share/godot-$VERSION"

find_godot() {
  if [ -n "${GODOT:-}" ]; then echo "$GODOT"; return 0; fi
  if [ -x "$INSTALL_DIR/godot" ]; then echo "$INSTALL_DIR/godot"; return 0; fi
  if command -v godot >/dev/null 2>&1 && godot --version 2>/dev/null | grep -q "^$VERSION\."; then
    echo godot; return 0
  fi
  return 1
}

install_godot() {
  find_godot >/dev/null && return 0
  if [ "$(uname -s)" != "Linux" ]; then
    echo "Godot $VERSION not found. Set GODOT=/path/to/godot (auto-install is Linux-only)."
    return 1
  fi
  local url="https://github.com/godotengine/godot/releases/download/${VERSION}-stable/Godot_v${VERSION}-stable_linux.x86_64.zip"
  local tmp
  tmp=$(mktemp -d) || return 1
  if ! curl -fsSL --retry 2 -o "$tmp/godot.zip" "$url"; then
    echo "Couldn't download Godot $VERSION from $url"
    rm -rf "${tmp:?}"
    return 1
  fi
  # python3 instead of unzip: always present in the cloud image.
  python3 -c 'import sys, zipfile; zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])' "$tmp/godot.zip" "$tmp" \
    && mkdir -p "$INSTALL_DIR" \
    && mv "$tmp/Godot_v${VERSION}-stable_linux.x86_64" "$INSTALL_DIR/godot" \
    && chmod +x "$INSTALL_DIR/godot"
  local ok=$?
  rm -rf "${tmp:?}"
  [ $ok -eq 0 ] || { echo "Couldn't unpack Godot $VERSION"; return 1; }
}

install_server_packages() {
  [ -d server/node_modules ] && return 0
  (cd server && npm ci --no-audit --no-fund --loglevel=error >/dev/null 2>&1) \
    || { echo "npm ci in server/ failed"; return 1; }
}

# Godot prints errors as lines like "SCRIPT ERROR: ...", "ERROR: ...", "Parse Error: ...".
error_lines() {
  grep -E 'SCRIPT ERROR|Parse Error|^ERROR:|^ *ERROR:|Failed to load|Cannot open file' "$1" \
    | grep -v -E 'No export template found' || true
}

check_game() {
  local name=$1 dir="games/$1" log errors
  if [ ! -f "$dir/project.godot" ]; then
    echo "✗ $name: games/$name/project.godot not found"
    return 1
  fi
  log=$(mktemp)
  # 1. Import (builds the class_name cache and imports assets)
  "$G" --headless --path "$dir" --import >"$log" 2>&1
  # 2. Parse every script, including ones the main scene doesn't load
  while IFS= read -r script; do
    if ! "$G" --headless --path "$dir" --check-only --script "res://${script#./}" >>"$log" 2>&1; then
      echo "ERROR: parse check failed for res://${script#./}" >>"$log"
    fi
  done < <(cd "$dir" && find . -name '*.gd' -not -path './.godot/*' -not -path './addons/*')
  # 3. Run the main scene for a couple of seconds to catch errors in _ready()
  timeout 60 "$G" --headless --path "$dir" --quit-after 120 >>"$log" 2>&1
  local code=$?
  [ $code -eq 124 ] && echo "ERROR: game didn't quit within 60 s" >>"$log"
  errors=$(error_lines "$log")
  rm -f "$log"
  if [ -n "$errors" ]; then
    echo "✗ $name"
    echo "$errors" | sed 's/^/    /' | head -40
    return 1
  fi
  echo "✓ $name"
}

check_server() {
  install_server_packages || { echo "✗ server: couldn't install npm packages"; return 1; }
  local out
  if out=$(cd server && npm run --silent check 2>&1); then
    echo "✓ server (typecheck)"
  else
    echo "✗ server (typecheck)"
    echo "$out" | grep -v -E '^\s*$|wrangler types|Generating|Types written|Remember to rerun|Read about runtime types|developers.cloudflare.com' \
      | sed 's/^/    /' | head -40
    return 1
  fi
}

case "${1:-}" in
  --setup-cloud)
    [ "${CLAUDE_CODE_REMOTE:-}" = "true" ] || exit 0
    msg=""
    out=$(install_godot 2>&1) || msg="Godot $VERSION could NOT be installed ($(echo "$out" | tail -1)); tools/check.sh can't check games this session."
    install_server_packages >/dev/null 2>&1 || msg="$msg Server npm packages failed to install."
    echo "${msg:-Godot $VERSION is ready: run tools/check.sh <game> (and tools/check.sh server if server/ changed) before pushing.}"
    exit 0  # never block the session
    ;;
  --setup)
    install_godot && install_server_packages && echo "Setup done (Godot $VERSION)."
    exit $?
    ;;
  ""|-h|--help)
    sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'
    exit 0
    ;;
esac

targets=("$@")
if [ "$1" = "all" ]; then
  targets=()
  for p in games/*/project.godot; do targets+=("$(basename "$(dirname "$p")")"); done
  targets+=(server)
fi

need_godot=false
for t in "${targets[@]}"; do [ "$t" != "server" ] && need_godot=true; done
if $need_godot; then
  setup_out=$(install_godot 2>&1)
  if ! G=$(find_godot); then
    echo "✗ Godot $VERSION isn't available, so games can't be checked. $setup_out"
    exit 2
  fi
fi

failed=0
for t in "${targets[@]}"; do
  if [ "$t" = "server" ]; then check_server || failed=1; else check_game "$t" || failed=1; fi
done
exit $failed
