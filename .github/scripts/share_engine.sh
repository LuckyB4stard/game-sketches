#!/usr/bin/env bash
# Moves one exported game's Godot engine files (~38 MB, identical for every game
# built with the same Godot version) into a shared folder, and points the
# game's index.html at it. Keeps GitHub Pages far below its ~1 GB site limit.
#
# Usage: share_engine.sh <site dir> <game name> <engine id, e.g. 4.7.2>
# Result: <site>/engine/<id>/index.{js,wasm,audio.worklet.js,audio.position.worklet.js}
#         <site>/<game>/index.html loads ../engine/<id>/index.*
# If the game's engine files differ from the shared ones (shouldn't happen),
# the game keeps its own copy and a warning is printed.
set -euo pipefail

site=$1
name=$2
id=$3
game="$site/$name"
engine="$site/engine/$id"
rel="../engine/$id/index"
files=(index.js index.wasm index.audio.worklet.js index.audio.position.worklet.js)

# 1. Only share files that match what's already shared.
for f in "${files[@]}"; do
  if [ -f "$game/$f" ] && [ -f "$engine/$f" ] && ! cmp -s "$game/$f" "$engine/$f"; then
    echo "::warning::$name: $f differs from the shared engine – keeping its own copy"
    exit 0
  fi
done

# 2. Patch the page: the loader derives every engine file from "executable",
#    and the game's own data too unless "mainPack" says otherwise.
sed -e "s#<script src=\"index.js\"#<script src=\"$rel.js\"#" \
    -e "s#\"executable\":\"index\"#\"executable\":\"$rel\",\"mainPack\":\"index.pck\"#" \
    -e "s#\"index.wasm\":#\"$rel.wasm\":#" \
    "$game/index.html" > "$game/index.html.tmp"
if ! grep -q "<script src=\"$rel.js\"" "$game/index.html.tmp" \
   || ! grep -q "\"executable\":\"$rel\",\"mainPack\":\"index.pck\"" "$game/index.html.tmp"; then
  rm -f "$game/index.html.tmp"
  echo "::warning::$name: index.html didn't have the expected shape – keeping its own engine copy"
  exit 0
fi
mv "$game/index.html.tmp" "$game/index.html"

# 3. Move the engine files (or drop the duplicates).
mkdir -p "$engine"
for f in "${files[@]}"; do
  [ -f "$game/$f" ] || continue
  if [ -f "$engine/$f" ]; then rm "$game/$f"; else mv "$game/$f" "$engine/$f"; fi
done
echo "$name: using shared engine $id"
