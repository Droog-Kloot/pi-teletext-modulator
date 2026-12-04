#!/usr/bin/env bash
# Opt-in Schatkamer automatic video fullscreen for Chromium kiosk.
set -Eeuo pipefail

[[ "$EUID" -eq 0 ]] || { echo "Use sudo bash scripts/setup-schatkamer-fullscreen.sh" >&2; exit 1; }
repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
service=/etc/systemd/system/chromium-kiosk.service
extension=/opt/pi-teletext-modulator/chromium-extension/schatkamer-fullscreen

[[ -f "$service" ]] || {
  echo "Chromium kiosk not installed: first run scripts/setup-kiosk.sh" >&2
  exit 1
}
[[ -f "$repo/chromium-extension/schatkamer-fullscreen/manifest.json" ]] || {
  echo "Extension not found in repository" >&2; exit 1;
}
[[ -f "$repo/chromium-extension/schatkamer-fullscreen/fullscreen.js" ]] || {
  echo "Extension script missing" >&2; exit 1;
}
# Chromium command must still be a simple systemd ExecStart line.
grep -q '^ExecStart=/usr/bin/chromium ' "$service" || {
  echo "Unknown Chromium ExecStart; refusing to edit an unexpected service." >&2; exit 1;
}

install -d -m 755 "$extension"
install -m 644 "$repo/chromium-extension/schatkamer-fullscreen/manifest.json" "$extension/manifest.json"
install -m 644 "$repo/chromium-extension/schatkamer-fullscreen/fullscreen.js" "$extension/fullscreen.js"

if ! grep -q -- '--load-extension=' "$service"; then
  cp -a "$service" "$service.bak.$(date +%Y%m%d%H%M%S)"
  python3 - "$service" "$extension" <<'PY'
import pathlib, sys
service = pathlib.Path(sys.argv[1])
extension = sys.argv[2]
text = service.read_text()
old = " --kiosk "
assert text.count(old) == 1, "Expected exactly one --kiosk flag"
text = text.replace(old, f" --load-extension={extension}{old}", 1)
service.write_text(text)
PY
elif ! grep -q -F -- "--load-extension=$extension" "$service"; then
  echo "Different extension already configured. Leaving Chromium service unchanged." >&2
  exit 1
fi

systemctl daemon-reload
systemctl restart chromium-kiosk.service
echo "Schatkamer video fullscreen extension installed."
echo "Open Schatkamer in noVNC, select a playable episode and press Play."
echo "Expected: video fills the same 720x576 frame that goes to PAL."
echo "Press Esc to exit automatic fullscreen. Video ending also restores the page."
echo "This is experimental: an embedded cross-origin player may not be detected."
