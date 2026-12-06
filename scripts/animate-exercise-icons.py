"""Render transparent loops from the existing illustrations and their motion anchors.

Run with: uv run --with scipy --with numpy --with opencv-python-headless --with pillow python scripts/animate-exercise-icons.py
"""
from pathlib import Path
import json
import os
import zipfile
from html import escape
from urllib.parse import quote

import cv2
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
ART = ROOT / "design/exercise-icons"
MOTION = ART / "motion"
OUTPUT = ROOT / "GymCount iOS/ExerciseAnimations"
PHONE = {"bench_press", "squat", "deadlift", "overhead_press", "barbell_row", "bicep_curl",
         "dumbbell_shoulder_press", "front_raise", "bulgarian_split_squat", "lateral_raise", "hammer_curl"}
SIZE = 320
HALF = 14


def read_poses():
    poses = {}
    for line in (MOTION / "poses.txt").read_text().splitlines():
        line = line.partition("#")[0].strip()
        if not line:
            continue
        if line.startswith("["):
            points = []
            poses[line[1:-1]] = points
            continue
        motion, coordinates = line.split("|")
        dx, dy = map(float, motion.split())
        for point in coordinates.split():
            x, y = map(float, point.split(","))
            points.append((x, y, dx, dy))
    return poses


class PoseMesh:
    """A locally rigid mesh, connected strongly on the figure and weakly across empty space."""
    def __init__(self, alpha, points, rigid, equipment):
        from scipy.sparse import coo_matrix, diags
        from scipy.sparse.linalg import splu

        axis = np.linspace(-.24, 1.24, 81)
        self.rest = np.stack(np.meshgrid(axis, axis), axis=-1).reshape(-1, 2)
        indices = np.arange(len(self.rest)).reshape(81, 81)
        connections = [(indices[:, :-1], indices[:, 1:]), (indices[:-1], indices[1:]),
                       (indices[:-1, :-1], indices[1:, 1:]), (indices[:-1, 1:], indices[1:, :-1])]
        first = np.concatenate([a.ravel() for a, _ in connections])
        last = np.concatenate([b.ravel() for _, b in connections])
        rest = self.rest
        def opacity(pos):
            x, y = (pos * (alpha.shape[0] - 1)).round().astype(int).T
            inside = (x >= 0) & (x < alpha.shape[1]) & (y >= 0) & (y < alpha.shape[0])
            out = np.zeros(len(x))
            out[inside] = alpha[y[inside], x[inside]]
            return out
        mid = (rest[first] + rest[last]) / 2
        coverage = np.minimum(np.minimum(opacity(rest[first]), opacity(rest[last])), opacity(mid))
        stiffness = .035 + 2.0 * coverage
        for x, y, rx, ry in rigid:
            patch = ((mid[:, 0] * 100 - x) / rx)**2 + ((mid[:, 1] * 100 - y) / ry)**2 < 1
            stiffness[patch] *= 20
        stiffness /= np.sum((rest[first] - rest[last])**2, axis=1) / (axis[1] - axis[0])**2
        i = np.concatenate([first, last])
        j = np.concatenate([last, first])
        w = np.tile(stiffness, 2)
        n = len(rest)
        pins = np.zeros(n)
        goals = np.zeros_like(rest)
        for x, y, dx, dy in points:
            # Attach a handle to a small patch, so a wrist or plate moves together.
            dist = np.sum((rest - [x / 100, y / 100])**2, axis=1)
            attachment = 1.6 * np.exp(-dist / (.019**2))
            pins += attachment
            goals += attachment[:, None] * np.array([dx, dy]) / 100
        # Enforce a single translation along straight shafts and fixed machine rails.
        for x0, y0, x1, y1, dx, dy in equipment:
            region = ((rest[:, 0] >= x0 / 100) & (rest[:, 0] <= x1 / 100)
                      & (rest[:, 1] >= y0 / 100) & (rest[:, 1] <= y1 / 100))
            pins[region] += 100
            goals[region] += np.array([dx, dy])
        boundary = (np.abs(rest - .5).max(axis=1) > .728)
        pins[boundary] += 10
        diag = np.bincount(i, w, minlength=n) + pins
        mat = diags(diag).tocsc() + coo_matrix((-w, (i, j)), shape=(n, n)).tocsc()
        solver = splu(mat)
        edge = rest[i] - rest[j]
        base = (rest * pins[:, None] + goals)
        def accumulate(values):
            return np.bincount(i, w * values, minlength=n)
        pos = rest.copy()
        for _ in range(80):
            current = pos[i] - pos[j]
            a = accumulate(np.sum(edge * current, axis=1))
            b = accumulate(edge[:, 0] * current[:, 1] - edge[:, 1] * current[:, 0])
            mag = np.maximum(np.hypot(a, b), 1e-12)
            cs = (a[i]/mag[i] + a[j]/mag[j]) / 2
            sn = (b[i]/mag[i] + b[j]/mag[j]) / 2
            target = np.column_stack((accumulate(cs*edge[:, 0] - sn*edge[:, 1]),
                                      accumulate(sn*edge[:, 0] + cs*edge[:, 1])))
            pos = solver.solve(target + base)
        self.delta = pos - rest

    def inverse(self, amount):
        from scipy.interpolate import LinearNDInterpolator
        axis = np.linspace(-.24, 1.24, 161)
        samples = np.stack(np.meshgrid(axis, axis), axis=-1)
        if amount == 0:
            return samples.astype(np.float32)
        inverse = LinearNDInterpolator(self.rest + amount*self.delta, self.rest)(samples)
        return np.where(np.isfinite(inverse), inverse, samples).astype(np.float32)


