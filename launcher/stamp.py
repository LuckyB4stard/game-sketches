"""Version stamping for built games, so phones never get stuck on an old build.

GitHub Pages lets browsers cache every file for up to 10 minutes. To get past
that, each built game gets:
  - its data file renamed to index-<version>.pck (and index.html pointed at
    it), so a new build is a new file name that no browser has cached;
  - version.json with the version, which the page re-checks (bypassing the
    cache) on load, when the tab comes back into view, and every minute.
    When a newer version is online, a "New version - tap to reload" banner
    appears; tapping it reloads with ?v=<new> in the address (other
    parameters such as room=... are kept);
  - the launcher links to <game>/?v=<version>, so opening a game from the
    launcher always fetches the current index.html.

The version is the start of the game folder's git tree hash, the same
fingerprint the build uses to decide whether a game changed.
"""

import json
import re
import time
from pathlib import Path

VERSION_LEN = 7
BEGIN, END = "<!-- version-check -->", "<!-- /version-check -->"

BANNER = """<!-- version-check -->
<script>
(function () {
  var VERSION = "%s";
  var shown = false;
  function check() {
    if (shown || document.visibilityState === "hidden") return;
    fetch("version.json?t=" + Date.now(), { cache: "no-store" })
      .then(function (r) { return r.ok ? r.json() : null; })
      .then(function (d) { if (d && d.version && d.version !== VERSION) show(d.version); })
      .catch(function () {});
  }
  function show(latest) {
    shown = true;
    var bar = document.createElement("div");
    bar.setAttribute("role", "button");
    bar.style.cssText = "position:fixed;left:50%%;top:calc(10px + env(safe-area-inset-top));" +
      "transform:translateX(-50%%);z-index:2147483647;display:flex;align-items:center;gap:10px;" +
      "white-space:nowrap;max-width:calc(100%% - 20px);padding:10px 8px 10px 16px;border-radius:999px;" +
      "background:#ff4f7b;color:#fff;font:600 15px/1.2 system-ui,-apple-system,sans-serif;" +
      "box-shadow:0 4px 16px rgba(0,0,0,.45);cursor:pointer;user-select:none;-webkit-user-select:none;";
    var label = document.createElement("span");
    label.textContent = "New version - tap to reload";
    var close = document.createElement("span");
    close.textContent = "\\u00d7";
    close.setAttribute("aria-label", "Dismiss");
    close.style.cssText = "font-size:22px;line-height:1;padding:0 8px;opacity:.85;";
    bar.appendChild(label);
    bar.appendChild(close);
    // Keep taps on the banner away from the game underneath.
    ["pointerdown", "pointerup", "touchstart", "touchend", "mousedown", "mouseup"].forEach(function (t) {
      bar.addEventListener(t, function (e) { e.stopPropagation(); });
    });
    bar.addEventListener("click", function (e) {
      e.stopPropagation();
      if (e.target === close) { bar.remove(); return; }
      var u = new URL(location.href);
      u.searchParams.set("v", latest);  // keeps room=... and other parameters
      location.replace(u.toString());
    });
    document.body.appendChild(bar);
  }
  setTimeout(check, 1500);
  setInterval(check, 60000);
  document.addEventListener("visibilitychange", check);
})();
</script>
<!-- /version-check -->"""


def read_version(game_dir: Path) -> dict | None:
    try:
        data = json.loads((game_dir / "version.json").read_text(encoding="utf-8"))
        return data if isinstance(data, dict) and data.get("version") else None
    except (OSError, json.JSONDecodeError):
        return None


def stamp(game_dir: Path, tree_hash: str) -> dict:
    """Stamps a freshly built (or not yet stamped) game folder. Returns its
    version info. Does nothing if the folder already carries this version."""
    version = tree_hash[:VERSION_LEN]
    current = read_version(game_dir)
    if current and current["version"] == version and (game_dir / f"index-{version}.pck").exists():
        return current

    html_path = game_dir / "index.html"
    html = html_path.read_text(encoding="utf-8")

    # 1. Versioned data file name.
    packs = [p for p in game_dir.glob("index*.pck") if re.fullmatch(r"index(-[0-9a-f]+)?\.pck", p.name)]
    if not packs:
        print(f"::warning::{game_dir.name}: no index.pck found, not stamped")
        return {"version": version}
    new_pack = f"index-{version}.pck"
    newest = max(packs, key=lambda p: p.stat().st_mtime)
    for p in packs:
        if p != newest:
            p.unlink()
    if newest.name != new_pack:
        newest.rename(game_dir / new_pack)

    m = re.search(r"(const GODOT_CONFIG = )(\{.*?\});", html)
    if not m:
        print(f"::warning::{game_dir.name}: GODOT_CONFIG not found, not stamped")
        return {"version": version}
    config = json.loads(m.group(2))
    old_pack = config.get("mainPack") or f"{config.get('executable', 'index')}.pck"
    config["mainPack"] = new_pack
    sizes = config.get("fileSizes") or {}
    for key in list(sizes):
        if key == old_pack or re.fullmatch(r"index(-[0-9a-f]+)?\.pck", key):
            sizes[new_pack] = sizes.pop(key)
    html = html[:m.start(2)] + json.dumps(config, separators=(",", ":")) + html[m.end(2):]

    # 2. Update check + banner (replaces an older one if present).
    html = re.sub(re.escape(BEGIN) + r".*?" + re.escape(END) + r"\n?", "", html, flags=re.S)
    html = html.replace("</body>", BANNER % version + "\n</body>", 1)
    html_path.write_text(html, encoding="utf-8")

    info = {"version": version, "built": int(time.time())}
    (game_dir / "version.json").write_text(json.dumps(info), encoding="utf-8")
    print(f"{game_dir.name}: version {version}")
    return info
