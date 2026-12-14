"""Run in Blender 4.5 with Xinglan.blend. See README.md for the mobile layout."""
from math import copysign
from pathlib import Path
import struct

import bpy
from mathutils import Vector

root = Path(__file__).resolve().parents[3]
target = root / 'GymCount iOS/TrainingArtwork.xcassets/StarCompanion-model.dataset/Xinglan.bin'
textures = [bpy.data.images['Xinglan-' + name + '.png'].packed_file.data
            for name in ['face', 'art-direction', 'turnaround']]
vertices = {}
indices = []
scene = bpy.context.scene
scene.frame_set(1)
materials = {'Complexion': 10, 'Portrait': 11, 'Fringe': 12, 'Lids': 13, 'Ink': 14,
             'Satin': 11, 'Jewelry': 11, 'Mantle': 15, 'Ivory': 15, 'Atlantic': 15,
             'Gold': 16, 'Sleeve': 18}
bones = ['head', 'bob', 'bun', 'jacket', 'neck', 'lumbar', 'leftClavicle', 'rightClavicle',
         'leftArm', 'rightArm']


def byte(x):
    return round(max(0, min(1, x)) * 255)


def srgb(x):
    return byte(x*12.92 if x <= .0031308 else 1.055 * x**(1/2.4) - .055)


def bind(p, group, name):
    """Convert from illustration coordinates to the shared skeleton's local rest spaces."""
    x, y, d = p.x*560, 990-p.z*560, -p.y*560
    if group == '05' or name.startswith('Neck'):
        if name.startswith(('Puffed silk', 'Gilded cuff')):
            # Undo the illustrated arm abduction. The shoulder pivots at 16.7,37.
            side = copysign(1, x)
            u, v = abs(x)-69, y-219
            pos = (side*(u*.86-v*.51)*.241, -(u*.51+v*.86)*.216, d*.239)
            return pos, 'leftArm' if x < 0 else 'rightArm', 'jacket', 0
        width = .26 + .051*max(0, min(1, (y-246)/94))
        pos = (x*width, (406-y)*.198, d*.215)
        if y <= 197:
            return pos, 'jacket', 'neck', (197-y)/30
        if y < 243:
            return pos, 'jacket', 'leftClavicle' if x < 0 else 'rightClavicle', min((243-y)/38, (abs(x)-28)/36)
        return pos, 'jacket', 'lumbar', (y-268)/70
    pos = (x*.233, (165-y)*.233, d*.222-1.52)
    if group == '03':
        return (pos[0], pos[1]-37.61, pos[2]-.69), 'bun', 'head', 0
    if group == '02' and name.startswith(('Loose', 'Long', 'Side wave', 'Taper', 'Swept tendril')):
        return pos, 'head', 'bob', (y-110)/60
    return pos, 'head', 'head', 0


def encode(obj):
    group = obj.users_collection[0].name[:2]
    if obj.name.startswith('Upper arm'):
        return  # use the continuous skin across the elbows and articulated wrists
    src = obj.data
    mat = src.materials[0]
    kind = materials.get(mat.name, 17)
    rgb = tuple(srgb(x) for x in mat.diffuse_color[:3])
    close = src.shape_keys.key_blocks['Close'] if src.shape_keys else None
    if not close and len(src.vertices) > 160:
        mod = obj.modifiers.new('Mobile', 'DECIMATE')
        mod.ratio = .42 if kind == 10 else .48
        mod.use_collapse_triangulate = True
        # The mobile pass shades both sides. Avoid a second shell for each lock.
        for m in obj.modifiers:
            if m.type == 'SOLIDIFY':
                m.show_viewport = False
        src = obj.evaluated_get(bpy.context.evaluated_depsgraph_get()).data
    layer = src.uv_layers.active
    mask = src.color_attributes.get('Temple') or src.color_attributes.get('SoftEdge')
    normals = src.corner_normals
    packed = []
    for i, corner in enumerate(src.loops):
        j = corner.vertex_index
        p = src.vertices[j].co
        pos, joint, secondary, weight = bind(p, group, obj.name)
        uv = layer.data[i].uv if layer else (0, 0)
        n = normals[i].vector
        normal = Vector((n.x, n.z, -n.y))
        if joint.endswith('Arm'):
            side = copysign(1, p.x)
            normal = Vector((n.x*.86+side*n.z*.51, n.z*.86-side*n.x*.51, -n.y))
        if normal.length_squared < 1e-8:
            normal = Vector((0, 0, 1))
        target_pos = bind(close.data[j].co, group, obj.name)[0] if close else pos
        data = struct.pack('<3h3bB2H3h4B4B',
                           *(round(k*512) for k in pos),
                           *(round(k*127) for k in normal.normalized()), kind,
                           *(round(max(0,min(1,k))*65535) for k in (uv[0], 1-uv[1])),
                           *(round((q-p)*2048) for p,q in zip(pos,target_pos)),
                           *rgb, byte(mask.data[j].color[0]) if mask else 255,
                           bones.index(joint), bones.index(secondary), byte(weight), 0)
        packed.append(vertices.setdefault(data, len(vertices)))
    for tri in src.loop_triangles:
        ids = [packed[i] for i in tri.loops]
        if len(set(ids)) == 3:
            indices.extend(ids)


for obj in sorted(scene.objects, key=lambda o: o.name):
    if obj.type == 'MESH':
        encode(obj)
assert len(vertices) < 65536
with target.open('wb') as f:
    f.write(struct.pack('<4s5I', b'XLS1', len(vertices), len(indices), *map(len,textures)))
    f.writelines(vertices.keys())
    f.write(struct.pack('<%dH' % len(indices), *indices))
    f.writelines(textures)
print('Xinglan', len(vertices), 'vertices', len(indices)//3, 'triangles', target.stat().st_size, 'bytes')
