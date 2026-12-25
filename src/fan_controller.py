#!/usr/bin/env python3
"""Temperature-based PWM controller for a 4-wire Noctua fan on Raspberry Pi 5."""
from __future__ import annotations
import argparse, json, logging, signal, sys, time
from pathlib import Path
from typing import Any

LOG = logging.getLogger("teletext-fan")

class FanController:
    def __init__(self, config: dict[str, Any]) -> None:
        self.config = config
        self.period_ns = round(1_000_000_000 / int(config["pwm_frequency_hz"]))
        self.temperature_path = Path(config["temperature_source"])
        self.pwm_chip = Path(config["pwm_chip"])
        self.channel = int(config["pwm_channel"])
        self.pwm_path = self.pwm_chip / f"pwm{self.channel}"
        self._stop = False
        curve = config["curve"]
        if not isinstance(curve, list) or len(curve) < 2:
            raise ValueError("curve must contain at least two points")
        self.curve = sorted((float(p["temperature_c"]), float(p["fan_percent"])) for p in curve)
        if any(not 0 <= speed <= 100 for _, speed in self.curve):
            raise ValueError("fan_percent must be between 0 and 100")
        if len({temp for temp, _ in self.curve}) != len(self.curve):
            raise ValueError("curve temperatures must be unique")

    @staticmethod
    def write(path: Path, value: str) -> None:
        path.write_text(value, encoding="ascii")

    def setup_pwm(self) -> None:
        if not self.pwm_chip.is_dir():
            raise RuntimeError(f"{self.pwm_chip} not found. Enable dtoverlay=pwm,pin=12,func=4 and reboot.")
        npwm = int((self.pwm_chip / "npwm").read_text().strip())
        if self.channel >= npwm:
            raise RuntimeError(f"PWM channel {self.channel} unavailable (npwm={npwm})")
        if not self.pwm_path.exists():
            try:
                self.write(self.pwm_chip / "export", str(self.channel))
            except OSError:
                if not self.pwm_path.exists():
                    raise
            for _ in range(50):
                if self.pwm_path.exists():
                    break
                time.sleep(0.02)
        if not self.pwm_path.exists():
            raise RuntimeError(f"PWM channel did not appear: {self.pwm_path}")
        self.write(self.pwm_path / "enable", "0")
        self.write(self.pwm_path / "duty_cycle", "0")
        self.write(self.pwm_path / "period", str(self.period_ns))
        self.write(self.pwm_path / "duty_cycle", "0")
        self.write(self.pwm_path / "enable", "1")
        LOG.info("Hardware PWM ready: %s at %d Hz", self.pwm_path, int(self.config["pwm_frequency_hz"]))

    def temperature_c(self) -> float:
        return int(self.temperature_path.read_text().strip()) / 1000.0

    def target_percent(self, temperature: float) -> float:
        if temperature <= self.curve[0][0]:
            return self.curve[0][1]
        if temperature >= self.curve[-1][0]:
            return self.curve[-1][1]
        for (t0, s0), (t1, s1) in zip(self.curve, self.curve[1:]):
            if t0 <= temperature <= t1:
                return s0 + (temperature - t0) / (t1 - t0) * (s1 - s0)
        return 100.0

    def set_fan_percent(self, fan_percent: float) -> None:
        fan_percent = max(0.0, min(100.0, fan_percent))
        gpio_percent = 100.0 - fan_percent  # NPN open-collector stage inverts the signal.
        self.write(self.pwm_path / "duty_cycle", str(round(self.period_ns * gpio_percent / 100.0)))

    def stop(self, *_: object) -> None:
        self._stop = True

    def run(self) -> None:
        signal.signal(signal.SIGTERM, self.stop)
        signal.signal(signal.SIGINT, self.stop)
        self.setup_pwm()
        interval = max(1.0, float(self.config["poll_interval_seconds"]))
        LOG.info("Fan control started; temperature source: %s", self.temperature_path)
        try:
            while not self._stop:
                try:
                    temperature = self.temperature_c()
                    speed = self.target_percent(temperature)
                except (OSError, ValueError) as exc:
                    LOG.error("Cannot read CPU temperature (%s); setting fan to 100%%", exc)
                    temperature, speed = float("nan"), 100.0
                self.set_fan_percent(speed)
                if temperature == temperature:
                    LOG.info("CPU %.1f C -> fan %.1f%%", temperature, speed)
                time.sleep(interval)
        finally:
            try:
                self.set_fan_percent(100.0)
            except OSError:
                LOG.exception("Could not request full fan speed during shutdown")

def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--config", default="/etc/pi-teletext-modulator/fan.json")
    args = parser.parse_args()
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s: %(message)s")
    try:
        config = json.loads(Path(args.config).read_text(encoding="utf-8"))
        FanController(config).run()
    except Exception as exc:
        LOG.exception("Fan controller failed: %s", exc)
        return 1
    return 0

if __name__ == "__main__":
    sys.exit(main())
