#!/usr/bin/env bash
set -Eeuo pipefail
[[ "$EUID" -eq 0 ]] || { echo "Run as: sudo bash scripts/setup-fan.sh" >&2; exit 1; }
repo="$(cd -- "$(dirname -- "$0")/.." && pwd)"
target=/opt/pi-teletext-modulator
boot_config=/boot/firmware/config.txt
config_dir=/etc/pi-teletext-modulator
[[ -f "$repo/src/fan_controller.py" && -f "$repo/config/fan.json" && -f "$repo/services/teletext-fan.service" ]] || { echo "Run this script from the repository." >&2; exit 1; }
[[ -f "$boot_config" ]] || { echo "Cannot find $boot_config" >&2; exit 1; }
if grep -Eq '^[[:space:]]*dtoverlay=pwm(-2chan)?([,[:space:]]|$)' "$boot_config"; then
  if ! grep -Eq '^[[:space:]]*dtoverlay=pwm,pin=12,func=4([,[:space:]]|$)' "$boot_config"; then
    echo "A different PWM overlay is already configured in $boot_config." >&2
    exit 1
  fi
else
  cp -a "$boot_config" "$boot_config.bak.$(date +%Y%m%d%H%M%S)"
  printf '\n\n[all]\n# Pi Teletext Modulator: PWM0 on GPIO12 (physical pin 32)\ndtoverlay=pwm,pin=12,func=4\n' >> "$boot_config"
fi
install -d -m 755 "$target/src" "$config_dir"
install -m 755 "$repo/src/fan_controller.py" "$target/src/fan_controller.py"
if [[ ! -e "$config_dir/fan.json" ]]; then install -m 644 "$repo/config/fan.json" "$config_dir/fan.json"; fi
install -m 644 "$repo/services/teletext-fan.service" /etc/systemd/system/teletext-fan.service
systemctl daemon-reload
systemctl enable teletext-fan.service
if [[ -d /sys/class/pwm/pwmchip0 ]]; then
  systemctl restart teletext-fan.service
else
  echo "Reboot required to activate PWM overlay; service is enabled for next boot."
fi
