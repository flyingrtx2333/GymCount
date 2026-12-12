"""Offline 3D pose renderer for GymCount. Invoked by preview.py.

Coordinates are X right, Y away from the viewer, Z up. The floor stays at Z=0.
This reference model has separate plates for the body, head, and hair.
"""

import json
import sys
from math import cos, pi, sin, sqrt
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.engine = "CYCLES"
scene.cycles.samples = 10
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


light((111, -148, 179), 111, 237000, (1, 0.97, 0.96))
light((-104, 16, 68), 105, 61500, (1, 0.635, 0.321))
light((-70, 75, 165), 110, 175000, (1, 0.83, 0.60))
light((0, -121, 132), 94, 29800, (1, 0.98, 0.96))
light((14, -171, -35), 160, 86000, (1, 0.96, 0.915))
light((93, -42, 15), 82, 11720, (0.995, 0.976, 0.97))


def material(name, color, roughness=0.5, glow=0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    inputs = mat.node_tree.nodes["Principled BSDF"].inputs
    inputs["Base Color"].default_value = (*color, 1)
    if name == "Rubber":
        inputs["Specular IOR Level"].default_value = 0.318
    inputs["Roughness"].default_value = roughness
    if glow:
        inputs["Emission Color"].default_value = (*color, 1)
        inputs["Emission Strength"].default_value = glow
    return mat


skin = material("Honey", (0.92, 0.485, 0.287), 0.61, 0.05)
cheek = material("Peach", (0.945, 0.27, 0.17), 0.64, 0.035)
hair = material("Chestnut", (0.094, 0.023, 0.014), 0.445)
fringe = material("Auburn", (0.157, 0.048, 0.022), 0.49)
shine = material("Caramel", (0.33, 0.108, 0.043), 0.45)
cream = material("Warm white", (0.891, 0.808, 0.66), 0.56, 0.056)
orange = material("Tangerine", (0.975, 0.134, 0.017), 0.58, 0.06)
lemon = material("Apricot", (1, 0.438, 0.043), 0.63, 0.20)
ink = material("Ink", (0.016, 0.022, 0.039), 0.62)
indigo = material("Slate", (0.038, 0.053, 0.086), 0.57)
mesh = material("Mesh", (0.105, 0.137, 0.196), 0.61)
rim = material("Edge", (0.081, 0.087, 0.111), 0.45)
rubber = material("Rubber", (0.021, 0.021, 0.030), 0.41)
metal = material("Steel", (0.41, 0.41, 0.46), 0.29)
bench_pad = material("Bench", (0.096, 0.107, 0.124))
HEAD_SCALE = 0.51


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


def surface(parent, position, mat, sampler, rotation=None, rows=22, cols=36):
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


def oval(parent, center, radii, mat=cream, rotation=None, exponent=1, taper=0):
    def shape(t, angle):
        lat = (t - 0.5) * pi
        z = power(sin(lat), exponent)
        r = power(cos(lat), exponent) * (1 - taper * z)
        return (
            radii[0] * r * power(cos(angle), exponent),
            radii[1] * r * power(sin(angle), exponent),
            radii[2] * z,
        )

    return surface(parent, center, mat, shape, rotation)


def disc(parent, x, length, radius, mat, bevel):
    bpy.ops.mesh.primitive_cylinder_add(vertices=48, radius=radius, depth=length)
    obj = mount(bpy.context.object, parent, (x, 0, 0), spin(pi / 2))
    obj.data.materials.append(mat)
    modifier = obj.modifiers.new("Edge", "BEVEL")
    modifier.width, modifier.segments = bevel, 5
    for f in obj.data.polygons:
        f.use_smooth = len(f.vertices) == 4


def sweep(parent, controls, width, depth, mat, along=(0, -1, 0), exponent=0.55):
    # Tapered locks. Form a ribbon around a cubic centreline in 3D.
    a, b, c, d = map(Vector, controls)

    def shape(t, angle):
        u = 1 - t
        middle = a * u**3 + b * (3 * u * u * t) + c * (3 * u * t * t) + d * t**3
        direction = ((b - a) * u**2 + (c - b) * (2 * u * t) + (d - c) * t**2).normalized()
        side = direction.cross(Vector(along)).normalized()
        normal = side.cross(direction)
        radius = sin(t * pi) ** exponent * (1.29 - 0.74 * t)
        return middle + radius * (side * width * cos(angle) + normal * depth * sin(angle))

    surface(parent, (0, 0, 0), mat, shape, rows=30, cols=18)


def bun(parent):
    oval(parent, (0, 1, 3), (13.8, 12.8, 12.1), hair, spin(0.31))
    oval(parent, (0, -1, -5.6), (12.1, 11.6, 4.5), orange, spin(-0.14))
    oval(parent, (-2, -0.7, 5), (11.8, 12.7, 10.3), fringe, spin(0.67))
    sweep(parent, [(-11, -2, 8), (-8, -14, 11), (11, -13, 5), (14, 1, 1)], 4.4, 3.7, hair)
    sweep(parent, [(5, -5, 1), (13, -6, 3), (14, 0, 11), (20, 1, 9)], 3.1, 2.7, fringe)


def face(head):
    oval(head, (0, -2, -1.1), (26.8, 23.45, 25.1), skin, exponent=0.94, taper=-0.047)
    oval(head, (0, 5.2, 3.4), (30.9, 25.7, 30.2), hair, exponent=0.925, taper=-0.045)

    # A rounded hairline, high at the forehead and low at the temples.
    def crown(t, a):
        front = max(0, -sin(a))
        start = -0.73 + 0.96 * front**0.42
        phi = start + (pi / 2 - start) * t
        return (31.1 * cos(a) * cos(phi), 2.25 + 28.7 * sin(a) * cos(phi), 3.05 + 31.45 * sin(phi))

    surface(head, (0, 0, 0), hair, crown, rows=37, cols=64)
    for s in (-1, 1):
        oval(head, (s * 26.2, -1.7, -5), (4.58, 4.08, 6.05), skin)
        oval(head, (s * 28.45, -5, -9.3), (1.8, 1.8, 1.8), lemon)
        sweep(
            head,
            [(s * 18, -14, 22), (s * 27, -14, 12), (s * 28, -10, 1), (s * 23, -14, -11.5)],
            5.4,
            5.1,
            hair,
        )
    # A broad side-swept fringe, the rounded ends of a short bob and two pins.
    sweep(head, [(13, -10, 28), (3, -22, 29), (-15, -29, 9), (-29, -11, 1)], 9.1, 5.9, fringe)
    sweep(head, [(13, -14, 26), (8, -25, 20), (8, -27, 9.5), (-6, -26, 7.7)], 6.4, 4.9, fringe)
    sweep(head, [(8, -9, 28), (22, -16, 24), (16, -26, 13), (27, -14, 1)], 7.7, 6.3, hair)
    sweep(head, [(5, -19, 27), (-5, -23, 26), (-15, -24.5, 20), (-23, -19, 12)], 2.1, 1.45, shine)
    for i in range(2):
        oval(
            head,
            (-20.8 - i * 1.5, -22.1 + 1.9 * i, 13.5 - i * 4.9),
            (6.5 - i, 1.54, 1.58),
            (orange, lemon)[i],
            spin(0.52) @ spin(-0.38, "Z"),
            0.76,
        )
    oval(head, (0, -24.05, -9.8), (1.68, 1.24, 1.07), skin)


def expression(head):
    # In-app eyes and mouth are drawn independently. This is the still fallback.
    for s in (-1, 1):
        oval(head, (s * 11.3, -23.35, -4), (4.4, 2.02, 5.82), hair)
        oval(head, (s * 11.3 - 0.6, -25.24, -2.12), (1.5, 0.49, 1.58), cream)
        oval(head, (s * 16, -21.2, -10), (3.1, 0.42, 1.5), cheek, spin(0.58 * s, "Z"))
        oval(head, (s * 11.4, -23.1, 4.5), (4.28, 1.08, 1.1), hair, spin(0.04 * s))
    sweep(
        head,
        [(-5, -22.8, -13), (-2.9, -22.8, -17), (3.6, -22.8, -17), (5.15, -22.8, -13)],
        1.48,
        1.16,
        hair,
    )


def portrait(yaw):
    # A 3D view of the head and an independently pivoting hair bun.
    camera.data.ortho_scale = 136
    camera.location.z = 28
    face(group(None, (0, 0, 56), spin(yaw, "Z")))
    bun(group(None, (0, 0, -12), spin(yaw, "Z")))


def limb(parent, a, b, widths, mat, flatten=1):
    # Interpolate the silhouette at even stations along a bone.
    start, end = Vector(a), Vector(b)
    delta = end - start

    def shape(t, angle):
        u = t * (len(widths) - 1)
        i = min(len(widths) - 2, int(u))
        r = widths[i] + (widths[i + 1] - widths[i]) * (u - i)
        return r * cos(angle), flatten * r * sin(angle), t * delta.length

    surface(
        parent, start, mat, shape, delta.to_track_quat("Z", "Y"), rows=(len(widths) - 1) * 2, cols=24
    )


def stripe(parent, a, b, t, r, length, mat):
    delta = Vector(b) - Vector(a)
    center = Vector(a) + delta * t
    oval(parent, center, (r, r, length / 2), mat, delta.to_track_quat("Z", "Y"), 0.44)


def weight(parent, center, axis, bar=False, far_parent=None):
    grip = group(parent, center, Vector(axis).to_track_quat("X", "Z"))
    offset = 42 if bar else 7.6
    thick = 6.4 if bar else 4.6
    radius = 9.34 if bar else 5.12
    if far_parent is None:
        disc(grip, 0, offset * 2 + thick, 1.58, metal, 0.39)
    for s in (-1, 1):
        if far_parent is not None:
            # Keep the far plate and bar behind the lifter's head in the bench view.
            if s > 0:
                grip = group(far_parent, center, Vector(axis).to_track_quat("X", "Z"))
            disc(grip, s * offset / 2, offset + 0.12, 1.58, metal, 0.39)
        disc(grip, s * offset, thick, radius, rubber, 1.06)
        disc(grip, s * (offset + thick * 0.49), 0.92, radius * 0.74, rim, 0.37)
        disc(grip, s * (offset + thick * 0.49 + 0.56), 0.87, radius * 0.46, orange, 0.29)
        disc(grip, s * (offset + thick * 0.49 + 0.9), 0.55, radius * 0.19, metal, 0.15)


def bend(a, b, pole, length):
    """Two equal bones. The pole selects the side of the joint's bend."""
    segment = Vector(b) - Vector(a)
    axis = segment.normalized()
    tangent = Vector(pole) - axis * Vector(pole).dot(axis)
    assert segment.length <= length * 2, (a, b, length)
    return (
        Vector(a) + 0.5 * segment + tangent.normalized() * sqrt(length**2 - segment.length_squared / 4)
    )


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


def torso(parent):
    # Fitted two-tone track top. Waist and shoulder lines stay readable in profile.
    oval(parent, (0, 0, 0.4), (10.35, 7.5, 7), indigo, exponent=0.82)
    limb(
        parent,
        (0, 0, 1),
        (0, 0, 26.9),
        [8.7, 9, 8.3, 8.15, 8.8, 10, 11.85, 12.15, 11.8, 8, 0.25],
        orange,
        0.70,
    )
    oval(parent, (0, 0, 3.9), (10.24, 7.64, 3.4), ink, exponent=0.51)
    oval(parent, (0, 0, 7.37), (9.26, 6.81, 1.17), cream, exponent=0.48)
    oval(parent, (0, 0, 24), (12.53, 7.14, 4.32), orange, exponent=0.82)
    oval(parent, (0, -0.36, 29.5), (4.14, 4.04, 7.3), skin)
    oval(parent, (0, -0.54, 27.31), (6.39, 5.75, 2.35), cream, exponent=0.73)
    for s in (-1, 1):
        sweep(
            parent,
            [(s * 12, -1, 24.9), (s * 11, -4, 22), (s * 8.4, -5.6, 18), (s * 7.6, -2.25, 8)],
            1.48,
            1.08,
            cream,
        )
    oval(parent, (4.72, -7.69, 18.7), (2.1, 0.46, 1.04), lemon, spin(-0.51))


def head_at(chest, yaw, reclined=False):
    # World-space neck joint. Nodding, gaze and the bun use local coordinates.
    bpy.context.view_layer.update()
    throat = chest.matrix_world @ Vector((0, -0.63, 30))
    axis = chest.matrix_world.to_3x3() @ Vector((0, 0, 1)) if reclined else Vector((0, 0, 1))
    center = throat + 13.43 * axis
    roll = -1.36 if reclined else 0
    if reclined:
        center.z += 4.0
    head = group(None, center, spin(roll) @ spin(yaw, "Z"), layer="head")
    head.scale = (HEAD_SCALE,) * 3
    head["roll"], head["yaw"] = roll, yaw
    return head


def sneaker(parent, ankle, s, pitch=0):
    shoe = group(parent, ankle, spin(0.17 * s, "Z") @ spin(pitch, "X"))
    oval(shoe, (0, -3.2, -3.56), (5.49, 10.86, 2.0), cream, exponent=0.62)
    oval(shoe, (0, -3.25, -4.88), (5.1, 10.24, 0.67), orange, exponent=0.58)
    oval(shoe, (0, -3.27, -1.52), (5.26, 10.12, 2.96), orange, exponent=0.8)
    oval(shoe, (0, -1.29, 0.18), (4.98, 6.96, 3.74), cream, spin(0.16, "X"), 0.85)
    oval(shoe, (0, -10.24, -1.97), (4.65, 3.84, 2.19), cream, exponent=0.82)
    oval(shoe, (s * 4.82, -3.1, -0.12), (0.55, 4.4, 1.07), orange, spin(-0.37, "X"))


def leg(parent, hip, knee, ankle, s, foot_pitch=0):
    oval(parent, hip, (5.86, 6.67, 6.2), indigo)
    limb(parent, hip, knee, [5.71, 5.96, 5.86, 5.36, 4.86, 4.5, 4.17, 3.92], indigo, 1.06)
    oval(parent, knee, (3.96, 4.22, 4.1), ink)
    limb(parent, knee, ankle, [3.64, 3.95, 4.16, 3.97, 3.53, 3.09, 2.63, 2.46], indigo, 1.05)
    stripe(parent, knee, ankle, 0.715, 3.31, 6.96, cream)
    stripe(parent, knee, ankle, 0.59, 3.47, 1.53, orange)
    stripe(parent, hip, knee, 0.831, 4.37, 1.73, mesh)
    sneaker(parent, ankle, s, foot_pitch)


def arm(parent, shoulder, elbow, hand, front=None, wave=False):
    oval(parent, shoulder, (4.48, 4.59, 4.63), cream)
    limb(parent, shoulder, elbow, [4.18, 4.22, 3.87, 3.62, 3.28, 3.08, 2.81], skin)
    stripe(parent, shoulder, elbow, 0.132, 4.62, 6.05, cream)
    stripe(parent, shoulder, elbow, 0.306, 4.33, 1.54, orange)
    oval(parent, elbow, (3.01, 3.1, 3.18), skin)
    fg = front or parent
    limb(fg, elbow, hand, [2.87, 3.24, 3.18, 2.88, 2.43, 2.28, 2.25], skin)
    stripe(fg, elbow, hand, 0.715, 2.99, 3.14, ink)
    stripe(fg, elbow, hand, 0.637, 3.12, 1.08, orange)
    if wave:
        direction = (Vector(hand) - Vector(elbow)).normalized()
        across = direction.cross(Vector((0, -1, 0))).normalized()
        rotation = Matrix([across, direction.cross(across), direction]).transposed()
        palm = group(fg, hand, rotation)
        oval(palm, (0, 0, 0), (3.52, 2.37, 4.34), skin)
        for i in range(4):
            oval(
                palm,
                ((i - 1.5) * 1.93, 0, 3.5),
                (1, 1.31, 3.31 - 0.62 * abs(i - 1.3)),
                skin,
                spin((i - 1.5) * 0.168),
            )
        oval(palm, (-3.51, -0.38, 0.72), (1.52, 1.58, 3.36), skin, spin(-0.78))
    else:
        oval(fg, hand, (3.82, 4.21, 4.07), skin, exponent=0.81)


def standing_legs(parent, hip_x=0, spread=14.5):
    for s in (-1, 1):
        hip = (s * 6 + hip_x, 0, 51.3)
        ankle = (s * spread, 0, 5.75)
        knee = bend(hip, ankle, (s * 0.36, -1, 0), 23.42)
        leg(parent, hip, knee, ankle, s)


def lift(root, clip, p):
    chest = group(root, (0, 0, 51.3))
    torso(chest)
    standing_legs(root)
    near = group(root, layer="front")
    for s in (-1, 1):
        shoulder = Vector((s * 12.37, 0, 75.65))
        if clip in ("bicep_curl", "hammer_curl"):
            # Fixed upper arm. Flex the forearm in depth and let the three-
            # quarter view reveal the entire arc from extension to the top.
            t = 0.105 + 2.15 * p
            elbow = shoulder + Vector((s * 4.4, -1.18, -16.33))
            hand = elbow + Vector((s * 2.5, -17.35 * sin(t), -17.35 * cos(t)))
            axis = (
                (0.15 * s, -cos(t), sin(t))
                if clip == "hammer_curl"
                else (1, 0.286 if s < 0 else 0.08, 0)
            )
        elif clip == "dumbbell_shoulder_press":
            hand = (s * (30 - 8.15 * p), -4.4 + 2 * p, 84 + 22.9 * p)
            elbow = bend(shoulder, hand, (s, 0, -0.85), 16.6)
            axis = (1, 0.27 * s, 0.04 * s)
        else:
            front = clip == "front_raise"
            t = 0.17 + 1.41 * p
            along = Vector((s * 0.22, -0.975, 0) if front else (s * 0.986, -0.166, 0))
            down = Vector((0, 0, -1))
            elbow = shoulder + (along * sin(t) + down * cos(t)) * 16.44
            theta = t + 0.16 if front else t - 0.125
            hand = elbow + (along * sin(theta) + down * cos(theta)) * 16.41
            axis = (0.88, 0.4, 0) if front else (0.27 * s, -1, 0.06)
        layer = near if (s < 0 or clip not in ("bicep_curl", "front_raise")) else root
        arm(root, shoulder, elbow, hand, layer)
        weight(layer, hand, axis)
    return head_at(
        chest, {"bicep_curl": 0.395, "front_raise": 0.431, "hammer_curl": -0.23}.get(clip, 0.0)
    )


def squat(root, split, p):
    if split:
        platform(root, 33.5, 17.15, 19)
    hip_z = (48.1 if split else 51.14) - (21.5 if split else 24.6) * p
    back = (1.6 - 6.1 * p) if split else 13.36 * p
    lean = (0.084 + 0.215 * p) if split else (0.04 + 0.428 * p)
    chest = group(root, (0, back, hip_z), spin(lean, "X"))
    torso(chest)
    for s in (-1, 1):
        rear = split and s == 1
        hip = (s * 5.9, back, hip_z)
        ankle = (
            (s * 9.2, 29.8 if rear else -17.5, 24.6 if rear else 5.75) if split else (s * 16.14, 0, 5.75)
        )
        knee = bend(hip, ankle, (s * 0.31, -1, -1 if rear else 0), 23.42)
        leg(root, hip, knee, ankle, s, -1.08 if rear else 0)
        shoulder = (s * 12.37, 0, 24.35)
        hand = (s * 3.0, -17.8, 22) if split else (s * 24.5, 4, 26.4)
        elbow = bend(shoulder, hand, (s * 0.72, 0.41, -1), 16.4)
        arm(chest, shoulder, elbow, hand)
    if not split:
        weight(chest, (0, 4, 26.4), (1, 0, 0), bar=True)
    return head_at(chest, 0.416)


def bench(root, p):
    platform(root, 4, 26.3, 76)
    chest = group(root, (0, -8, 34.1), spin(-pi / 2, "X"))
    torso(chest)
    front = group(root, layer="front")
    bar_z = 65.26 - 19 * p
    bar_y = 15.9 - 7.24 * p
    for s in (-1, 1):
        hip, ankle = (s * 6, -8, 34.1), (s * 12.2, -39.7, 5.75)
        knee = bend(hip, ankle, (s * 0.35, -1, 0.5), 23.42)
        leg(root, hip, knee, ankle, s)
        shoulder, hand = (s * 12.37, 16.35, 34.1), (s * 22.5, bar_y, bar_z)
        elbow = bend(shoulder, hand, (s, -0.44, -1.15), 16.45)
        arm(front if s < 0 else root, shoulder, elbow, hand)
    weight(front, (0, bar_y, bar_z), (1, 0, 0), bar=True, far_parent=root)
    return head_at(chest, 0.13, True)


def quiet(root, rest, p):
    shift = (-1.43 if rest else -1.87) * p
    if rest:
        platform(root, 1, 22.9, 22.7)
        for s in (-1, 1):
            hip = (s * 6, 0, 29)
            ankle = (s * 12, -24 - p * (8 if s > 0 else 3), 5.75 + p * (1.9 if s > 0 else 0.5))
            knee = bend(hip, ankle, (s * 0.3, -1, 0.75), 23.42)
            leg(root, hip, knee, ankle, s)
    else:
        standing_legs(root, shift)
    chest = group(root, (shift, 0, 29 if rest else 51.3), spin(0.178 * (1 - p) if rest else 0, "X"))
    torso(chest)
    front = group(chest, layer="front")
    for s in (-1, 1):
        shoulder = Vector((s * 12.37, 0, 24.35))
        if rest:
            hand = (s * (10.2 + 8 * p), -19 + 7 * p, 3.44 + 23.4 * p)
            elbow = bend(shoulder, hand, (s, 0.64, -0.89), 16.44)
            arm(chest, shoulder, elbow, hand, front)
        elif s < 0:
            hand = (-10.3, -4.14, 3.86)
            elbow = bend(shoulder, hand, (-1, 0.13, -0.4), 16.44)
            arm(chest, shoulder, elbow, hand)
        else:
            a = 0.212 + 1.54 * sin(p * pi / 2)
            b = 0.25 + 2.38 * sin(p * pi * 0.48) - 0.64 * sin(p * pi * 1.52)
            elbow = shoulder + Vector((15.7 * sin(a), -4.2, -15.7 * cos(a)))
            hand = elbow + Vector((15.6 * sin(b), -4.65, -15.6 * cos(b)))
            arm(chest, shoulder, elbow, hand, front, True)
    return head_at(chest, -0.144 if rest else 0)


def abdominal(root, twist, p):
    # Keep the pelvis and both feet planted for the crunch. Only the
    # shoulders and chest turn in the V-sit, with the knees held together.
    hip_z = 8.1
    turn = (p - 0.61) * 1.90 if twist else 0
    lean = -0.73 if twist else -1.41 + 0.55 * p
    chest = group(root, (0, 0, hip_z), spin(lean, "X") @ spin(turn, "Z"))
    torso(chest)
    for s in (-1, 1):
        hip = (s * 6, 0, hip_z)
        ankle = (s * 5.8, -41, 14.6) if twist else (s * 8.9, -29.5, 5.75)
        knee = bend(hip, ankle, (s * 0.045, 0, 1), 23.42)
        leg(root, hip, knee, ankle, s, -0.76 if twist else 0)
        shoulder = (s * 12.37, 0, 24.35)
        if twist:
            hand = (s * 2.86, -25, 7.8)
            elbow = bend(shoulder, hand, (s, 0, -0.88), 16.4)
        else:
            hand = (s * 15.8, 3.85, 41.2)
            elbow = bend(shoulder, hand, (s, -0.50, 0), 16.4)
        # The near forearm passes in front of the head on the way up.
        front = group(chest, layer="front") if not twist and s < 0 else None
        arm(chest, shoulder, elbow, hand, front)

    # Bring the chin toward the chest as the upper back leaves the floor.
    bpy.context.view_layer.update()
    throat = chest.matrix_world @ Vector((0, -0.63, 30))
    angle = -0.22 if twist else lean + 0.37
    axis = root.matrix_world.to_3x3() @ spin(angle, "X") @ Vector((0, 0, 1))
    center = throat + 13.43 * axis
    roll = -0.12 if twist else angle
    yaw = 0.08 + 0.5 * turn if twist else 0.29
    head = group(None, center, spin(roll) @ spin(yaw, "Z"), layer="head")
    head.scale = (HEAD_SCALE,) * 3
    head["roll"], head["yaw"] = roll, yaw
    return head


def pose(clip, p):
    camera.data.ortho_scale = 129
    camera.location.z = 61.48
    if clip == "rest":
        camera.data.ortho_scale = 110
        camera.location.z = 50.2
        return quiet(group(None, (3, 0, 0), spin(-0.54, "Z")), True, p)
    if clip == "idle":
        return quiet(group(None, (-5, 0, 0)), False, p)
    if clip in ("crunch", "russian_twist"):
        twist = clip == "russian_twist"
        camera.data.ortho_scale = 108 if twist else 124
        camera.location.z = 32 if twist else 23.5
        root = group(None, (0 if twist else 6, 0, 0), spin(0.14, "X") @ spin(0.77 if twist else 1.04, "Z"))
        return abdominal(root, twist, p)
    if clip == "bench_press":
        camera.data.ortho_scale = 126
        camera.location.z = 39.86
        return bench(group(None, (1, 0, 0), spin(0.302, "X") @ spin(2.12, "Z")), p)
    if clip in ("squat", "bulgarian_split_squat"):
        split = clip == "bulgarian_split_squat"
        return squat(group(None, (1, 0, 0), spin(1.12 if split else 0.835, "Z")), split, p)
    yaw = {"bicep_curl": 1.132, "hammer_curl": -0.51, "front_raise": 1.284}.get(clip, 0)
    x = {"bicep_curl": -5, "hammer_curl": 2, "front_raise": -10}.get(clip, 0)
    return lift(group(None, (x, 0, 0), spin(yaw, "Z")), clip, p)


def render_body(folder, clip, index):
    head = pose(clip, index / 24)
    # The shared head is drawn separately. Only its shadow belongs on the body.
    oval(head, (0, 0, 0), (27.5, 23.7, 26.2), skin)
    bpy.context.view_layer.update()
    # Project the neck into the 120 pt portrait, including the bench camera.
    m = head.matrix_world
    scale = 120 / camera.data.ortho_scale
    x, _, z = m.translation
    joint = [
        60 + x * scale,
        60 + (camera.location.z - z) * scale,
        scale * HEAD_SCALE,
        head["roll"],
        head["yaw"],
    ]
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
        preview = clip == "still" or clip.startswith("+")
        scene.render.resolution_x = scene.render.resolution_y = size
        if clip == "head":
            scene.render.resolution_x = round(size * 84 / 136)
            portrait((index - 21) * 0.04)
        elif preview:
            # Prefix a clip with + to inspect a complete pose, e.g. +squat:12.
            head = pose("idle" if clip == "still" else clip[1:], index / 24)
            face(head)
            bun(group(head, (4, 9, 35)))
            expression(head)
        else:
            render_body(folder, clip, index)
        if preview or clip == "head":
            scene.render.filepath = str(folder / f"{clip}-{index}.png")
            bpy.ops.render.render(write_still=True)
        for obj in list(scene.objects):
            if obj.type in ("MESH", "EMPTY"):
                bpy.data.objects.remove(obj, do_unlink=True)
        for mesh in list(bpy.data.meshes):
            if not mesh.users:
                bpy.data.meshes.remove(mesh)


args = sys.argv[sys.argv.index("--") + 1 :]
render(Path(args[0]), int(args[1]), args[2:])
