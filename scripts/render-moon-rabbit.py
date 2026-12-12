"""Offline 3D pose renderer for GymCount. Invoked by pack-companion-art.py.

Coordinates are X right, Y away from the viewer, Z up. The floor stays at Z=0.
Only the baked atlas ships. No 3D engine or model is required on the phone.
"""
import json
import sys
from math import atan2, cos, pi, sin, sqrt
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.engine = "CYCLES"
scene.cycles.samples = 12
scene.cycles.use_denoising = True
scene.cycles.max_bounces = 3
scene.cycles.use_adaptive_sampling = False
scene.render.film_transparent = True
scene.render.resolution_percentage = 100
scene.render.image_settings.color_mode = "RGBA"
scene.render.image_settings.file_format = "PNG"
scene.view_settings.view_transform = "Standard"
scene.world = bpy.data.worlds.new("Studio")
scene.world.color = (0.48, 0.44, 0.406)
bpy.ops.object.camera_add(location=(0, -350, 60.6), rotation=(pi / 2, 0, 0))
camera = scene.camera = bpy.context.object
camera.data.type = "ORTHO"
camera.data.ortho_scale = 132
camera.data.clip_end = 800


def light(position, size, power, tint):
    bpy.ops.object.light_add(type="AREA", location=position)
    obj = bpy.context.object
    obj.data.energy = power
    obj.data.color = tint
    obj.data.shape = "DISK"
    obj.data.size = size
    obj.rotation_euler = (Vector((0, 0, 60)) - obj.location).to_track_quat("-Z", "Y").to_euler()


light((111, -148, 179), 111, 237000, (1, .97, .96))
light((-104, 16, 68), 105, 61500, (1, .635, .321))
light((-70, 75, 165), 110, 175000, (1, .83, .60))
light((0, -121, 132), 94, 29800, (1, .98, .96))
light((14, -171, -35), 160, 86000, (1, .96, .915))
light((93, -42, 15), 82, 11720, (.995, .976, .97))


