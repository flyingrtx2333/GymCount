#!/usr/bin/env python3
"""Build the offline anatomical atlas from Écorché's ecorche.glb and BodyParts3D's FJ2810.obj.

Usage: build-muscle-model.py ecorche.glb FJ2810.obj MuscleAnatomy.usdc
Requires numpy, scipy, trimesh, fast-simplification and Apple's usdcat.
Pinned sources and artwork credits are in MuscleAnatomy-LICENSE.txt.
"""
import argparse
from collections import defaultdict
import hashlib
import json
from pathlib import Path
import re
import struct
import subprocess
import tempfile

import numpy as np
from scipy.spatial import cKDTree
import trimesh


GROUPS = {
    "Pectoralis": ["clavicular part of pectoralis major", "sternocostal part of pectoralis major",
                   "abdominal part of pectoralis major"],
    "Abdominals": ["rectus abdominis", "external oblique"],
    "FrontDeltoid": ["clavicular part of deltoid"],
    "LateralDeltoid": ["acromial part of deltoid"],
    "RearDeltoid": ["spinal part of deltoid"],
    "Biceps": ["long head of biceps brachii", "short head of biceps brachii"],
    "Brachialis": ["brachialis"],
    "Brachioradialis": ["brachioradialis"],
    "Triceps": ["long head of triceps brachii", "lateral head of triceps brachii",
                "medial head of triceps brachii"],
    "Latissimus": ["latissimus dorsi"],
    "MiddleTrapezius": ["transverse part of trapezius"],
    "Rhomboids": ["rhomboid major", "rhomboid minor"],
    "Erectors": ["iliocostalis lumborum", "iliocostalis thoracis", "longissimus thoracis", "spinalis thoracis"],
    "Quadriceps": ["rectus femoris", "vastus lateralis", "vastus medialis", "vastus intermedius"],
    "Gluteus": ["gluteus maximus"],
    "Hamstrings": ["long head of biceps femoris", "short head of biceps femoris", "semitendinosus", "semimembranosus"],
}
REGION_BY_NAME = {name: group for group, names in GROUPS.items() for name in names}
ATLAS_DIGEST = "9744d3dffced835961104447d23a781ad469588289ce322d84d000e0d498326c"
SKIN_DIGEST = "21406d8210a3e1e6127f1bcfb97d6ebdfa16cb831c1e04de1b04e0aa7efa1148"


def read_source(path, digest):
    data = path.read_bytes()
    if hashlib.sha256(data).hexdigest() != digest:
        raise ValueError(f"Unexpected source for {path.name}; see MuscleAnatomy-LICENSE.txt")
    return data


class Atlas:
    def __init__(self, data):
        size, = struct.unpack_from("<I", data, 12)
        self.gltf = json.loads(data[20:20 + size])
        self.buffer = memoryview(data)[28 + size:]

    def accessor(self, index):
        accessor = self.gltf["accessors"][index]
        view = self.gltf["bufferViews"][accessor["bufferView"]]
        dtype = np.dtype({5120: "i1", 5121: "u1", 5122: "<i2", 5123: "<u2", 5125: "<u4"}[accessor["componentType"]])
        width = {"SCALAR": 1, "VEC3": 3, "VEC4": 4}[accessor["type"]]
        return np.ndarray((accessor["count"], width), dtype, self.buffer,
                          view.get("byteOffset", 0) + accessor.get("byteOffset", 0),
                          (view.get("byteStride", width * dtype.itemsize), dtype.itemsize))


def reduce_surface(mesh, target):
    if len(mesh.faces) > target:
        mesh = mesh.simplify_quadric_decimation(face_count=target)
    mesh.remove_unreferenced_vertices()
    return mesh


def skin_landmarks(path):
    read_source(path, SKIN_DIGEST)
    mesh = trimesh.load(path, force="mesh", process=False)
    # Same neutral-pose registration used in Écorché: floor and fitted femoral head.
    x, depth, height = np.asarray(mesh.vertices).T
    mesh.vertices = np.column_stack((x, height + 78.1112, -79.37 - depth)) / 1000
    x, y, z = mesh.triangles_center.T
    # Only the face/scalp, hands and feet use the original skin. The neck, torso
    # and limbs are Écorché's exposed, individually modeled anatomical structures.
    cutoff = 1.514 - 0.23 * z
    faces = (y >= cutoff) | ((np.abs(x) > .22) & (y < .895)) | (y < .087)
    landmarks = mesh.submesh([faces], append=True, repair=False)
    # Feather the neutral skin at the wrist and ankle down to the exposed tendons.
    # Vertices below these short junctions retain their original positions.
    points = landmarks.vertices.copy()
    for side in (-1, 1):
        for top, length, inner_x in [(.895, .036, .21), (.087, .032, .015)]:
            band = (points[:, 0] * side > inner_x) & (np.abs(points[:, 1] - top) < .007)
            center = np.median(points[band][:, [0, 2]], axis=0)
            local = (points[:, 0] * side > inner_x) & (points[:, 1] > top - length) & (points[:, 1] < top + .008)
            t = np.clip((points[local, 1] - top + length) / length, 0, 1)
            taper = .18 * t * t * (3 - 2 * t)
            for j, axis in enumerate([0, 2]):
                points[local, axis] += taper * (center[j] - points[local, axis])
    landmarks.vertices = points
    return reduce_surface(landmarks, 8500)