def mesh_frames(name, original, points):
    src = np.asarray(original, dtype=np.float32) / 255
    src[:, :, :3] *= src[:, :, 3:4]
    parts = json.loads((MOTION / "rigid-parts.json").read_text())
    equipment = json.loads((MOTION / "equipment.json").read_text())
    mesh = PoseMesh(src[:, :, 3], points, parts[name], equipment.get(name, []))
    samples = []
    for i in range(HALF + 1):
        amount = (1 - np.cos(i * np.pi / HALF)) / 2
        mapping = mesh.inverse(amount)
        # Align the first and last grid samples with the edges of the larger canvas.
        coord = np.linspace(0, 160, 481, dtype=np.float32)
        gx, gy = np.meshgrid(coord, coord)
        uv = cv2.remap(mapping, gx, gy, cv2.INTER_LINEAR, borderMode=cv2.BORDER_REPLICATE)
        frame = cv2.remap(src, uv[:, :, 0] * (original.width - 1), uv[:, :, 1] * (original.height - 1),
                          cv2.INTER_LINEAR, borderMode=cv2.BORDER_CONSTANT)
        frame[:, :, :3] /= np.maximum(frame[:, :, 3:4], 1e-6)
        samples.append(Image.fromarray(np.uint8(np.clip(frame * 255, 0, 255))))
    return samples


