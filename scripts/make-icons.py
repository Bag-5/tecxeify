#!/usr/bin/env python3
"""Generate Tauri + Inno Setup icon sizes from one square source image.

Usage:
    python scripts/make-icons.py --source brand.png --out template/desktop/src-tauri/icons
    python scripts/make-icons.py --out template/desktop/src-tauri/icons   # placeholder icon

Requires Pillow (`pip install pillow`).

Outputs:
    32x32.png, 128x128.png, 128x128@2x.png (256x256), icon.ico (16..256)
"""
import argparse
import sys
from pathlib import Path

try:
    from PIL import Image, ImageDraw, ImageFont
except ImportError:
    sys.exit("Pillow is required: pip install pillow")

PNG_SIZES = {"32x32.png": 32, "128x128.png": 128, "128x128@2x.png": 256}
ICO_SIZES = [(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)]


def make_placeholder(size: int = 1024) -> Image.Image:
    """A simple dark rounded-square icon with a 'T' — replace with real brand art."""
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    margin = size // 16
    radius = size // 5
    draw.rounded_rectangle(
        [margin, margin, size - margin, size - margin], radius=radius, fill=(24, 30, 44, 255)
    )
    draw.rounded_rectangle(
        [margin + size // 28, margin + size // 28, size - margin - size // 28, size - margin - size // 28],
        radius=radius - size // 40,
        outline=(56, 189, 248, 255),
        width=max(2, size // 48),
    )
    font = None
    for name in ("segoeuib.ttf", "arialbd.ttf", "arial.ttf"):
        try:
            font = ImageFont.truetype(name, int(size * 0.56))
            break
        except OSError:
            continue
    if font is None:
        font = ImageFont.load_default()
    text = "T"
    box = draw.textbbox((0, 0), text, font=font)
    x = (size - (box[2] - box[0])) / 2 - box[0]
    y = (size - (box[3] - box[1])) / 2 - box[1]
    draw.text((x, y), text, font=font, fill=(248, 250, 252, 255))
    return img


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--source", type=Path, help="1024x1024 (or larger square) PNG source; omit for placeholder")
    parser.add_argument("--out", type=Path, default=Path("template/desktop/src-tauri/icons"))
    args = parser.parse_args()

    if args.source:
        if not args.source.is_file():
            sys.exit(f"Source image not found: {args.source}")
        img = Image.open(args.source).convert("RGBA")
        if img.width != img.height:
            side = min(img.width, img.height)
            left, top = (img.width - side) // 2, (img.height - side) // 2
            img = img.crop((left, top, left + side, top + side))
    else:
        img = make_placeholder()

    args.out.mkdir(parents=True, exist_ok=True)
    for filename, px in PNG_SIZES.items():
        img.resize((px, px), Image.LANCZOS).save(args.out / filename, format="PNG")
        print(f"wrote {args.out / filename} ({px}x{px})")

    ico = args.out / "icon.ico"
    img.save(ico, format="ICO", sizes=ICO_SIZES)
    print(f"wrote {ico} ({', '.join(f'{w}x{h}' for w, h in ICO_SIZES)})")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
