"""Preview the Blender pose studies in isolation. Requires Blender 4.5 and Pillow.

Run python3 design/training-companion/blender/preview.py --preview /tmp/poses.png.
The app uses scripts/bake-ponytail.cjs and the ponytail rig for every exercise.
"""
import argparse
import shutil
import subprocess
import tempfile
from pathlib import Path

from PIL import Image

CLIPS = (
    "bicep_curl", "hammer_curl", "lateral_raise", "front_raise",
    "dumbbell_shoulder_press", "squat", "bulgarian_split_squat", "bench_press",
    "crunch", "russian_twist", "idle", "rest",
)
SIZE = 240
RENDER_SIZE = 384


HEAD_SIZE = (168, 272)


def render(directory, blender, indices, angles):
    requests = ["still:0", *(f"head:{i}" for i in angles)]
    requests.extend(f"{clip}:{i}" for clip in CLIPS for i in indices)
    subprocess.run([blender, "-b", "--factory-startup", "--python-exit-code", "1",
                    "-P", str(Path(__file__).with_name("render-training-companion.py")),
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
        regions = [(0, 0, 168, 160), (0, 160, 168, 272)]
    for region in regions:
        part = mask.crop(region)
        box = part.getbbox()
        if not box or min(*box[:2], part.width - box[2], part.height - box[3]) < 2:
            raise ValueError(f"Empty or clipped part: {name}, {region}, {box}")
    return cell


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--blender", default=shutil.which("blender") or
                        "/Applications/Blender.app/Contents/MacOS/Blender")
    parser.add_argument("--preview", required=True, type=Path, help="Check the separated body and head plates.")
    parser.add_argument("--frames", type=Path, help="Use already rendered Blender frames.")
    args = parser.parse_args()
    indices = [0, 6, 12, 18, 24]
    angles = [0, 10, 21, 27, 35]
    with tempfile.TemporaryDirectory() as scratch:
        directory = args.frames or Path(scratch)
        if not args.frames:
            render(directory, args.blender, indices, angles)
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


if __name__ == "__main__":
    main()