def part_illumination(tissue, colors):
    if tissue == "skeleton":
        return np.full(len(colors), .93)
    red, green = (colors[:, :2].astype(float) / 255).T ** (1 / 2.2) * 255
    # Separate tissue tint from the atlas's baked occlusion. Only local shading
    # is stored per vertex; exercise membership is exclusively a mesh property.
    occlusion = np.clip((152 * red - 58 * green) / (152 * 168 - 58 * 62), .50, 1)
    tendon = np.clip((red / occlusion - 168) / 58, 0, 1)
    return np.clip(.91 * occlusion + .04 + .05 * tendon, .51, 1)


def rectus_outline(atlas):
    node = next(node for node in atlas.gltf["nodes"] if node["name"] == "Left rectus abdominis")
    attr = atlas.gltf["meshes"][node["mesh"]]["primitives"][0]["attributes"]
    points = atlas.accessor(attr["POSITION"]) * .0001
    low, high = points[:, 1].min(), points[:, 1].max()
    heights = np.linspace(low, high, 38)
    width = [np.quantile(points[np.abs(points[:, 1] - y) < .011, 0], .97) for y in heights]
    # Follow the actual lateral border of the rectus on each side of the midline.
    return np.r_[low - .012, heights, high + .012], np.r_[0, width, 0]


def expose_rectus(mesh, outline):
    """Reflect the medial abdominal aponeuroses so the underlying rectus is visible."""
    vertices, triangles = np.asarray(mesh.vertices), np.asarray(mesh.faces)
    x, y, z = vertices.T
    width = np.interp(y, *outline, left=0, right=0)
    distance = np.maximum(np.abs(x) - width, .035 - z)
    keep = distance[triangles] >= 0
    faces = triangles[keep.all(axis=1)].tolist()
    points = vertices.tolist()
    intersections = {}

    def crossing(a, b):
        edge = tuple(sorted((a, b)))
        if edge not in intersections:
            t = distance[a] / (distance[a] - distance[b])
            intersections[edge] = len(points)
            points.append((vertices[a] + t * (vertices[b] - vertices[a])).tolist())
        return intersections[edge]

    for face in triangles[keep.any(axis=1) & ~keep.all(axis=1)]:
        clipped = []
        for previous, current in zip(np.roll(face, 1), face):
            if (distance[previous] >= 0) != (distance[current] >= 0):
                clipped.append(crossing(previous, current))
            if distance[current] >= 0:
                clipped.append(current)
        faces.extend((clipped[0], clipped[i], clipped[i + 1]) for i in range(1, len(clipped) - 1))
    return trimesh.Trimesh(vertices=points, faces=faces, process=True)


def atlas_meshes(atlas):
    layers = defaultdict(list)
    found = defaultdict(set)
    outline = rectus_outline(atlas)
    for node in atlas.gltf["nodes"]:
        if "mesh" not in node:
            continue
        meta = node["extras"]
        name = meta["name"]
        canonical = re.sub(r"\b(left|right)\s+", "", name.lower())
        region = REGION_BY_NAME.get(canonical)
        prim = atlas.gltf["meshes"][node["mesh"]]["primitives"][0]
        attr = prim["attributes"]
        points = atlas.accessor(attr["POSITION"]).astype(float) * .0001
        center = points.mean(axis=0)
        if center[1] > 1.52 or (abs(center[0]) > .22 and center[1] < .88) or center[1] < .075:
            # The three extremities are covered by their neutral surface.
            if not region and canonical not in {"sclera", "cornea", "external ear"}:
                continue
        triangles = atlas.accessor(prim["indices"]).reshape(-1, 3)
        mesh = trimesh.Trimesh(vertices=points, faces=triangles, process=False)
        if canonical in {"external oblique", "internal oblique", "transversus abdominis"}:
            mesh = expose_rectus(mesh, outline)
        tissue = meta["layer"]
        if region:
            found[canonical].add(meta["side"])
            # Keep the original detail level of the newly selectable abdominal surfaces.
            target = (max(46, min(1050, round(len(triangles) * .24))) if region == "Abdominals"
                      else max(150, min(2550, round(len(triangles) * .38))))
            group = canonical.replace(" ", "_")
        elif canonical in {"sclera", "cornea", "external ear"}:
            target = 250
            group = "Landmarks"
        elif tissue == "skeleton":
            target = max(35, min(430, round(len(triangles) * .13)))
            group = "Bone"
        elif any(word in canonical for word in ("tendon", "fascia", "tract", "retinaculum", "linea alba")):
            target = max(50, min(550, round(len(triangles) * .23)))
            group = "Fascia"
        else:
            target = max(46, min(1050, round(len(triangles) * .24)))
            # Consistent bilateral tone and subtle contrast between adjacent structures.
            group = "Neutral" + str(hashlib.sha256(canonical.encode()).digest()[0] % 3)
        mesh = reduce_surface(mesh, target)
        _, nearest = cKDTree(points).query(mesh.vertices)
        shade = part_illumination(tissue, atlas.accessor(attr["COLOR_0"]))[nearest]
        layers[group].append((name, mesh, shade))
    for name in REGION_BY_NAME:
        if found[name] != {"left", "right"}:
            raise ValueError(f"Missing bilateral anatomy for {name}: {found[name]}")
    return layers


