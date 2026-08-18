"""Create 9:16 Play Store assets without cropping native Pixel 8 captures."""

from __future__ import annotations

import sys
from pathlib import Path

from PIL import Image, ImageFilter, ImageOps


CANVAS_SIZE = (1350, 2400)
NATIVE_SIZE = (1080, 2400)


def frame(source: Path, destination: Path) -> None:
    with Image.open(source) as opened:
        image = opened.convert("RGB")

    if image.size != NATIVE_SIZE:
        raise ValueError(f"{source} has size {image.size}, expected {NATIVE_SIZE}")

    background = ImageOps.fit(image, CANVAS_SIZE, method=Image.Resampling.LANCZOS)
    background = background.filter(ImageFilter.GaussianBlur(radius=36))
    left = (CANVAS_SIZE[0] - image.width) // 2
    background.paste(image, (left, 0))
    background.save(destination, format="PNG", optimize=True)
    print(f"saved {destination} {background.size} {destination.stat().st_size} bytes")


def main() -> None:
    if len(sys.argv) != 3:
        raise SystemExit("usage: _frame_for_play.py SOURCE DESTINATION")
    frame(Path(sys.argv[1]), Path(sys.argv[2]))


if __name__ == "__main__":
    main()
