"""Bake the Moon Rabbit on a development Mac (Blender 4.5, Pillow with WebP).

Run from the checkout: python3 scripts/pack-companion-art.py
The app uses local WebP atlases, a neck track and a static fallback.
"""
import argparse
import json
import shutil
import subprocess
import tempfile
from pathlib import Path

from PIL import Image

CATALOG = Path("GymCount iOS/TrainingArtwork.xcassets")
CLIPS = (
    "bicep_curl", "hammer_curl", "lateral_raise", "front_raise",
    "dumbbell_shoulder_press", "squat", "bulgarian_split_squat", "bench_press",
    "idle", "rest",
)
SIDE = 5
COUNT = SIDE * SIDE
SIZE = 240
RENDER_SIZE = 384


HEAD_SIZE = (168, 288)
HEAD_SIDE = 6


def render(directory, blender, indices, angles):
    requests = ["still:0", *(f"head:{i}" for i in angles)]
    requests.extend(f"{clip}:{i}" for clip in CLIPS for i in indices)
    subprocess.run([blender, "-b", "--factory-startup", "--python-exit-code", "1",
                    "-P", str(Path(__file__).with_name("render-moon-rabbit.py")),
                    "--", str(directory.resolve()), str(RENDER_SIZE), *requests], check=True)


def frame(directory, name, head=False):
    size = HEAD_SIZE if head else (SIZE, SIZE)
    with Image.open(directory / f"{name}.png") as source:
        if source.size != (round(RENDER_SIZE * size[0] / size[1]), RENDER_SIZE) or source.mode != "RGBA":
            raise ValueError(f"Unexpected render format for {name}")
        cell = source.resize(size, Image.Resampling.LANCZOS)
    mask = cell.getchannel("A").point(lambda x: 255 if x > 16 else 0)
    regions = [(0, 0, *size)]
    if head:
        regions = [(0, 0, 168, 160), (0, 160, 62, 288), (62, 160, 168, 288)]
    for region in regions:
        part = mask.crop(region)
        box = part.getbbox()
        if not box or min(*box[:2], part.width - box[2], part.height - box[3]) < 2:
            raise ValueError(f"Empty or clipped part: {name}, {region}, {box}")
    return cell


def asset(name, filename):
    target = CATALOG / f"CompanionStudio-{name}.dataset"
    target.mkdir(exist_ok=True)
    metadata = {"data": [{"filename": filename, "idiom": "universal"}],
                "info": {"author": "xcode", "version": 1}}
    (target / "Contents.json").write_text(json.dumps(metadata, indent=2) + "\n")
    return target / filename


def atlas(name, cells, columns):
    w, h = cells[0].size
    sheet = Image.new("RGBA", (columns * w, len(cells) // columns * h))
    for i, cell in enumerate(cells):
        sheet.paste(cell, (i % columns * w, i // columns * h))
    sheet.save(asset(name, "atlas.webp"), "WEBP", quality=94, method=5, alpha_quality=100)


def pack(directory):
    tracks = {}
    for clip in CLIPS:
        layers = ["back"]
        if (directory / f"{clip}-0-front.png").is_file():
            layers.append("front")
        cells = [frame(directory, f"{clip}-{i}-{layer}") for layer in layers for i in range(COUNT)]
        atlas(clip, cells, SIDE)
        joints = [json.loads((directory / f"{clip}-{i}.json").read_text()) for i in range(COUNT)]
        track = []
        for i, joint in enumerate(joints):
            x, y, scale, roll, yaw = joint
            if clip != "bench_press" and abs(roll) > .0001:
                raise ValueError(f"Head is not level in {clip} frame {i}")
            # Register the foreground in the portrait's 120 pt coordinate system.
            # Its centre tracks both weights, or the single waving paw.
            front_x = front_y = 0
            if len(layers) == 2:
                alpha = cells[COUNT + i].getchannel("A")
                l, t, r, b = alpha.point(lambda v: 255 if v >= 128 else 0).getbbox()
                front_x, front_y = (l + r) * 60 / SIZE, (t + b) * 60 / SIZE
            track.append(dict(x=x, y=y, scale=scale, roll=roll, yaw=yaw,
                              frontX=front_x, frontY=front_y))
        tracks[clip] = track
    atlas("head", [frame(directory, f"head-{i}", True) for i in range(HEAD_SIDE**2)], HEAD_SIDE)
    asset("rig", "tracks.json").write_text(json.dumps(tracks, separators=(",", ":")) + "\n")
    frame(directory, "still-0").save(CATALOG / "TrainingCompanion-idle.imageset" / "sprite.png")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--blender", default=shutil.which("blender") or
                        "/Applications/Blender.app/Contents/MacOS/Blender")
    parser.add_argument("--preview", type=Path, help="Check the separated body and head plates.")
    parser.add_argument("--frames", type=Path, help="Pack already rendered Blender frames.")
    args = parser.parse_args()
    indices = [0, 6, 12, 18, 24] if args.preview else range(COUNT)
    angles = [0, 10, 21, 27, 35] if args.preview else range(HEAD_SIDE**2)
    with tempfile.TemporaryDirectory() as scratch:
        directory = args.frames or Path(scratch)
        if not args.frames:
            render(directory, args.blender, indices, angles)
        if args.preview:
            grid = Image.new("RGB", (SIZE * len(indices), SIZE * len(CLIPS) + HEAD_SIZE[1]), "#21211f")
            for col, i in enumerate(angles):
                cell = frame(directory, f"head-{i}", True)
                grid.paste(cell, (col * SIZE + (SIZE - cell.width) // 2, 0), cell)
            for row, clip in enumerate(CLIPS):
                for col, index in enumerate(indices):
                    for layer in ("back", "front"):
                        name = f"{clip}-{index}-{layer}"
                        if (directory / f"{name}.png").is_file():
                            cell = frame(directory, name)
                            grid.paste(cell, (col * SIZE, HEAD_SIZE[1] + row * SIZE), cell)
            grid.save(args.preview)
            return
        pack(directory)


if __name__ == "__main__":
    main()
