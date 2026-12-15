"""Render static B/H views in a disposable Blender background session."""
import argparse
import fnmatch
import json
import math
import runpy
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

load_plan = runpy.run_path(str(Path(__file__).with_name("views.py")))["plan"]


def aim(camera, target, radius, yaw, pitch, front):
    # The local camera looks along -Z. Explicit right axis prevents roll at the poles.
    a, b = math.radians(yaw + front), math.radians(pitch)
    right = Vector((math.cos(a), math.sin(a), 0))
    back = Vector((math.sin(a) * math.cos(b), -math.cos(a) * math.cos(b), math.sin(b)))
    rotation = Matrix((right, back.cross(right), back)).transposed().to_4x4()
    rotation.translation = target + back * radius
    camera.matrix_world = rotation


def clay(scene, target, span, front):
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 12
    scene.cycles.device = "CPU"
    scene.cycles.use_denoising = True
    scene.cycles.denoiser = 'OPENIMAGEDENOISE'
    scene.cycles.max_bounces = 2
    scene.render.threads_mode = "FIXED"
    scene.render.threads = 4
    scene.render.film_transparent = True
    scene.render.use_compositing = False
    scene.render.use_sequencer = False
    scene.render.use_freestyle = False
    scene.world = bpy.data.worlds.new("Inspection light")
    scene.world.color = (0.45, 0.45, 0.45)
    for obj in scene.objects:
        if obj.type == "LIGHT":
            obj.hide_render = True
    for layers in scene.view_layers:
        layers.use = layers == bpy.context.view_layer
    mat = bpy.data.materials.new("Neutral clay")
    mat.diffuse_color = (0.55, 0.55, 0.55, 1)
    bpy.context.view_layer.material_override = mat
    for yaw, pitch, power in [(-32, 47, 31), (103, 24, 18)]:
        light = bpy.data.lights.new("Inspection", "AREA")
        light.energy = power * span**2
        light.shape = "DISK"
        light.size = span * 1.3
        obj = bpy.data.objects.new(light.name, light)
        scene.collection.objects.link(obj)
        aim(obj, target, 2 * span, yaw, pitch, front)


def main():
    if not bpy.app.background:
        raise RuntimeError("Use a fresh background process. The scene changes only in memory.")
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("root", type=Path)
    p.add_argument("--scope", required=True, choices=["head", "body"])
    p.add_argument("--center", type=float, nargs=3, required=True, metavar=("X", "Y", "Z"))
    p.add_argument("--span", type=float, required=True, help="Ortho width in scene units")
    p.add_argument("--front", type=float, default=0, help="Angle from -Y toward +X, degrees")
    p.add_argument("--size", type=int, default=640)
    p.add_argument("--frame", type=int)
    p.add_argument("--hide", nargs="+", default=[], help="Blender object name globs to hide for this run")
    p.add_argument("--mode", choices=["clay", "scene"], default="clay")
    selection = p.add_mutually_exclusive_group(required=True)
    selection.add_argument("--ids", nargs="+")
    selection.add_argument("--all", action="store_true")
    args = p.parse_args(sys.argv[sys.argv.index("--") + 1:])
    if not math.isfinite(args.span) or args.span <= 0 or args.size < 32:
        p.error("Use a positive span and size >= 32")
    if not all(math.isfinite(x) for x in args.center + [args.front]):
        p.error("Invalid camera placement")
    root = args.root.resolve()
    _, groups = load_plan(root)
    available = {v["id"]: v for g in groups for v in g if v["scope"] == args.scope}
    ids = args.ids or list(available)
    if not ids or len(ids) != len(set(ids)) or set(ids) - available.keys():
        p.error(f"Expected distinct {args.scope} IDs from {list(available)}")
    out = root / ("clay" if args.mode == "clay" else "render")
    out.mkdir(exist_ok=True)
    paths = [out / (key + suffix) for key in ids for suffix in (".png", ".camera.json")]
    if any(path.exists() for path in paths):
        p.error("Existing frames would be overwritten. Use a new review directory or select missing IDs.")

    scene = bpy.context.scene
    if args.frame is not None:
        scene.frame_set(args.frame)
    hidden = []
    for pattern in args.hide:
        matched = [o for o in scene.objects if fnmatch.fnmatchcase(o.name, pattern)]
        if not matched:
            p.error(f"No object matches {pattern!r}")
        for obj in matched:
            obj.hide_render = True
            hidden.append(obj.name)
    data = bpy.data.cameras.new("Orthographic inspection")
    camera = bpy.data.objects.new(data.name, data)
    scene.collection.objects.link(camera)
    scene.camera = camera
    data.type = "ORTHO"
    data.ortho_scale = args.span
    data.clip_start = max(0.00001, args.span / 1000)
    data.clip_end = 100 * args.span
    scene.render.resolution_x = scene.render.resolution_y = args.size
    scene.render.resolution_percentage = 100
    scene.render.pixel_aspect_x = scene.render.pixel_aspect_y = 1
    scene.render.use_border = False
    scene.render.use_multiview = False
    scene.render.use_sequencer = False
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    target = Vector(args.center)
    if args.mode == "clay":
        clay(scene, target, args.span, args.front)
    for ident in ids:
        v = available[ident]
        aim(camera, target, 5 * args.span, v["yaw"], v["pitch"], args.front)
        scene.render.filepath = str(out / (ident + ".png"))
        bpy.context.view_layer.update()
        expected = camera.matrix_world.copy()
        if "FINISHED" not in bpy.ops.render.render(write_still=True):
            raise RuntimeError(f"Blender failed at {ident}")
        if scene.camera != camera or camera.matrix_world != expected:
            raise RuntimeError(f"Camera changed during {ident}. Check timeline markers or drivers.")
        meta = dict(view=v, center=args.center, span=args.span, front=args.front,
                    matrix_world=[list(row) for row in expected], frame=scene.frame_current,
                    resolution=args.size, mode=args.mode, hidden=hidden, source=Path(bpy.data.filepath).name)
        (out / (ident + ".camera.json")).write_text(json.dumps(meta, ensure_ascii=False, indent=2), encoding="utf-8")
        print("Rendered", ident, flush=True)


if __name__ == "__main__":
    main()
