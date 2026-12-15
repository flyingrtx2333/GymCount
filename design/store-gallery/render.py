#!/usr/bin/env python3
"""Render the GymCount iPhone gallery from the matching, isolated capture pack."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import struct
import subprocess
import tempfile
from zipfile import ZIP_STORED, ZipFile

ROOT = Path(__file__).resolve().parent
LANGUAGES = ["zh-Hans", "zh-Hant", "en-US", "ko"]


def archive(path, base, files):
    with ZipFile(path, "w", ZIP_STORED) as bundle:
        for image in files:
            bundle.write(image, image.relative_to(base))
    with ZipFile(path) as bundle:
        if bundle.testzip() or len(bundle.filelist) != len(files):
            raise ValueError(f"Corrupt archive {path}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("inputs", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    assets, dest = args.inputs.resolve(), args.output.resolve()
    dest.mkdir(exist_ok=True, parents=True)
    if any(dest.iterdir()):
        parser.error("Choose an empty output directory")
    (dest / "demo").mkdir()
    images, manifest = [], {}
    shutil.copyfile(ROOT / "index.html", dest / "index.html")
    shutil.copyfile(assets / "icon.png", dest / "icon.png")
    with tempfile.TemporaryDirectory() as folder:
        tool = Path(folder) / "gallery"
        subprocess.run(["xcrun", "swiftc", ROOT / "Gallery.swift", "-o", tool], check=True)
        for locale in LANGUAGES:
            for options in [[], ["previews"]]:
                subprocess.run([tool, assets, locale, *options], env={**os.environ, "GYMCOUNT_GALLERY": str(dest)}, check=True)
            clip = Path("demo") / (locale + ".mp4")
            shutil.copyfile(assets / clip, dest / clip)
            posters = dest / "posters"
            pages = [posters / locale / f"{n:02d}.png" for n in range(1, 9)]
            for page in pages:
                data = page.read_bytes()
                if (not data.startswith(b"\x89PNG\r\n\x1a\n")
                        or struct.unpack(">IIBB", data[16:26]) != (1320, 2868, 8, 2)):
                    raise ValueError(f"Expected a 1320 × 2868 RGB PNG at {page}")
                manifest[page.relative_to(posters).as_posix()] = hashlib.sha256(data).hexdigest()
            archive(dest / f"GymCount-144-{locale}.zip", posters / locale, pages)
            images.extend(pages)
    archive(dest / "GymCount-144-iPhone.zip", dest / "posters", images)
    (dest / "sha256.json").write_text(json.dumps(manifest, indent=2)+"\n")


if __name__ == "__main__":
    main()
