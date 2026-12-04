#!/usr/bin/env bash
# Optionally expose noVNC on a trusted LAN with a VNC password.
# The underlying VNC TCP port 5900 always remains loopback-only.
set -Eeuo pipefail

[[ "$EUID" -eq 0 ]] || { echo "Run with sudo" >&2; exit 1; }
action="${1:---enable}"
vnc_service=/etc/systemd/system/chromium-vnc.service
novnc_service=/etc/systemd/system/chromium-novnc.service
vnc_dropin=/etc/systemd/system/chromium-vnc.service.d/30-lan-auth.conf
novnc_dropin=/etc/systemd/system/chromium-novnc.service.d/30-lan.conf
[[ -f "$vnc_service" && -f "$novnc_service" ]] || {
  echo "Install the kiosk with scripts/setup-kiosk.sh first." >&2; exit 1;
}

case "$action" in
  --enable)
    user="$(sed -n 's/^User=//p' "$vnc_service" | head -n 1)"
    [[ -n "$user" && "$user" != root && "$user" =~ ^[a-z_][a-z0-9_-]*$ ]] || {
      echo "Could not safely determine VNC service user" >&2; exit 1;
    }
    home="$(getent passwd "$user" | cut -d: -f6)"
    [[ -d "$home" && "$home" =~ ^/[a-zA-Z0-9_./-]+$ ]] || {
      echo "Cannot safely determine home directory" >&2; exit 1;
    }
    command -v x11vnc >/dev/null || { echo "x11vnc not installed" >&2; exit 1; }
    password_file="$home/.vnc/pi-teletext.passwd"
    install -d -m 700 -o "$user" -g "$(id -gn "$user")" "$home/.vnc"
    if [[ ! -s "$password_file" ]]; then
      echo "Choose a dedicated VNC password. Classic VNC authentication uses at most 8 characters."
      echo "This password protects remote access to your Chromium kiosk."
      x11vnc -storepasswd "$password_file"
      chown "$user:$(id -gn "$user")" "$password_file"
      chmod 600 "$password_file"
    else
      echo "Reusing existing VNC password at $password_file"
    fi
    # Use drop-ins so a future kiosk template update does not undo LAN settings.
    install -d -m 755 "$(dirname "$vnc_dropin")" "$(dirname "$novnc_dropin")"
    cat > "$vnc_dropin" <<EOF
[Service]
ExecStart=
ExecStart=/usr/bin/x11vnc -display :99 -localhost -forever -shared -rfbauth $password_file -rfbport 5900 -quiet
EOF
    cat > "$novnc_dropin" <<'EOF'
[Service]
ExecStart=
ExecStart=/usr/bin/websockify --web /usr/share/novnc 0.0.0.0:6080 127.0.0.1:5900
EOF
    systemctl daemon-reload
    systemctl restart chromium-vnc.service chromium-novnc.service
    echo
    echo "LAN noVNC enabled on port 6080."
    echo "Open: http://modulator-pi5:6080/vnc.html"
    echo "Click Connect and enter your VNC password."
    echo "IMPORTANT: Plain HTTP/VNC is not encrypted. Use only a trusted LAN."
    echo "Never expose/port-forward TCP 6080 or 5900 to the Internet."
    ;;
  --disable)
    rm -f -- "$vnc_dropin" "$novnc_dropin"
    systemctl daemon-reload
    systemctl restart chromium-vnc.service chromium-novnc.service
    echo "LAN access disabled. noVNC is loopback-only again; use an SSH tunnel."
    ;;
  --status)
    systemctl show -p ExecStart chromium-vnc.service chromium-novnc.service
    ss -ltn | grep -E ':6080|:5900' || true
    ;;
  *)
    echo "Usage: sudo bash scripts/setup-novnc-lan.sh [--enable|--disable|--status]" >&2
    exit 2
    ;;
esac
