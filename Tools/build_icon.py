"""Rebuild the macOS icon from AppIcon.svg with Inkscape 1.x and Pillow."""

from io import BytesIO
from pathlib import Path
import struct
import subprocess

from PIL import Image

TOOLS = Path(__file__).resolve().parent
DEST = TOOLS.parent / "Resources" / "AppIcon.icns"
# ICNS type, nominal size in points, backing scale.
SLOTS = [
    (b"icp4", 16, 1), (b"ic11", 16, 2),
    (b"icp5", 32, 1), (b"ic12", 32, 2),
    (b"ic07", 128, 1), (b"ic13", 128, 2),
    (b"ic08", 256, 1), (b"ic14", 256, 2),
    (b"ic09", 512, 1), (b"ic10", 512, 2),
]


def header(kind, data):
    return struct.pack(">4sI", kind, 8 + len(data))


def main():
    png = subprocess.check_output([
        "inkscape", str(TOOLS / "AppIcon.svg"), "--export-type=png",
        "--export-width=2048", "--export-filename=-",
    ])
    master = Image.open(BytesIO(png)).convert("RGBA")
    images = {}
    toc, entries = bytearray(), bytearray()
    for kind, points, scale in SLOTS:
        size = points * scale
        if size not in images:
            # At the smallest size, fit the tile to a 14 px square.
            source = master.crop((84, 84, 1964, 1964)) if size == 16 else master
            output = BytesIO()
            source.resize((size, size), Image.Resampling.LANCZOS).save(
                output, "PNG", optimize=True
            )
            images[size] = output.getvalue()
        item = header(kind, images[size])
        toc += item
        entries += item + images[size]

    body = header(b"TOC ", toc) + toc + entries
    icon = header(b"icns", body) + body
    with Image.open(BytesIO(icon)) as decoded:
        for _, points, scale in SLOTS:
            frame = decoded.icns.getimage((points, points, scale))
            assert frame.size == (points * scale,) * 2
            assert frame.getpixel((0, 0))[3] == 0
    DEST.write_bytes(icon)
    print(f"Verified {len(SLOTS)} sizes and wrote {DEST}")


if __name__ == "__main__":
    main()