def tuples(rows):
    return ",".join("(" + ",".join(f"{v:.5f}" for v in row) + ")" for row in rows)


def write_mesh(stream, name, parts, center, factor):
    offsets = np.cumsum([0] + [len(mesh.vertices) for _, mesh, _ in parts])
    points = np.concatenate([mesh.vertices for _, mesh, _ in parts])
    normals = np.concatenate([mesh.vertex_normals for _, mesh, _ in parts])
    shade = np.concatenate([values for _, _, values in parts])
    faces = np.concatenate([mesh.faces + offset for (_, mesh, _), offset in zip(parts, offsets)])
    # Use a plain grayscale vertex color for the fixed anatomical relief. Swift
    # sets one diffuse color for each whole mesh when a training filter changes.
    points = (points - center) * factor
    normals /= np.maximum(np.linalg.norm(normals, axis=1, keepdims=True), 1e-10)
    assert np.isfinite(points).all() and np.isfinite(normals).all()
    stream.write(f'        def Mesh "{name}" {{\n')
    stream.write('            uniform token subdivisionScheme = "none"\n')
    stream.write('            point3f[] points = [' + tuples(points) + ']\n')
    stream.write('            normal3f[] normals = [' + tuples(normals) + '] (interpolation = "vertex")\n')
    stream.write('            color3f[] primvars:displayColor = [' + tuples(np.repeat(shade[:, None], 3, axis=1)) + '] (interpolation = "vertex")\n')
    stream.write('            int[] faceVertexCounts = [' + ','.join(['3'] * len(faces)) + ']\n')
    stream.write('            int[] faceVertexIndices = [' + ','.join(map(str, faces.flat)) + ']\n        }\n')


def export(atlas_path, skin_path, output):
    layers = atlas_meshes(Atlas(read_source(atlas_path, ATLAS_DIGEST)))
    skin = skin_landmarks(skin_path)
    layers["Landmarks"].append(("Extremities", skin, np.ones(len(skin.vertices))))
    bounds = np.array([mesh.bounds for pieces in layers.values() for _, mesh, _ in pieces])
    low, high = bounds[:, 0].min(axis=0), bounds[:, 1].max(axis=0)
    center, factor = (high + low) / 2, 2 / (high[1] - low[1])
    with tempfile.TemporaryDirectory() as tmp:
        ascii_file = Path(tmp) / "atlas.usda"
        with ascii_file.open("w") as out:
            out.write('#usda 1.0\n(defaultPrim = "Anatomy"\n metersPerUnit = 1\n upAxis = "Y")\ndef Xform "Anatomy" {\n')
            for group, pieces in sorted(layers.items()):
                out.write(f'    def Xform "{group}" {{\n')
                if group.replace("_", " ") in REGION_BY_NAME:
                    for part in pieces:
                        write_mesh(out, re.sub(r"\W+", "_", part[0]), [part], center, factor)
                else:
                    write_mesh(out, "Surface", pieces, center, factor)
                out.write('    }\n')
            out.write('}\n')
        subprocess.run(["usdcat", str(ascii_file), "-o", str(output)], check=True)
    print(f"{sum(2 * len(parts) for parts in GROUPS.values())} individually named training meshes")
    print(f"{sum(len(mesh.faces) for parts in layers.values() for _, mesh, _ in parts):,} triangles including neutral anatomy")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for arg in ("atlas", "skin", "output"):
        parser.add_argument(arg, type=Path)
    args = parser.parse_args()
    export(args.atlas, args.skin, args.output)