def render(name, points):
    original = Image.open(ART / "native-poses" / (name + ".png")).convert("RGBA")
    sheet = MOTION / "keyframes" / (name + ".png")
    atlas = sheet.with_suffix(".webp")
    if atlas.exists():
        from exercise_atlas import atlas_frames
        samples = atlas_frames(atlas, HALF)
    elif name in {"bicep_curl", "lateral_raise"}:
        from exercise_keyframes import render_keyframes
        samples = render_keyframes(sheet, HALF)
    else:
        if name != "plank":
            raise FileNotFoundError(atlas)
        samples = mesh_frames(name, original, points)
    boxes = np.array([f.getchannel("A").getbbox() for f in samples])
    low, high = boxes[:, :2].min(axis=0), boxes[:, 2:].max(axis=0)
    side = max(high - low) + 6
    x, y = (low + high - side) // 2
    crop = (x, y, x + side, y + side)
    if atlas.exists():
        crop = (0, 0, samples[0].width, samples[0].height)
    if name == "lateral_raise":
        # Use the illustrated top position wherever the system displays a still.
        original = samples[-1].crop(crop).resize(original.size, Image.Resampling.LANCZOS)
        original.save(ART / "native-poses" / (name + ".png"))
    palette_source = original.convert("RGB")
    if atlas.exists():
        # Capture the full range of equipment, muscle and antialiasing colours.
        palette_source = Image.open(atlas).convert("RGB")
    palette = palette_source.quantize(colors=248, method=Image.Quantize.MEDIANCUT)
    colors = palette.getpalette()[:248 * 3]
    # Pillow pads short palettes with black. Reserve the last slot for transparency.
    colors += [0] * (768 - len(colors))
    palette.putpalette(colors)
    frames = []
    for f in samples:
        f = f.crop(crop).resize((SIZE, SIZE), Image.Resampling.LANCZOS)
        indices = np.array(f.convert("RGB").quantize(palette=palette, dither=Image.Dither.NONE))
        indices[indices >= 248] = 0
        indices[np.asarray(f.getchannel("A")) < 96] = 255
        indexed = Image.frombytes("P", (SIZE, SIZE), indices.tobytes())
        indexed.putpalette(colors)
        frames.append(indexed)
    cycle = frames + frames[-2:0:-1]
    durations = [130] + [70] * (HALF - 1) + [140] + [90] * (HALF - 1)
    folder = OUTPUT if name in PHONE else MOTION / "gifs"
    folder.mkdir(parents=True, exist_ok=True)
    target = folder / ("motion-" + name + ".gif")
    cycle[0].save(target, save_all=True, append_images=cycle[1:], duration=durations, loop=0,
                  transparency=255, disposal=2, optimize=False, background=255)
    return target


def gallery(items):
    review = json.loads((MOTION / "review.json").read_text())
    cards = []
    for exercise, title, link in items:
        url = quote(link, safe="/.")
        data = review[exercise]
        sources = " · ".join(f'<a href="{escape(src, quote=True)}">{label}</a>' for label, src in data["sources"])
        cards.append(f'<article><a href="{url}"><img src="{url}" width="200" height="200" loading="lazy" alt="{escape(title)}"></a>'
                     f'<h2>{escape(title)}</h2><small>{data["change"]}</small><p>{escape(data["check"])}</p><footer>{sources}</footer></article>')
    return """<!doctype html><html lang="zh-CN"><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1"><title>40 个动作 · 真人示范核对</title>
<style>:root{color-scheme:light dark}body{max-width:1160px;margin:32px auto;padding:0 18px;font:16px/1.6 system-ui}
main{display:grid;grid-template-columns:repeat(auto-fit,minmax(205px,1fr));gap:20px}
article{display:flex;flex-direction:column;border:1px solid #8886;border-radius:12px;padding:14px}
img{display:block;width:100%;height:auto;aspect-ratio:1}h2{font-size:18px;margin:12px 0 0}
small{opacity:.72}p{margin:6px 0 12px}footer{margin-top:auto}a{color:inherit;text-underline-offset:3px}</style>
<h1>40 个动作 · 真人示范核对</h1><main>""" + "".join(cards) + "</main></html>"


def export_gallery(outputs):
    export = ROOT / "build/exercise-motion"
    export.mkdir(parents=True, exist_ok=True)
    names = {icon["id"]: icon["name"] for icon in json.loads((ART / "catalog.json").read_text())["icons"]}
    local_items, zip_items = [], []
    with zipfile.ZipFile(export / "GymCount-40-exercises.zip", "w", zipfile.ZIP_DEFLATED) as archive:
        for path in outputs:
            name = names[path.stem.removeprefix("motion-")]
            filename = name + ".gif"
            archive.write(path, filename)
            local_items.append((path.stem.removeprefix("motion-"), name, os.path.relpath(path, export)))
            zip_items.append((path.stem.removeprefix("motion-"), name, filename))
        archive.writestr("预览.html", gallery(zip_items))
    (export / "预览.html").write_text(gallery(local_items))
    print(f"{len(outputs)} loops, {sum(p.stat().st_size for p in outputs):,} bytes")


if __name__ == "__main__":
    poses = read_poses()
    assert set(poses) == {p.stem for p in (ART / "native-poses").glob("*.png")}
    outputs = [render(name, points) for name, points in poses.items()]
    export_gallery(outputs)
