#!/usr/bin/env python3
"""Builds the launcher (the site's home page) into an already-built site folder.

Usage: python3 launcher/build.py site

Run after the games are exported. It reads, per game folder in games/:
  - project.godot            -> fallback title (config/name)
  - launcher/games/<name>.json -> optional title, description, tags
  - launcher/games/<name>.svg/.png/.jpg/.webp -> optional cover image
  - git history              -> "recently updated" date
  - site/.hashes + site/<name>/ -> build status (ok / stale / failed)
and writes site/index.html (copied from launcher/index.html), site/games.json,
site/covers/, and the installable-app files (manifest.webmanifest, sw.js,
icons/). It also version-stamps every successfully built game (see
stamp.py): versioned data file name, version.json and a "new version" banner.
"""

import json
import re
import shutil
import subprocess
import sys
from pathlib import Path

from stamp import read_version, stamp

ROOT = Path(__file__).resolve().parent.parent
LAUNCHER = ROOT / "launcher"
COVER_EXTS = (".svg", ".png", ".jpg", ".jpeg", ".webp")


def godot_name(project: Path) -> str:
    m = re.search(r'^config/name="(.*)"', project.read_text(encoding="utf-8"), re.M)
    return m.group(1) if m else project.parent.name


def last_change(folder: Path) -> int:
    """Unix time of the last commit that touched the folder (0 if unknown)."""
    try:
        out = subprocess.run(
            ["git", "log", "-1", "--format=%ct", "--", str(folder.relative_to(ROOT))],
            cwd=ROOT, capture_output=True, text=True, check=True,
        ).stdout.strip()
        return int(out) if out else 0
    except (subprocess.CalledProcessError, ValueError, FileNotFoundError):
        return 0


def main() -> None:
    site = Path(sys.argv[1] if len(sys.argv) > 1 else "site").resolve()
    site.mkdir(parents=True, exist_ok=True)

    built_ok = {}  # game name -> git tree hash of its last good build
    hashes = site / ".hashes"
    if hashes.exists():
        for line in hashes.read_text().splitlines():
            parts = line.split()
            if len(parts) >= 2:
                built_ok[parts[0]] = parts[1]

    covers = site / "covers"
    shutil.rmtree(covers, ignore_errors=True)
    covers.mkdir()

    games = []
    for project in sorted((ROOT / "games").glob("*/project.godot")):
        folder = project.parent
        name = folder.name

        meta = {}
        meta_file = LAUNCHER / "games" / f"{name}.json"
        if meta_file.exists():
            try:
                meta = json.loads(meta_file.read_text(encoding="utf-8"))
            except json.JSONDecodeError as e:
                print(f"::warning::{meta_file}: {e}")

        cover = None
        for ext in COVER_EXTS:
            src = LAUNCHER / "games" / f"{name}{ext}"
            if src.exists():
                shutil.copy(src, covers / src.name)
                cover = f"covers/{src.name}"
                break

        # The build step records a game in .hashes only when it built (or was
        # reused) successfully. A folder without a hash is the previous version.
        version = None
        if not (site / name).is_dir():
            status = "failed"
        elif name in built_ok:
            status = "ok"
            version = stamp(site / name, built_ok[name])["version"]
        else:
            status = "stale"  # previous build, keeps the version it was stamped with
            version = (read_version(site / name) or {}).get("version")

        games.append({
            "id": name,
            "title": str(meta.get("title") or godot_name(project)),
            "description": str(meta.get("description") or ""),
            "tags": [str(t) for t in meta.get("tags", [])],
            "cover": cover,
            "updated": last_change(folder),
            "status": status,
            "version": version,
        })

    (site / "games.json").write_text(json.dumps({"games": games}, indent=1), encoding="utf-8")
    shutil.copy(LAUNCHER / "index.html", site / "index.html")
    # Installable app (PWA): manifest, service worker, icons.
    shutil.copy(LAUNCHER / "manifest.webmanifest", site / "manifest.webmanifest")
    shutil.copy(LAUNCHER / "sw.js", site / "sw.js")
    shutil.rmtree(site / "icons", ignore_errors=True)
    shutil.copytree(LAUNCHER / "icons", site / "icons")
    print(f"Launcher: {len(games)} games")


if __name__ == "__main__":
    main()
