# Automatic PWM fan control

Optional temperature-based control for the **Noctua NF-A4x20 5V PWM** on Raspberry Pi 5.

## Hardware

The Noctua fan is a 5 V model. **Never connect it to 12 V.** Its maximum specified current is 0.1 A.

| Noctua wire | Function | Connection |
|---|---|---|
| Black | Ground | Pi GND and 5 V supply GND |
| Yellow | +5 V | Regulated 5 V supply |
| Green | RPM/tachometer | Optional; leave unconnected for this setup |
| Blue | PWM input | NPN open-collector transistor collector |

The fan may be powered from the Pi's 5 V header rail if the Pi power supply has sufficient spare capacity; otherwise use a separate regulated 5 V supply. In either case, connect fan ground and Pi ground together.

### PWM transistor stage

Do not connect the blue PWM wire directly to a Pi GPIO. Use an NPN transistor such as a BC547 or 2N3904:

- GPIO12 (physical pin 32) -> 1 kΩ resistor -> transistor base.
- 10 kΩ resistor from base to emitter (pull-down).
- Transistor emitter -> GND.
- Transistor collector -> blue PWM wire.
- Fan black wire and Pi GND -> common ground.

The open-collector stage is required because the fan's PWM input is pulled up internally. The transistor inverts the signal; the software compensates for this.

## Raspberry Pi 5 pin choice

This setup uses **GPIO12 / physical pin 32 / PWM0**. GPIO18 and GPIO19 are deliberately avoided because the official Raspberry Pi DAC+ uses the I²S interface on those pins.

The setup script adds this overlay to \`/boot/firmware/config.txt\` without replacing existing composite or DAC+ settings:

\`\`\`ini
[all]
dtoverlay=pwm,pin=12,func=4
\`\`\`

A reboot is required to activate the hardware PWM device. The service uses a 25 kHz PWM carrier.

## Install

From the repository directory:

\`\`\`bash
git pull --ff-only origin main
sudo bash scripts/setup-fan.sh
sudo reboot
\`\`\`

After reboot:

\`\`\`bash
systemctl status teletext-fan.service --no-pager
sudo journalctl -u teletext-fan.service -n 50 --no-pager
\`\`\`

The service is independent of the Teletext broadcaster and Chromium services. If CPU temperature cannot be read, it requests 100% fan speed. When the service stops, it also requests 100%. The external 10 kΩ base-emitter pull-down makes the transistor turn off if the Pi loses power, allowing the fan's PWM input to return high (full speed).

## Temperature curve

Edit \`/etc/pi-teletext-modulator/fan.json\`. The default curve is linearly interpolated between points:

| CPU temperature | Fan PWM |
|---:|---:|
| Up to 40 °C | 20% |
| 45 °C | 35% |
| 50 °C | 55% |
| 55 °C | 75% |
| 60 °C and above | 100% |

The fan is polled every five seconds. After changing the JSON file, restart the service:

\`\`\`bash
sudo systemctl restart teletext-fan.service
\`\`\`

To disable automatic control:

\`\`\`bash
sudo systemctl disable --now teletext-fan.service
\`\`\`

This leaves the hardware PWM overlay in place but stops the software controller. The transistor pull-down returns the fan to full speed if the PWM signal is no longer driven.
