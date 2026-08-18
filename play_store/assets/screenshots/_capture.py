"""Capture emulator screenshots as valid PNG (avoids PowerShell UTF-16)."""

from __future__ import annotations

import io
import subprocess
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent
PNG_MAGIC = b"\x89PNG\r\n\x1a\n"


def run(args: list[str]) -> None:
    subprocess.check_call(args)


def adb_out(args: list[str]) -> bytes:
    return subprocess.check_output(["adb", *args])


def screencap(name: str, crop: bool = False) -> Path:
    data = adb_out(["exec-out", "screencap", "-p"])
    if not data.startswith(PNG_MAGIC):
        raise RuntimeError(f"invalid png magic for {name}: {data[:8]!r}")
    image = Image.open(io.BytesIO(data)).convert("RGBA")
    width, height = image.size
    if crop:
        if width != 1080 or height < 1920:
            raise RuntimeError(f"unexpected size {image.size}")
        image = image.crop((0, 0, 1080, 1920))
        out = ROOT / f"phone-{name}-1080x1920.png"
    else:
        out = ROOT / f"phone-{name}-{width}x{height}.png"
    image.save(out, format="PNG")
    print(f"saved {out} {image.size} {out.stat().st_size} bytes")
    return out


def tap(x: int, y: int) -> None:
    run(["adb", "shell", "input", "tap", str(x), str(y)])


def swipe(x1: int, y1: int, x2: int, y2: int, ms: int = 400) -> None:
    run(
        [
            "adb",
            "shell",
            "input",
            "swipe",
            str(x1),
            str(y1),
            str(x2),
            str(y2),
            str(ms),
        ]
    )


def text(value: str) -> None:
    escaped = value.replace(" ", "%s")
    run(["adb", "shell", "input", "text", escaped])


def key(code: int) -> None:
    run(["adb", "shell", "input", "keyevent", str(code)])


def main() -> None:
    cmd = sys.argv[1]
    if cmd == "cap":
        screencap(sys.argv[2], crop=len(sys.argv) > 3 and sys.argv[3] == "crop")
    elif cmd == "tap":
        tap(int(sys.argv[2]), int(sys.argv[3]))
    elif cmd == "swipe":
        swipe(*map(int, sys.argv[2:7]))
    elif cmd == "text":
        text(sys.argv[2])
    elif cmd == "key":
        key(int(sys.argv[2]))
    else:
        raise SystemExit(f"unknown command {cmd}")


if __name__ == "__main__":
    main()