def material(name, color, roughness=.5, glow=0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    inputs = mat.node_tree.nodes["Principled BSDF"].inputs
    inputs["Base Color"].default_value = (*color, 1)
    if name == "Rubber":
        inputs["Specular IOR Level"].default_value = .318
    if name == "Dark glass":
        inputs["Specular IOR Level"].default_value = .25
    inputs["Roughness"].default_value = roughness
    if glow:
        inputs["Emission Color"].default_value = (*color, 1)
        inputs["Emission Strength"].default_value = glow
    return mat


ivory = material("Porcelain", (0.74, 0.628, 0.545), 0.53, 0.031)
orange = material("Tangerine", (.696, .143, .008), .61, .034)
scarf = material("Silk", (.832, .158, .011), .625)
lining = material("Lining", (0.693, 0.161, .017), .68)
fold = material("Fold", (0.492, .088, .005), .67)
visor = material("Dark glass", (.012, .0045, .003), .115)
led = material("Amber", (1, .485, .069), .4, 1.32)
end_cap = material("End cap", (.764, .146, .009), .56, .188)
rubber = material("Rubber", (.032, .024, .024), .402)
metal = material("Steel", (.37, .35, .35), .25)
bench_pad = material("Bench", (.099, .106, .109))
scene.use_nodes = True
nodes = scene.node_tree.nodes
glow = nodes.new("CompositorNodeGlare")
glow.glare_type = "FOG_GLOW"
glow.quality = "HIGH"
glow.inputs["Threshold"].default_value = 1.4
glow.inputs["Size"].default_value = .18
scene.node_tree.links.new(nodes["Render Layers"].outputs["Image"], glow.inputs["Image"])
scene.node_tree.links.new(glow.outputs["Image"], nodes["Composite"].inputs["Image"])


def spin(angle, axis="Y"):
    return Matrix.Rotation(angle, 3, axis)


def mount(obj, parent, position, rotation=None):
    obj.parent = parent
    obj.location = position
    if rotation is not None:
        obj.rotation_euler = rotation.to_euler()
    return obj


def group(parent, position=(0, 0, 0), rotation=None, layer=None):
    obj = bpy.data.objects.new("Joint", None)
    scene.collection.objects.link(obj)
    if layer:
        obj["part"] = layer
    return mount(obj, parent, position, rotation)


def surface(parent, position, mat, sampler, rotation=None, rows=30, cols=56):
    vertices = [sampler(i / rows, j * 2 * pi / cols) for i in range(rows + 1) for j in range(cols)]
    faces = []
    for i in range(rows):
        for j in range(cols):
            a = i * cols + j
            b = i * cols + (j + 1) % cols
            faces.append((a, b, b + cols, a + cols))
    mesh = bpy.data.meshes.new("Contour")
    mesh.from_pydata(vertices, [], faces)
    mesh.materials.append(mat)
    mesh.polygons.foreach_set("use_smooth", [True] * len(faces))
    obj = bpy.data.objects.new(mat.name, mesh)
    scene.collection.objects.link(obj)
    return mount(obj, parent, position, rotation)


def power(x, k):
    return (1 if x >= 0 else -1) * abs(x) ** k


def oval(parent, center, radii, mat=ivory, rotation=None, exponent=1, taper=0):
    def shape(t, angle):
        lat = (t - .5) * pi
        z = power(sin(lat), exponent)
        r = power(cos(lat), exponent) * (1 - taper * z)
        return (radii[0] * r * power(cos(angle), exponent),
                radii[1] * r * power(sin(angle), exponent), radii[2] * z)
    return surface(parent, center, mat, shape, rotation)


def link(parent, a, b, radius):
    v = Vector(b) - Vector(a)
    oval(parent, Vector(a) + v / 2, (radius, radius, radius + v.length / 2),
         rotation=v.to_track_quat("Z", "Y"), exponent=.85)


def disc(parent, x, length, radius, mat, bevel):
    bpy.ops.mesh.primitive_cylinder_add(vertices=48, radius=radius, depth=length)
    obj = mount(bpy.context.object, parent, (x, 0, 0), spin(pi / 2))
    obj.data.materials.append(mat)
    modifier = obj.modifiers.new("Edge", "BEVEL")
    modifier.width, modifier.segments = bevel, 5
    for f in obj.data.polygons:
        f.use_smooth = len(f.vertices) == 4


def weight(parent, position, angle=0, yaw=.325, bar=False):
    mount_point = group(parent, position, spin(angle) @ spin(yaw, "Z"))
    offset = 48 if bar else 12.73
    disc(mount_point, 0, 2 * offset, 2.95, metal, .5)
    for side in (-1, 1):
        disc(mount_point, side * offset, 9.21, 13 if bar else 10.82, rubber, 1.85)
        disc(mount_point, side * (offset + 4.85), 1.9, 6.14, end_cap, .72)
    return mount_point


def ear(root, side, socket):
    # The floppy ear turns over its orange lining in a continuous arch.
    floppy = side == 1
    pivot = group(root, socket, spin(-.044 if not floppy else 0))
    for inset in (False, True):
        def shape(t, a):
            w = sin(pi * t) ** 0.411
            if floppy:
                # Sweep a rounded tube from crown to a soft, forward-folded tip.
                u = min(1, t * 1.32)
                phi = 2.02 * u + .503
                x, z = 11.75 - 17.1 * cos(phi), -13.81 + 22.73 * sin(phi)
                cap = max(0, t * 1.32 - 1) / .32 * pi / 2
                tip = 8.54 * sin(cap)
                r = min(1, u * 6) * (6.45 + 1.57 * u) * cos(cap) * cos(a)
                if inset:
                    q = sin(pi * t) ** .5
                    alpha = .79 + 1.89 * t
                    return (8.55 - 14.15 * cos(alpha), -8.55 - 4.486 * q * sin(a),
                            -15.6 + 20.55 * sin(alpha) + 4.181 * q * cos(a))
                return (x - r * cos(phi) + tip * sin(phi), 10 * min(1, u * 6) * cos(cap) * sin(a),
                        z + r * sin(phi) + tip * cos(phi))
            r = (5.3 if inset else 11.07) * w * (0.656 + 0.572 * t)
            return (r * cos(a) + (1.498 if inset else 0), .7 * r * sin(a) - (6.7 if inset else 0),
                    (38.04 if inset else 43.61) * t - 6)
        surface(pivot, (0, 0, 0), (fold if floppy else lining) if inset else ivory, shape, rows=48)


def shell(head):
    oval(head, (0, 0, 0), (35, 26, 28.79), exponent=.815, taper=.095)
    panel = group(head, (3.13, -17.38, .084))
    oval(panel, (0, 0, 0), (27.45, 12, 19.32), visor, exponent=.728)


def fallback_face(head):
    panel = group(head, (3.13, -17.38, .084))
    for side in (-1, 1):
        oval(panel, (side * 12.2, -11.7, -.9), (2.7, .7, 5.8), led)
    for i in range(-6, 7):
        oval(panel, (i * .55, -12, -8.8 + .055 * i * i), (.78, .6, .76), led)


def portrait(yaw):
    # One 84 × 144 unit plate. Keep the ears separate below the face, with
    # their sockets at (18, 123) and (42, 123). No planar stretch during turns.
    camera.data.ortho_scale = 144
    camera.location.z = 28.6
    turn = spin(yaw, "Z")
    shell(group(None, (0, 0, 60.6), turn))
    for s in (-1, 1):
        pivot = group(None, (-24 if s == -1 else 0, 0, -22.4), turn)
        ear(pivot, s, (0, 0, 0))


def rabbit_head(parent, center, tilt):
    # Retain a shadow caster on the neck and scarf in both body passes.
    head = group(parent, center, spin(tilt), layer="head")
    shell(head)
    return head


def torso(parent, root):
    body = group(parent, root)
    oval(body, (0, 0, 1), (22.46, 17.46, 17.17), exponent=.94, taper=.164)
    # Taper the folded neckerchief down the front of the chest.
    def bib(t, a):
        r = .6 + t * 15.1
        return (r * cos(a), -16.3 + t * 8.4 + (1.73 + 6.12 * t + .91 * sin(4 * pi * t)) * sin(a),
                t * 14 + .75 * cos(t * 3 * pi) * t)
    surface(body, (4.1, -1.11, 1.17), scarf, bib)
    oval(body, (0, -4, 13), (19.3, 15.7, 4.14), scarf, spin(.05))


def foot(parent, ankle, angle=0):
    yaw = (.61 if ankle[0] > 0 else -.61) if angle else 0
    shoe = group(parent, ankle, spin(yaw, "Z") @ spin(angle, "X"))
    oval(shoe, (0, -2.6, -4.9), (12.65, 15.6, 2.49), orange, exponent=.70)
    oval(shoe, (0, -3.58, 0.234), (12.043, 15.3, 6.94), exponent=.86, taper=.2)


def bend(a, b, pole, length):
    """Two equal bones. The pole selects the side of the joint's bend."""
    segment = Vector(b) - Vector(a)
    axis = segment.normalized()
    tangent = Vector(pole) - axis * Vector(pole).dot(axis)
    assert segment.length <= length * 2, (a, b, length)
    return Vector(a) + .5 * segment + tangent.normalized() * sqrt(length**2 - segment.length_squared / 4)


def arm(parent, shoulder, elbow, wrist, roll=0, forearm=None):
    link(parent, shoulder, elbow, 7)
    parent = forearm or parent
    link(parent, elbow, Vector(wrist) - Vector((0, 0, 2.6)), 6.36)
    oval(parent, Vector(wrist) + Vector((0.737, -1.3, -1.78)), (7.2, 8.32, 7.92), ivory, spin(roll), .92)


def platform(parent, y, high, length):
    def pad(location, dimensions, mat):
        bpy.ops.mesh.primitive_cube_add(size=1)
        block = mount(bpy.context.object, parent, location)
        block.dimensions = dimensions
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
        block.data.materials.append(mat)
        edge = block.modifiers.new("Round edges", "BEVEL")
        edge.width, edge.segments = 1.8, 4
    pad((0, y, high - 3.1), (46, length, 6.2), bench_pad)
    pad((0, y, high - 7), (43, length - 2, 2), orange)
    for end in (-1, 1):
        pad((0, y + end * (length / 2 - 6), (high - 7) / 2), (38, 6, high - 7), rubber)


def upper(parent, s, clip, p):
    shoulder = (s * 16, 0, 34)
    roll, yaw = 0, 0.332
    if clip in ("bicep_curl", "hammer_curl"):
        # Flex around the elbow in depth. A neutral grip keeps the plates stacked.
        hammer = clip == "hammer_curl"
        a = .87 + .46 * p
        elbow = (s * 26.4, -12.4 * sin(a), 34.9 - 12.4 * cos(a))
        b = (-.27 if hammer else -.7) + 1.25 * p
        wrist = (s * (29.6 - 1.55 * p) + 0.061, elbow[1] - 15.3 * cos(b), elbow[2] + 12.26 * sin(b) - 0.082 * s)
        roll = s * (1.35 - .13 * p if hammer else -.2 * (1 - p))
    elif clip == "dumbbell_shoulder_press":
        shoulder = (s * 19, -6, 37)
        wrist = (s * (38 + 4 * sin(pi * p)), -26, 46 + 34 * p)
        elbow = bend(shoulder, wrist, (s, -.8, -.5), 26)
        roll = s * .14
    else:
        # Rotate the entire character for front raises so forward reach is legible.
        front = clip == "front_raise"
        a = .80 + .84 * p
        offset = Vector((0, -sin(a), -cos(a)) if front else (s * sin(a), 0, -cos(a)))
        shoulder = (s * (21 if front else 18), -6, 36)
        elbow = Vector(shoulder) + offset * 15
        wrist = elbow + offset * 15 + Vector((s * 2, -4, 0))
        roll, yaw = (0, -.38) if front else (s * (1.41 * p), .22)
    grip = group(parent, layer="front") if clip in (
        "bicep_curl", "hammer_curl", "dumbbell_shoulder_press", "front_raise") else parent
    arm(parent, shoulder, elbow, wrist, roll + s * .15, forearm=grip)
    dumbbell = weight(grip, wrist, roll, yaw)
    if clip != "bicep_curl":
        dumbbell.scale = (.84, .84, .84)


def squat(parent, split, p):
    if split:
        platform(parent, 39, 19, 24)
    hips = group(parent, (0, 6 * p, -11 * p))
    torso(hips, (0, 0, 32))
    head = rabbit_head(hips, (-1, -4 * p, 71), 0)
    for s in (-1, 1):
        rear = split and s == 1
        hip = (s * 12, 6 * p, 26 - 11 * p)
        if split:
            ankle = (s * 14, 36 if rear else -22, 26.3 if rear else 7.3)
        else:
            ankle = (s * 23, -2, 7.3)
        knee = bend(hip, ankle, (s * .72, -1, -.25 if rear else .2), 19 if split else 12.6)
        link(parent, hip, knee, 9.9)
        link(parent, knee, Vector(ankle) + Vector((0, 0, 4)), 9)
        foot(parent, ankle)
        shoulder = (s * 17, 0, 36)
        if split:
            wrist = (s * 7, -24, 36)
            elbow = bend(shoulder, wrist, (s, 0, -1), 16)
        else:
            wrist = (s * 36, 13, 41)
            elbow = bend(shoulder, wrist, (s, 0, -1), 15.5)
        arm(hips, shoulder, elbow, wrist)
    if not split:
        weight(hips, (0, 13, 41), yaw=0, bar=True)
    return head


def bench(parent, p):
    platform(parent, 10, 24, 103)
    chest = group(parent, (0, -16, 41), spin(-pi / 2, "X"))
    torso(chest, (0, 0, 0))
    neck = group(parent, (0, 24, 51), spin(-.49) @ spin(-1.18, "X"))
    head = rabbit_head(neck, (0, 0, 0), -.1)
    front = group(parent, layer="front")
    bar_z = 88 - 24 * p
    for s in (-1, 1):
        hip = (s * 12, -26, 42)
        ankle = (s * 21, -50, 7.3)
        knee = bend(hip, ankle, (s * .3, -1, .1), 24)
        link(parent, hip, knee, 9.4)
        link(parent, knee, Vector(ankle) + Vector((0, 0, 4)), 8.7)
        foot(parent, ankle)
        shoulder = (s * 15, -10, 45)
        wrist = (s * 32, -20, bar_z)
        elbow = bend(shoulder, wrist, (s, -.3, -.3), 24)
        arm(front if s < 0 else parent, shoulder, elbow, wrist)
    weight(front, (0, -20, bar_z), yaw=0, bar=True)
    return head


def quiet(parent, rest, p):
    # The first part of the track is a small weight shift. A tap can take it
    # all the way to a raised paw or a seated, two-paw cheer.
    lift = (2.6 if rest else 1.1) * sin(pi * .85 * p)
    height = 15 if rest else 28
    sway = (-1.4 if rest else -3.1) * p
    torso(parent, (sway, 0, height + .5 * lift))
    head = rabbit_head(parent, (-1 + sway, 0, height + 39 + lift), 0)
    for s in (-1, 1):
        if rest:
            kick = p if s == 1 else p * .35
            link(parent, (s * 10, 0, 14), (s * 21, -12, 13 + 5 * kick), 9)
            foot(parent, (s * (22.2 + kick), -19, 13.7 + 6 * kick), -1.12 - .35 * kick)
            shoulder = (s * 15, -6, 22 + lift)
            wrist = (s * (7 + 14 * p), -26, 16 + 27 * p)
            elbow = bend(shoulder, wrist, (s, 0, -1), 15.5)
            arm(parent, shoulder, elbow, wrist, s * .5, group(parent, layer="front"))
        else:
            link(parent, (s * 11 + sway, 0, 22), (s * 17, 0, 12), 10.94)
            foot(parent, (s * 19, 0, 7.3))
            shoulder = (s * 16 + sway, -3, 35 + lift)
            if s < 0:
                arm(parent, shoulder, (-24 - 5 * p, -6, 26 + 4 * p),
                    (-25 - 3 * p, -10, 20 + 6 * p), -.15)
            else:
                # Lift from the shoulder, then wave at the elbow.
                a = .55 + 1.53 * min(1, p / .79)
                elbow = Vector(shoulder) + Vector((18 * sin(a), -9, -18 * cos(a)))
                dx, dz = 18 * sin(.954 * pi * p), 1 + 17 * p
                wrist = elbow + Vector((dx, -sqrt(22**2 - dx**2 - dz**2), dz))
                arm(parent, shoulder, elbow, wrist, .22 - 1.25 * p, group(parent, layer="front"))
    return head


def pose(clip, p):
    camera.data.ortho_scale = 132
    camera.location.z = 60.6
    if clip in ("idle", "rest"):
        return quiet(group(None), clip == "rest", p)
    elif clip == "bench_press":
        camera.data.ortho_scale = 196
        camera.location.z = 46
        return bench(group(None, (4, 0, 0), spin(.55, "X") @ spin(1.28, "Z")), p)
    elif clip in ("squat", "bulgarian_split_squat"):
        split = clip == "bulgarian_split_squat"
        camera.data.ortho_scale = 153 if split else 140
        return squat(group(None, (0, 0, 0), spin(-.92 if split else -.18, "Z")), split, p)
    else:
        front = clip == "front_raise"
        if clip == "lateral_raise":
            camera.data.ortho_scale = 136
        root = group(None, (10 if front else 0, 0, 0), spin(.115 if front else 0, "X") @ spin(-.75 if front else 0, "Z"))
        for s in (-1, 1):
            ankle = (s * 19.51 - 1.89, 0, 7.95 + .22 * s)
            link(root, (s * 13.42 - 2.1, -1.7, 21.23), (s * 16.47 - 2.31, -2, 12.1), 10.32)
            foot(root, ankle)
        torso(root, (-2.2, 0, 28.5))
        head = rabbit_head(root, (-3.69, 0, 67.18), 0)
        for s in (-1, 1):
            upper(root, s, clip, p)
        return head


def render_body(folder, clip, index):
    head = pose(clip, index / 24)
    bpy.context.view_layer.update()
    # Project the neck into the 120 pt portrait, including the bench camera.
    m = head.matrix_world
    scale = 120 / camera.data.ortho_scale
    x, _, z = m.translation
    joint = [60 + x * scale, 60 + (camera.location.z - z) * scale, scale,
             atan2(m[0][2], m[2][2]), atan2(m[1][0], m[1][1])]
    parts = {}
    for obj in scene.objects:
        if obj.type == "MESH":
            node = obj
            while node.parent and "part" not in node:
                node = node.parent
            parts[obj] = node.get("part", "back")
    for layer in ("back", "front"):
        if layer not in parts.values():
            continue
        # Let the other parts keep casting shadows on this layer.
        for obj, part in parts.items():
            obj.visible_camera = part == layer
            # A forearm links through the elbow. Exclude the hidden upper arm
            # from its lighting so the intersection cannot leave a black seam.
            obj.visible_shadow = layer == "back" or part == "front"
            obj.visible_diffuse = layer == "back" or part == "front"
        scene.render.filepath = str(folder / f"{clip}-{index}-{layer}.png")
        bpy.ops.render.render(write_still=True)
    (folder / f"{clip}-{index}.json").write_text(json.dumps([round(n, 4) for n in joint]))


def render(folder, size, requests):
    for request in requests:
        clip, index = request.split(":")
        index = int(index)
        scene.render.resolution_x = scene.render.resolution_y = size
        if clip == "head":
            scene.render.resolution_x = round(size * 84 / 144)
            portrait((index - 21) * .04)
        elif clip == "still":
            head = pose("idle", 0)
            fallback_face(head)
            for s, base in [(-1, (-7.53, 3, 18.34)), (1, (15.195, 3, 20.09))]:
                ear(head, s, base)
        else:
            render_body(folder, clip, index)
        if clip in ("head", "still"):
            scene.render.filepath = str(folder / f"{clip}-{index}.png")
            bpy.ops.render.render(write_still=True)
        for obj in list(scene.objects):
            if obj.type in ("MESH", "EMPTY"):
                bpy.data.objects.remove(obj, do_unlink=True)
        for mesh in list(bpy.data.meshes):
            if not mesh.users:
                bpy.data.meshes.remove(mesh)


args = sys.argv[sys.argv.index("--") + 1:]
render(Path(args[0]), int(args[1]), args[2:])
