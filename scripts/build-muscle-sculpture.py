"""Bake the matte figure for the interactive muscle map, without changing the
anatomical atlas used in the muscle inspector. Run from the repository root
with Python 3.10+, numpy, scipy, Pillow, trimesh 5.2.5 and usdcat.
Pass the local path of the reference head as the only argument. Source:
https://raw.githubusercontent.com/mrdoob/three.js/r180/examples/models/gltf/LeePerrySmith/LeePerrySmith.glb

Units are relative to a 2-unit standing figure,
Y up, +Z anterior. See MuscleAnatomy-LICENSE.txt for the landmark attribution.
"""

import hashlib
import re
import subprocess
import sys
import tempfile
from collections import defaultdict
from itertools import pairwise
from pathlib import Path

import numpy as np
import trimesh
from numpy import cos, pi, sin
from scipy.interpolate import PchipInterpolator
from scipy.sparse import coo_matrix
from scipy.spatial import cKDTree

APP = Path(__file__).resolve().parents[1] / "GymCount iOS"
SILVER, SHORTS = "Porcelain", "Shorts"


def curve(y, stations):
    table = np.array(sorted(stations))
    return PchipInterpolator(table[:, 0], table[:, 1:], extrapolate=False)(y).T


def bell(x, center, width):
    return np.exp(-(((x - center) / width) ** 2))


def window(x, low, high, feather=0.012):
    return 0.5 * (np.tanh((x - low) / feather) - np.tanh((x - high) / feather))


def normals(vertices, faces):
    a, b, c = vertices[faces].transpose(1, 0, 2)
    result = np.zeros_like(vertices)
    cross = np.cross(b - a, c - a)
    for corner in faces.T:
        np.add.at(result, corner, cross)
    return result / np.maximum(np.linalg.norm(result, axis=1, keepdims=True), 1e-12)


def cut_surfaces(vertices, faces, fields):
    """Split only triangles crossed by a muscle border. Interpolate position,
    normal and chart depth at the same edge parameter to keep the seams closed.
    Each subsequent contour operates on the remaining part of the mesh.
    """
    fields = dict(fields)
    data = np.column_stack([vertices, *fields.values()])
    for col, name in enumerate(fields, vertices.shape[1]):
        distance = data[:, col]
        # Snap near-vertex intersections, avoiding rounded zero-area triangles.
        distance[abs(distance) < 0.015] = 0
        inside = distance[faces] >= 0
        counts = inside.sum(axis=1)
        taken, rest = [faces[counts == 3]], [faces[counts == 0]]
        additions = []
        offset = len(data)
        for count in (1, 2):
            mask = counts == count
            if not mask.any():
                continue
            # Rotate the triangle so A is the lone vertex on its side.
            first = (inside[mask] == (count == 1)).argmax(axis=1)
            a, b, c = np.take_along_axis(faces[mask], (first[:, None] + np.arange(3)) % 3, axis=1).T
            ends = np.r_[b, c]
            starts = np.tile(a, 2)
            fraction = distance[starts] / (distance[starts] - distance[ends])
            additions.append(data[starts] + fraction[:, None] * (data[ends] - data[starts]))
            ab, ac = np.arange(offset, offset + len(ends)).reshape(2, -1)
            offset += len(ends)
            small, large = (taken, rest) if count == 1 else (rest, taken)
            small.append(np.c_[a, ab, ac])
            large.extend((np.c_[ab, b, c], np.c_[ab, c, ac]))
        data = np.vstack([data, *additions])
        yield name, data[:, : vertices.shape[1]], np.vstack(taken)
        faces = np.vstack(rest)
    yield SILVER, data[:, : vertices.shape[1]], faces


def edge(value, *stations):
    """A smooth contour, in pixels of the registered cast, clamped at both ends."""
    xs, ys = np.array(stations).T
    return PchipInterpolator(xs, ys)(value.clip(xs[0], xs[-1]))


def within(*margins):
    return np.minimum.reduce(margins)


def loft(layers, section, profile, borders, steps, relief, material, half=False, split=None):
    """Loft a continuous surface, then split after computing shared normals."""
    keys = sorted({row[0] for row in profile} | {row[0] for row in borders})

    # Tighter sampling at the upper stations.
    def ring_count(lo, hi):
        spacing = 0.0025 if lo > 0.744 else 0.008
        return max(2, round((hi - lo) / spacing))

    levels = np.r_[
        np.concatenate(
            [np.linspace(lo, hi, ring_count(lo, hi), endpoint=False) for lo, hi in pairwise(keys)]
        ),
        keys[-1],
    ]
    cx, cz, width, depth = curve(levels, profile)
    angles = curve(levels, borders)
    assert np.isfinite([cx, cz, width, depth]).all() and np.isfinite(angles).all(), section
    meridians = [np.linspace(a, b, n, endpoint=False).T for a, b, n in zip(angles, angles[1:], steps)]
    theta = np.column_stack(meridians + [angles[-1]])
    y = np.broadcast_to(levels[:, None], theta.shape)
    h, w = y.shape
    x, z = width[:, None] * sin(theta), depth[:, None] * cos(theta)
    x, y, z = relief(x, y, z, theta)
    points = np.stack([cx[:, None] + x, y, cz[:, None] + z], axis=-1)
    # Above the crotch the inner edges meet their reflected halves instead
    # of wrapping around the leg. Weld the matching coordinates exactly.
    joined = levels >= split if split is not None else np.zeros(h, dtype=bool)
    if not half:
        points[~joined, -1] = points[~joined, 0]
        points[joined, 0, 0] = points[joined, -1, 0] = 0
    points = fit(section, points.reshape(-1, 3)).reshape(h, w, 3)
    if section in ("legs", "arms"):
        # Smooth station changes along the shaft, without flattening the
        # kneecap, sleeve openings or small transverse sculpted details.
        from scipy.ndimage import gaussian_filter1d

        blend = window(levels, -0.91, -0.51) if section == "legs" else window(levels, 0.024, 0.32)
        smooth = gaussian_filter1d(points, 2.6, axis=0)
        points += (smooth - points) * blend[:, None, None]
    points = points.reshape(-1, 3)
    depth_coord = z.ravel()
    i = np.arange(h - 1)[:, None] * w + np.arange(w - 1)
    triangles = np.stack([i, i + 1, i + w, i + 1, i + w + 1, i + w], axis=-1).reshape(-1, 3)
    normal = normals(points, triangles).reshape(h, w, 3)
    if half:
        normal[:, [0, -1], 0] = 0
    else:
        normal[~joined, 0] = normal[~joined, -1] = (normal[~joined, 0] + normal[~joined, -1]) / 2
        normal[joined, 0, 0] = normal[joined, -1, 0] = 0
    normal /= np.maximum(np.linalg.norm(normal, axis=-1, keepdims=True), 1e-12)
    # Compare with the fiber contours in front/back chart coordinates, in
    # pixels from the midline. Keep signed local depth to separate the views.
    data = np.column_stack([points, normal.reshape(-1, 3), depth_coord])
    fields = material(points[:, 0] * 618, 628 - points[:, 1] * 618, depth_coord * 618, np.repeat(levels, w))
    for key, vertices, faces in cut_surfaces(data, triangles, fields):
        ids, idx = np.unique(faces.ravel(), return_inverse=True)
        # Collapse intersections at existing vertices before USD rounding.
        mesh, remap = np.unique(vertices[ids].round(7), axis=0, return_inverse=True)
        idx = remap.ravel()[idx].reshape(-1, 3)
        a, b, c = mesh[idx, :3].round(6).transpose(1, 0, 2)
        keep = np.linalg.norm(np.cross(b - a, c - a), axis=1) > 1e-12
        idx = idx[keep]
        if not len(idx):
            continue
        mesh[:, :3] = mesh[:, :3].round(6)
        mesh[:, 3:6] /= np.linalg.norm(mesh[:, 3:6], axis=1, keepdims=True)
        for sign in [-1, 1]:
            mirror = np.array([sign, 1, 1])
            layers[key].append((mesh[:, :3] * mirror, idx[:, ::sign], mesh[:, 3:6] * mirror, mesh[:, 6]))


def torso(layers):
    # The arc from the central abdominal seam to the spine. Shoulder and
    # waist stations also define the edge of the oblique and latissimus.
    def shape(x, y, z, t):
        front, back = np.maximum(0, cos(t)), np.maximum(0, -cos(t))
        a = abs(x)
        mid = bell(x, 0, 0.012)
        pec = window(y, 0.425, 0.63)
        # Rounded lower border of the chest and a shallow sternal groove.
        y1 = y + bell(y, 0.425, 0.092) * front * (
            0.034 - 0.044 * bell(a, 0.094, 0.069) + 0.026 * bell(a, 0.19, 0.032)
        )
        z1 = z + front * (
            pec * (0.049 * bell(a, 0.102, 0.099) * bell(y, 0.503, 0.113) - 0.009 * mid)
            - 0.013 * bell(y, 0.423, 0.012)
            - 0.009 * bell(y, 0.635 + 0.10 * a, 0.010)
        )
        y1 -= 0.024 * bell(y, 0.403, 0.064) * front**2
        z1 += 0.004 * bell(x, 0.126, 0.009) * bell(y, 0.466, 0.008) * front
        z1 += front * (
            0.007 * bell(y, 0.566 + 0.204 * a, 0.03) - 0.008 * bell(a, 0.184, 0.022) * bell(y, 0.546, 0.093)
        )
        z1 += 0.011 * front * bell(y, 0.68 + 0.47 * a, 0.085) * bell(a, 0.019 + 0.39 * (y - 0.65), 0.013)
        # Paired muscle bellies follow a slightly curved tendinous seam.
        abs_area = window(y, 0.103, 0.425) * front**2
        seam = sum(bell(y, h + 0.010 * bell(a, 0.04, 0.032), 0.009) for h in (0.201, 0.277, 0.353))
        z1 += abs_area * (
            0.024 * bell(a, 0.042, 0.044)
            - 0.008 * mid
            - 0.011 * seam * bell(a, 0.04, 0.055)
            - 0.009 * bell(a, 0.081 - 0.27 * (y - 0.32) ** 2, 0.010)
        )
        z1 -= 0.010 * bell(y, 0.224, 0.009) * mid * front
        rib = np.cos(142 * (y + 0.57 * a)) * bell(a, 0.127, 0.035) * window(y, 0.32, 0.455)
        z1 += 0.004 * front * rib
        z1 += back * (
            0.012 * mid * window(y, 0.118, 0.72)
            - 0.012 * bell(a, 0.033, 0.022) * window(y, 0.14, 0.55)
            - 0.032 * bell(a, 0.128, 0.067) * bell(y, 0.553, 0.079)
            - 0.022 * bell(a, 0.122, 0.078) * bell(y, 0.367, 0.117)
            + 0.009 * bell(y, 0.427 + 0.61 * a, 0.014) * window(a, 0.05, 0.19)
        )
        y1 -= 0.028 * front**2 * bell(y, 0.122, 0.082)
        y1 += 0.039 * bell(y, 0.158, 0.034) * bell(a, 0.15, 0.053) * front
        z1 -= 0.023 * bell(y, 0.116, 0.031) * front**2
        # Round the paired upper edge of the rectus and follow the scapula.
        y1 += (
            front
            * bell(y, 0.403, 0.025)
            * (0.006 * bell(a, 0.037, 0.023) - 0.010 * mid - 0.016 * bell(a, 0.076, 0.013))
        )
        y1 -= back * bell(y, 0.511, 0.061) * 0.047 * bell(a, 0.109, 0.061)
        x += 0.004 * front * bell(a, 0.081, 0.024) * window(y, 0.146, 0.392) * cos(82 * (y - 0.321))
        # The lateral ribs turn around the flank towards the axilla. Keep
        # their relief under the arm, clear of the abdominal midline.
        flank = sin(t) ** 5
        slips = y + 0.37 * z
        x += flank * (
            0.008 * bell(y, 0.392, 0.09) * bell(z, -0.040, 0.078)
            - 0.005 * bell(z, -0.017 + 0.3 * (y - 0.37), 0.013) * window(y, 0.28, 0.49)
            + 0.003 * cos(156 * slips) * bell(z, 0.045, 0.055) * window(slips, 0.34, 0.46)
            + 0.008 * bell(y - 0.46 * z, 0.233, 0.081)
            - 0.004 * bell(y - 0.46 * z, 0.146, 0.016)
            + 0.007 * bell(z - 0.45 * (y - 0.712), 0.006, 0.018) * window(y, 0.66, 0.773)
        )
        return x, y1, z1

    def part(x, row, d, level):
        # One side of the cast. Anchor the chest to the clavicle, axillary
        # fold and lower pectoral border. Leave the serratus slips unpainted.
        top = edge(x, (0, 220), (44, 211), (78, 213), (103, 244), (126, 289))
        base = edge(x, (0, 301), (17, 320), (55, 331), (76, 332), (97, 325), (112, 309), (126, 289))
        pec = within(d, row - top, base - row, x - 1.6, 126 - x)
        yield (
            "clavicular_part_of_pectoralis_major",
            within(pec, edge(x, (0, 246), (48, 245), (91, 258), (126, 289)) - row),
        )
        yield "abdominal_part_of_pectoralis_major", within(pec, row - base + 17 * bell(x, 55, 52))
        yield "sternocostal_part_of_pectoralis_major", pec

        rectus = edge(
            row,
            (317, 33),
            (346, 55),
            (360, 51),
            (383, 58),
            (405, 53),
            (430, 56),
            (450, 52),
            (476, 54),
            (502, 49),
            (555, 38),
        )
        yield (
            "rectus_abdominis",
            within(
                d, rectus - x, 566 - row, row - edge(x, (0, 332), (14, 320), (32, 329), (46, 336), (58, 352))
            ),
        )
        yield (
            "external_oblique",
            within(
                d + 7,
                x - rectus,
                row - edge(x, (49, 407), (77, 388), (100, 357), (125, 338)),
                edge(x, (38, 560), (65, 525), (98, 501), (116, 485)) - row,
            ),
        )

        # The scapular spine and the lower edge of each shoulder blade
        # delimit the transverse trapezius and the latissimus respectively.
        yield (
            "transverse_part_of_trapezius",
            within(
                -d,
                x - 2,
                100 - x,
                row - edge(x, (0, 226), (30, 219), (60, 221), (99, 214)),
                edge(x, (0, 309), (35, 289), (63, 254), (100, 224)) - row,
            ),
        )
        yield (
            "latissimus_dorsi",
            within(
                -d - 1,
                x - edge(row, (310, 63), (348, 35), (390, 17), (417, 15), (452, 24), (507, 37)),
                row - edge(x, (10, 399), (38, 343), (60, 322), (87, 324), (111, 317), (133, 299)),
                edge(x, (32, 511), (52, 471), (77, 442), (101, 411), (130, 382)) - row,
            ),
        )

    loft(
        layers,
        "torso",
        [
            (0.070, 0, -0.009, 0.156, 0.096),
            (0.114, 0, -0.007, 0.169, 0.110),
            (0.122, 0, -0.007, 0.176, 0.119),
            (0.158, 0, -0.002, 0.174, 0.112),
            (0.201, 0, 0.002, 0.170, 0.113),
            (0.277, 0, -0.006, 0.162, 0.114),
            (0.328, 0, -0.010, 0.171, 0.122),
            (0.353, 0, -0.011, 0.181, 0.128),
            (0.425, 0, -0.014, 0.204, 0.137),
            (0.461, 0, -0.014, 0.218, 0.144),
            (0.495, 0, -0.012, 0.225, 0.151),
            (0.525, 0, -0.014, 0.227, 0.150),
            (0.555, 0, -0.016, 0.223, 0.145),
            (0.572, 0, -0.017, 0.223, 0.139),
            (0.590, 0, -0.018, 0.224, 0.132),
            (0.635, 0, -0.022, 0.212, 0.104),
            (0.660, 0, -0.029, 0.171, 0.093),
            (0.693, 0, -0.032, 0.091, 0.078),
            (0.732, 0, -0.022, 0.064, 0.072),
            (0.759, 0, -0.018, 0.061, 0.069),
            (0.782, 0, -0.017, 0.060, 0.072),
            (0.808, 0, -0.023, 0.060, 0.084),
            (0.83, 0, -0.025, 0.050, 0.082),
        ],
        [
            (0.070, 0, 0.379, 1.22, 1.72, 2.65, 2.88, 3.03, pi),
            (0.122, 0, 0.379, 1.22, 1.72, 2.65, 2.88, 3.03, pi),
            (0.158, 0, 0.445, 1.25, 1.62, 2.19, 2.85, 3.05, pi),
            (0.277, 0, 0.571, 1.26, 1.50, 2.80, 2.92, 3.07, pi),
            (0.354, 0, 0.458, 0.98, 1.38, 2.772, 2.88, 3.07, pi),
            (0.403, 0, 0.387, 0.96, 1.35, 2.767, 2.87, 3.07, pi),
            (0.425, 0, 0.25, 1.09, 1.42, 2.727, 2.87, 3.07, pi),
            (0.495, 0, 0.38, 1.02, 1.52, 2.18, 2.81, 3.09, pi),
            (0.525, 0, 0.38, 0.94, 1.47, 1.99, 2.71, 3.09, pi),
            (0.635, 0, 0.39, 1.02, 1.59, 2.28, 2.69, 3.02, pi),
            (0.83, 0, 0.5, 1.19, 1.62, 2.41, 2.76, 3.01, pi),
        ],
        [18, 13, 7, 18, 7, 5, 4],
        shape,
        part,
        half=True,
    )


def arms(layers):
    def shape(x, y, z, t):
        side = sin(t)
        y1 = y + (0.024 - 0.065 * side) * bell(y, 0.502, 0.103) * window(y, 0.1, 0.64, 0.012)
        delt = bell(y, 0.56, 0.082)
        biceps = window(y, 0.310, 0.502)
        z += cos(t) * (
            0.012 * delt
            - 0.003 * bell(y, 0.502, 0.016)
            + biceps * (0.012 * bell(t, 0, 0.68) - 0.006 * bell(t, 0.89, 0.16))
            + 0.006 * bell(y, 0.412, 0.088) * bell(t, 2.8, 0.62)
        )
        x += side * (0.006 * delt + 0.008 * bell(y, 0.242, 0.058) * bell(t, 1.09, 0.6))
        # At profile the deltoid wraps down to a low lateral insertion.
        # Model the long axes of the arm and forearm, including the narrow
        # interval between the lateral triceps and the elbow flexors.
        lateral = np.maximum(side, 0) ** 2
        insertion = 0.462 + 0.92 * abs(z - 0.008)
        groove = z - 0.013 + 0.33 * (y1 - 0.398)
        x += lateral * (
            0.010 * bell(y1, 0.565, 0.082) * bell(z, 0.003, 0.067)
            - 0.005 * bell(y1, insertion, 0.013) * window(y1, 0.43, 0.56)
            - 0.005 * bell(groove, -0.023, 0.012) * window(y1, 0.327, 0.482)
            + 0.006 * bell(groove, -0.046, 0.029) * bell(y1, 0.414, 0.077)
            + 0.006 * bell(groove, 0.014, 0.021) * bell(y1, 0.383, 0.057)
            - 0.003 * bell(groove, 0.035, 0.009) * bell(y1, 0.402, 0.062)
            + 0.005 * bell(y1, 0.311, 0.023) * bell(z, -0.024, 0.025)
            + 0.003 * cos(167 * (z - 0.24 * y1)) * window(y1, 0.053, 0.274)
        )
        z += 0.003 * bell(y, 0.15, 0.077) * cos(t) * cos(8 * t + 12 * y)
        return x, y1, z

    def part(x, row, d, level):
        # The deltoid tapers toward the lateral humerus. The long biceps
        # head is lateral, while the long triceps head is medial.
        outer = edge(row, (210, 103), (232, 134), (260, 151), (294, 165), (324, 177))
        shoulder = within(
            x - edge(row, (211, 76), (245, 98), (289, 120), (333, 166)),
            edge(x, (74, 243), (114, 290), (144, 302), (171, 325), (190, 329)) - row,
        )
        # The insertion is higher on the rear chart.
        shoulder = within(
            shoulder, edge(x, (91, 278), (119, 292), (154, 301), (191, 322)) - row + np.clip(d * 0.43, -7, 16)
        )
        side = window(x, 162, 240, 8)
        shoulder += side * (10 - 0.44 * abs(d - 5))
        yield "clavicular_part_of_deltoid", within(shoulder, d, outer - x)
        yield "spinal_part_of_deltoid", within(shoulder, -d, outer + 4 - x)
        yield "acromial_part_of_deltoid", shoulder

        lateral = edge(row, (285, 149), (325, 156), (378, 171), (429, 183))
        elbow = edge(x, (121, 380), (152, 408), (174, 429), (184, 434), (207, 402))
        arm = within(row - 287, elbow - row)
        biceps = within(arm, d - 7, edge(row, (290, 136), (331, 174), (370, 189), (418, 183), (434, 179)) - x)
        yield "long_head_of_biceps_brachii", within(biceps, x - lateral)
        yield "short_head_of_biceps_brachii", biceps
        septum = d + 6 - 0.28 * (row - 363) - 5 * bell(row, 378, 21)
        yield "brachialis", within(arm, septum, x - lateral, row - 306)
        yield (
            "brachioradialis",
            within(
                d + 7,
                row - 368,
                x - edge(row, (369, 197), (420, 185), (461, 184), (501, 205), (541, 227), (562, 239)),
                edge(x, (196, 493), (224, 547), (237, 557), (252, 511)) - row,
            ),
        )
        triceps = within(
            np.maximum(2 - d, -septum),
            row - 289 + 22 * side,
            edge(x, (121, 364), (149, 400), (163, 420), (179, 400), (193, 412), (212, 382)) - row,
        )
        # The medial head is deep to both visible heads. Leave a small
        # neutral window above the elbow and show the head in the atlas.
        triceps = within(
            triceps, np.maximum(x - lateral + 5, edge(x, (135, 360), (153, 369), (171, 390)) - row)
        )
        yield "lateral_head_of_triceps_brachii", within(triceps, x - lateral)
        yield "long_head_of_triceps_brachii", triceps

    loft(
        layers,
        "arms",
        [
            (-0.016, 0.382, 0.020, 0.012, 0.012),
            (0.012, 0.376, 0.018, 0.029, 0.028),
            (0.049, 0.369, 0.012, 0.033, 0.032),
            (0.09, 0.354, 0.006, 0.036, 0.037),
            (0.160, 0.339, -0.003, 0.045, 0.047),
            (0.238, 0.318, -0.011, 0.055, 0.065),
            (0.278, 0.299, -0.021, 0.055, 0.057),
            (0.310, 0.288, -0.024, 0.049, 0.055),
            (0.335, 0.282, -0.022, 0.054, 0.060),
            (0.405, 0.267, -0.020, 0.072, 0.084),
            (0.471, 0.245, -0.023, 0.070, 0.085),
            (0.502, 0.239, -0.024, 0.069, 0.087),
            (0.563, 0.222, -0.024, 0.089, 0.109),
            (0.606, 0.212, -0.025, 0.090, 0.112),
            (0.640, 0.203, -0.026, 0.072, 0.083),
            (0.662, 0.194, -0.027, 0.043, 0.048),
            (0.670, 0.192, -0.027, 0.001, 0.001),
        ],
        [
            (-0.016, -1.3, -0.97, 0.13, 1.23, 2.15, 3.09, 4.01, 2 * pi - 1.3),
            (0.31, -1.1, -0.08, 0.45, 1.52, 2.37, 2.91, 3.44, 2 * pi - 1.1),
            (0.405, -1.3, -0.04, 0.88, 1.44, 2.75, 3.61, 4.32, 2 * pi - 1.3),
            (0.502, -0.14, 0.52, 1.11, 1.73, 2.12, 2.64, 4.56, 2 * pi - 0.14),
            (0.606, -0.68, -0.19, 0.48, 2.08, 2.69, 3.72, 4.36, 2 * pi - 0.68),
            (0.670, -1.18, -0.17, 0.58, 2.0, 2.82, 3.59, 4.24, 2 * pi - 1.18),
        ],
        [6, 7, 14, 12, 6, 5, 6],
        shape,
        part,
    )


def legs(layers):
    def shape(x, y, z, t):
        front, back = np.maximum(0, cos(t)), np.maximum(0, -cos(t))
        hem = bell(y, -0.137, 0.005)
        y1 = y + 0.020 * sin(t) * bell(y, -0.137, 0.110)
        y1 += (0.019 + 0.021 * cos(3 * t)) * bell(y, -0.455, 0.107)
        quads = window(y, -0.463, -0.137)
        knee_angle = np.arctan2(sin(t), cos(t))
        z += (
            quads
            * front
            * (
                0.023 * bell(knee_angle, 0.08 + 1.2 * (y + 0.30), 0.44)
                + 0.014 * bell(knee_angle, -0.71, 0.39) * bell(y, -0.385, 0.064)
                + 0.014 * bell(t, 0.92, 0.34)
                - 0.006 * bell(t, 0.45 + 0.61 * (y + 0.32), 0.12)
            )
        )
        x += sin(t) * (
            0.011 * bell(y, -0.269, 0.111) + 0.010 * bell(y, -0.388, 0.049) * bell(knee_angle, -0.98, 0.51)
        )
        z -= back * (
            0.012 * quads * bell(t, 2.96, 0.46)
            - 0.008 * bell(y, -0.50, 0.030)
            + 0.009 * bell(y, -0.636, 0.080) * bell(t, 3.76, 0.6)
        )
        z += front * (
            0.013 * bell(y, -0.478, 0.035) * bell(knee_angle, 0, 0.57) - 0.003 * bell(y, -0.44, 0.024)
        )
        z += 0.010 * front * bell(y, -0.676, 0.144) * bell(knee_angle, 0.33, 0.25)
        # Carry the quadriceps around the outside of the femur, with a
        # shallow longitudinal furrow leading down to the lateral knee.
        lateral = np.maximum(sin(t), 0) ** 3
        groove = z + 0.013 + 0.085 * (y + 0.3) + 0.015 * bell(y, -0.29, 0.1) - 0.010 * bell(y, -0.406, 0.046)
        x += lateral * (
            window(y, -0.448, -0.142)
            * (
                0.012 * bell(groove, 0.040, 0.035)
                + 0.009 * bell(groove, -0.045, 0.032)
                - 0.006 * bell(groove, 0, 0.015)
            )
            + 0.004 * bell(y, -0.483, 0.018)
            - 0.005 * bell(y, -0.512, 0.013)
            + 0.009 * bell(y, -0.625, 0.064) * bell(z, -0.032, 0.035)
            + 0.005 * bell(y, -0.686, 0.097) * bell(z, 0.035 + 0.19 * (y + 0.66), 0.024)
            - 0.004 * bell(z, 0.007 - 0.23 * (y + 0.63), 0.010) * window(y, -0.81, -0.55)
        )
        # Join the two trouser legs on a common front/back seam. Above
        # the crotch each ring is a half ellipse running from front to back.
        blend = np.clip((y + 0.091) / 0.11, 0, 1)
        blend = blend * blend * (3 - 2 * blend)
        u = (t + pi / 2) * 0.5
        edge = 0.005 * bell(y, 0.119, 0.006) + 0.004 * bell(y, 0.103, 0.002)
        hip = 0.200 - 0.019 * window(y, 0.058, 0.205, 0.04) + edge
        glute = 0.009 * bell(u, 2.70, 0.46) * bell(y, -0.006, 0.079)
        fabric = 0.001 * sin(128 * y + u * 4) * bell(y, -0.061, 0.055)
        x = x * (1 + 0.031 * hem) * (1 - blend) + blend * (hip + fabric) * sin(u)
        x -= 0.014 * bell(y, -0.034, 0.041) * sin(u)
        z = z * (1 + 0.031 * hem) * (1 - blend) + blend * (
            0.142 - 0.023 * window(y, 0.055, 0.205, 0.048) + edge + glute + fabric
        ) * cos(u)
        # Side panel, hems and folds follow the cloth, not the camera.
        panel = z + 0.11 * y
        x += (
            lateral
            * window(y, -0.137, 0.122, 0.004)
            * (
                0.0025 * bell(panel, 0, 0.006)
                - 0.0016 * bell(panel, 0.009, 0.004)
                + 0.002 * cos(119 * y + 21 * z) * bell(y, -0.082, 0.046)
                + 0.0025 * bell(y, 0.100, 0.005)
            )
        )
        y1 -= 0.028 * np.maximum(cos(u), 0) ** 2 * bell(y, 0.122, 0.082) * blend
        # Interpolating a pair of thighs into one pelvis loses sagittal
        # depth between the rings. Preserve a smooth seat and waistband.
        rear, front = curve(
            y[:, 0].clip(-0.091, 0.122),
            [
                (-0.091, -0.139, 0.107),
                (-0.050, -0.159, 0.114),
                (-0.014, -0.165, 0.119),
                (0.022, -0.161, 0.121),
                (0.066, -0.143, 0.119),
                (0.100, -0.132, 0.116),
                (0.122, -0.131, 0.115),
            ],
        )
        depth = z + curve(y[:, 0], profile)[1][:, None]
        scale = (depth - depth.min(axis=1, keepdims=True)) / np.ptp(depth, axis=1, keepdims=True)
        correction = rear[:, None] + (front - rear)[:, None] * scale - depth
        z += correction * window(y, -0.083, 0.089, 0.016)
        return x, y1, z

    def part(x, row, d, level):
        # Restrict the gluteal projection to the rounded seat, well inside
        # the waist and leg openings. The knee, joint crease and patellar
        # tendon are neutral. Deep heads are available in the atlas only.
        fabric = (level + 0.137) * 618
        yield (
            "gluteus_maximus",
            within(
                fabric,
                -d,
                x - 3,
                row - edge(x, (0, 573), (38, 553), (75, 554), (121, 590)),
                edge(x, (0, 643), (47, 656), (87, 651), (131, 629)) - row,
            ),
        )
        yield SHORTS, fabric
        thigh = within(-fabric, 884 - row)
        rectus = within(
            thigh,
            d,
            x - edge(row, (677, 46), (738, 54), (781, 69), (815, 85), (831, 90)),
            edge(row, (677, 114), (743, 115), (784, 111), (814, 102), (830, 95)) - x,
            edge(x, (65, 776), (91, 825), (99, 822), (115, 785)) - row,
        )
        yield "rectus_femoris", rectus
        yield (
            "vastus_medialis",
            within(
                thigh,
                d - 5,
                x - edge(row, (700, 39), (741, 39), (801, 33), (865, 53)),
                edge(row, (680, 49), (756, 68), (818, 90), (876, 80)) - x,
                edge(x, (28, 818), (44, 853), (65, 874), (78, 868), (92, 831)) - row,
            ),
        )
        septum = (
            d + 8 + 0.085 * (level + 0.3) * 618 + 9 * bell(level, -0.29, 0.1) - 6 * bell(level, -0.406, 0.046)
        )
        yield (
            "vastus_lateralis",
            within(
                thigh,
                septum,
                x - edge(row, (680, 104), (770, 105), (820, 94), (867, 112)),
                edge(x, (90, 826), (111, 859), (126, 853), (150, 820)) - row - 0.55 * np.maximum(-d, 0),
            ),
        )

        ham = within(
            thigh,
            -septum,
            edge(x, (34, 818), (58, 868), (80, 850), (100, 816), (123, 860), (149, 828))
            - row
            - 0.74 * np.maximum(d + 28, 0),
        )
        yield (
            "long_head_of_biceps_femoris",
            within(ham, x - edge(row, (679, 85), (726, 94), (773, 99), (827, 106), (863, 118))),
        )
        yield "semimembranosus", within(ham, edge(row, (696, 9), (754, 37), (806, 64), (855, 73)) - x)
        yield "semitendinosus", within(ham, x - edge(row, (682, 22), (748, 39), (830, 50)))

    profile = [
        (-0.971, 0.136, -0.032, 0.013, 0.017),
        (-0.933, 0.133, -0.041, 0.038, 0.047),
        (-0.900, 0.132, -0.041, 0.043, 0.048),
        (-0.85, 0.129, -0.041, 0.038, 0.047),
        (-0.758, 0.131, -0.041, 0.048, 0.062),
        (-0.642, 0.140, -0.041, 0.074, 0.086),
        (-0.573, 0.140, -0.030, 0.066, 0.079),
        (-0.515, 0.126, -0.010, 0.054, 0.065),
        (-0.486, 0.126, 0.001, 0.059, 0.066),
        (-0.455, 0.126, 0.004, 0.059, 0.067),
        (-0.414, 0.127, 0.005, 0.065, 0.073),
        (-0.338, 0.129, 0.003, 0.077, 0.087),
        (-0.264, 0.124, -0.002, 0.085, 0.098),
        (-0.161, 0.115, -0.008, 0.090, 0.107),
        (-0.143, 0.112, -0.010, 0.091, 0.109),
        (-0.137, 0.112, -0.010, 0.099, 0.119),
        (-0.130, 0.111, -0.010, 0.099, 0.119),
        (-0.091, 0.100, -0.016, 0.100, 0.123),
        (-0.045, 0.0475, -0.025, 0.104, 0.135),
        (-0.004, 0, -0.022, 0.100, 0.134),
        (0.069, 0, -0.009, 0.093, 0.101),
        (0.103, 0, -0.007, 0.09, 0.10),
        (0.119, 0, -0.007, 0.09, 0.10),
        (0.122, 0, -0.007, 0.09, 0.10),
    ]
    loft(
        layers,
        "legs",
        profile,
        [
            (-0.971, -1.18, -0.41, 0.44, 1.92, 2.57, 3.01, 3.51, 4.00, 2 * pi - 1.18),
            (-0.455, -1.31, -0.24, 0.64, 1.38, 2.14, 2.59, 3.21, 3.87, 2 * pi - 1.31),
            (-0.414, -1.14, -0.31, 0.32, 1.78, 2.45, 2.93, 3.31, 4.09, 2 * pi - 1.14),
            (-0.338, -1.25, -0.46, 0.28, 1.99, 2.49, 3.02, 3.50, 4.26, 2 * pi - 1.25),
            (-0.137, -pi / 2, -0.17, 0.49, 1.89, 2.22, 3.15, 3.75, 4.28, 3 * pi / 2),
            (-0.091, -pi / 2, -0.17, 0.49, 1.57, 2.1, 3.2, 3.75, 4.28, 3 * pi / 2),
            (0.122, -pi / 2, -0.30, 0.45, 1.57, 2.15, 3.02, 3.77, 4.60, 3 * pi / 2),
        ],
        [7, 9, 18, 9, 6, 5, 6, 5],
        shape,
        part,
        split=-0.091,
    )


def scan_head(source):
    """Fit the portrait to the neutral pose before cutting the neck."""
    expected = "402b8a8ac9f03232e6d64b5962929703a069daf99d3c49ac8eb0e48bedc9c576"
    if hashlib.sha256(source.read_bytes()).hexdigest() != expected:
        raise ValueError("Expected the reference head from the three.js r180 release")
    scan = trimesh.load(source, force="mesh", process=False)
    scan.merge_vertices(merge_tex=True, merge_norm=True)
    assert scan.is_volume
    # Level the eyes, with the chin slightly tucked. Scale all three axes
    # together so the profile and the front view share one set of features.
    scan.apply_translation([0.083, 0, 0])
    for angle, axis in [(0.037, [0, 0, 1]), (0.020, [1, 0, 0])]:
        scan.apply_transform(trimesh.transformations.rotation_matrix(angle, axis, [0, 1.65, 0]))
    scan.apply_scale(0.0508)
    scan.apply_translation([0, 1 - scan.bounds[1, 1], 0.005])
    v = scan.vertices
    x, y, z = v.T
    x -= 0.0058 * bell(y, 0.745, 0.045)
    x *= 1 + 0.15 * bell(y, 0.750, 0.034)
    # Shape a leaner jaw, cheek plane and brow in object space.
    jaw = bell(y, 0.797, 0.022) * bell(z, 0.040, 0.034)
    x *= 1 + 0.063 * jaw
    x *= 1 - 0.054 * bell(y, 0.829, 0.017) * bell(z, 0.073, 0.027)
    z += 0.0045 * bell(y, 0.898, 0.009) * bell(abs(x), 0.027, 0.021) * window(z, 0.095, 0.15)
    z += 0.003 * bell(y, 0.855, 0.012) * bell(abs(x), 0.046, 0.018) * window(z, 0.064, 0.15)
    y += 0.010 * bell(y, 0.756, 0.020) * bell(z, 0.076, 0.025)
    z += 0.003 * bell(y, 0.786, 0.012) * bell(z, 0.123, 0.019)
    z -= 0.011 * bell(y, 0.750, 0.075) * bell(z, -0.042, 0.10)
    x *= 1 - 0.046 * window(abs(x), 0.077, 0.110, 0.009) * bell(y, 0.864, 0.039)
    # Continue the neck tendons under the jaw towards the mastoids.
    tendon = bell(abs(x), 0.050 + (y - 0.735) * 0.27, 0.014) * window(y, 0.700, 0.820)
    z += 0.005 * tendon * bell(z, 0.026 - (y - 0.735) * 0.46, 0.029)
    x += np.sign(x) * 0.0025 * tendon * bell(z, 0.021 - (y - 0.735) * 0.46, 0.027)
    # Round the hyoid transition and deepen the underside of the jaw.
    y += 0.003 * bell(y, 0.775, 0.011) * bell(z, 0.096, 0.015)
    v, f = trimesh.remesh.subdivide_loop(scan.vertices, scan.faces, iterations=1)
    _, v, f = next(cut_surfaces(v, f, {"neck": (v[:, 1] - 0.738) * 1000}))
    head = trimesh.Trimesh(v, f, process=False)
    head.merge_vertices(digits_vertex=6)
    head.remove_unreferenced_vertices()
    return np.asarray(head.vertices), np.asarray(head.faces)


def portrait(layers, source):
    """Join the head and the top of the torso above the clavicles."""
    v, f = scan_head(source)
    top = np.flatnonzero(abs(v[:, 1] - 0.738) <= 1.5e-5)

    # Match the two different vertex counts by sweeping around the neck.
    # Each event advances exactly one edge of the upper or lower ring.
    torso = layers[SILVER][:2]
    lower = []
    for i, (p, triangles, n, depth) in enumerate(torso):
        keep = triangles[(p[triangles, 1] < 0.73).all(axis=1)]
        ids, faces = np.unique(keep, return_inverse=True)
        layers[SILVER][i] = p[ids], faces.reshape(-1, 3), n[ids], depth[ids]
        lower.append(p[ids[p[ids, 1] > 0.725]])
    base = np.unique(np.vstack(lower), axis=0)
    bottom = len(v) + np.arange(len(base))
    v = np.vstack((v, base))
    angles = np.arctan2(v[:, 0], v[:, 2] + 0.023) % (2 * pi)
    a, b = [ids[np.argsort(angles[ids])] for ids in (bottom, top)]
    events = np.concatenate([a, b])
    lower_step = events[np.argsort(angles[events])] >= bottom[0]
    i, j = lower_step.cumsum() - 1, (~lower_step).cumsum() - 1
    band = np.column_stack((a[i - lower_step], np.where(lower_step, a[i], b[j]), b[j - ~lower_step]))
    f = np.vstack((f, band))
    # Even out spacing around the join without smoothing any facial features.
    adj = coo_matrix((np.ones(f.size), (f.ravel(), f[:, [1, 2, 0]].ravel())), shape=(len(v), len(v)))
    adj = (adj + adj.T).tocsr()
    degree = np.asarray(adj.sum(axis=1))
    weight = 0.65 * window(v[:, 1], 0.730, 0.750, 0.003)[:, None]
    weight[bottom] = 0
    for _ in range(8):
        v += weight * ((adj @ v) / degree - v)
    # Soften subpixel folds in the eyelids, lips and ear rims.
    for _ in range(2):
        v += 0.29 * (v[:, 1] > 0.760)[:, None] * ((adj @ v) / degree - v)
    # Angle-weighting avoids hard specks on thin triangles in the lips,
    # eyelids and ear rims. Check orientation at the actual export precision.
    v = v.round(6)
    mesh = trimesh.Trimesh(v, f, process=False)
    assert mesh.is_winding_consistent and mesh.euler_number == 1
    # The only open edges must be the matching ring on the torso.
    boundary = mesh.edges_unique[np.bincount(mesh.edges_unique_inverse) == 1]
    assert np.array_equal(np.unique(boundary), bottom)
    assert v[:bottom[0], 1].min() > base[:, 1].max()
    n = mesh.vertex_normals.copy()
    assert np.all(mesh.area_faces > 1e-12)
    assert np.all(np.einsum("ij,ij->i", mesh.face_normals, n[f].mean(axis=1)) > 0)
    blend_collar(layers[SILVER][:2], v, n, base, bottom)
    # Depth zero opts the whole portrait out of both planar charts.
    layers[SILVER].append((v, f, n, np.zeros(len(v))))


def blend_collar(torso, v, n, base, bottom):
    # Both sides of the collar share a smooth normal field.
    pieces = [(p, normal) for p, _, normal, _ in torso] + [(v, n)]
    band = [(p, norm, abs(p[:, 1] - 0.728) < 0.036) for p, norm in pieces]
    samples = np.vstack([p[ind] for p, _, ind in band])
    values = np.vstack([norm[ind] for _, norm, ind in band])
    tree = cKDTree(samples)
    for p, norm, ind in band:
        d, nn = tree.query(p[ind], k=80)
        average = (values[nn] * bell(d, 0, 0.013)[:, :, None]).sum(axis=1)
        mix = window(p[ind, 1], 0.706, 0.743, 0.006)[:, None]
        result = (1 - mix) * norm[ind] + mix * average / np.linalg.norm(average, axis=1, keepdims=True)
        norm[ind] = result / np.linalg.norm(result, axis=1, keepdims=True)
    for p, _, normal, _ in torso:
        border = p[:, 1] > 0.725
        error, ids = cKDTree(base).query(p[border])
        assert error.max() == 0
        shared = n[bottom[ids]] + normal[border]
        n[bottom[ids]] = normal[border] = shared / np.linalg.norm(shared, axis=1, keepdims=True)
    assert np.all(np.linalg.norm(n, axis=1) > 0.999)


def landmarks(layers):
    """Keep the atlas hands and feet in register with the new pose."""
    source = subprocess.check_output(["usdcat", APP / "MuscleAnatomy.usdc"], text=True)
    mesh = source.split('def Xform "Landmarks"')[1]

    def read(key):
        values = mesh.split(f" {key} = [")[1].split("]")[0]
        return np.fromstring(values.replace("(", "").replace(")", ""), sep=",").reshape(-1, 3)

    v = read("points")
    f = read("faceVertexIndices").astype(int)
    keep = v[:, 1] < 0.7
    ids, indices = np.unique(f[keep[f].all(axis=1)].ravel(), return_inverse=True)
    v, f = v[ids], indices.reshape(-1, 3)
    x, y, z = v.T
    hand = (y < 0.20) & (y > -0.50)
    # Turn the palms toward the thighs and relax the fingers.
    palm = bell(y[hand], -0.085, 0.072)
    reach = abs(x[hand]) - (0.306 + 0.012 * palm)
    depth = z[hand] - (0.017 + 0.057 * palm)
    wrist = window(y[hand], 0.009, 0.09, 0.012)
    curl = 0.037 * window(y[hand], -0.20, -0.118, 0.024)
    offset = 0.374 + 0.003 * palm + curl - 0.012 * wrist
    x[hand] = np.sign(x[hand]) * (offset - (0.75 * reach + 0.47 * depth) * (1 - 0.41 * wrist))
    z[hand] = 0.015 + (0.54 * reach - 0.79 * depth) * (1 - 0.38 * wrist)
    z[hand] += 0.006 * bell(y[hand], -0.006, 0.034)
    feet = y < -0.8
    ankle = window(y[feet], -0.922, -0.83, 0.009)
    x[feet] = np.sign(x[feet]) * (0.132 + (abs(x[feet]) - 0.092) * (1 - 0.35 * ankle))
    z[feet] = -0.041 + (z[feet] + 0.041) * (1 - 0.39 * ankle)
    # Subdivide once, then relax the original low-poly silhouette.
    a, b, c = f.T
    edges = np.stack([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]])
    pairs, index = np.unique(np.sort(edges.reshape(-1, 2)), axis=0, return_inverse=True)
    ab, bc, ca = index.reshape(3, -1) + len(v)
    v = np.vstack((v, v[pairs].mean(axis=1)))
    f = np.hstack(([a, ab, ca], [b, bc, ab], [c, ca, bc], [ab, bc, ca])).T
    adj = coo_matrix((np.ones(f.size), (f.ravel(), f[:, [1, 2, 0]].ravel())), shape=(len(v), len(v)))
    adj = adj + adj.T
    degree = np.maximum(1, np.asarray(adj.sum(axis=1)))
    for _ in range(3):
        v = v * 0.58 + 0.42 * (adj @ v) / degree
    # Recheck for zero-area triangles at export precision.
    v = fit("landmarks", v).round(6)
    a, b, c = v[f].transpose(1, 0, 2)
    f = f[np.linalg.norm(np.cross(b - a, c - a), axis=1) > 1e-12]
    used, remap = np.unique(f, return_inverse=True)
    v, f = v[used], remap.reshape(-1, 3)
    n = normals(v, f)
    depth = n[:, 2].copy()
    layers[SILVER].append((v, f, n, depth))


def blend_junctions(layers):
    """Share shading across intersections with the atlas landmarks.
    Only the neutral wrists and ankles can participate. Do not
    smooth over the cut lines of the selectable muscles.
    """
    meshes = layers[SILVER]
    landmarks, _, normals, _ = meshes[-1]
    tree = cKDTree(landmarks)
    for v, _, normal, _ in meshes[:-1]:
        distance, index = tree.query(v)
        near = (distance < 0.018) & (np.sum(normal * normals[index], axis=1) > 0.12)
        if not near.any():
            continue
        weight = ((1 - distance[near] / 0.018) * 0.68)[:, None]
        target = normals[index[near]]
        normal[near] += (target - normal[near]) * weight
        normal[near] /= np.linalg.norm(normal[near], axis=1, keepdims=True)


# The atlas is 1254 px square. The casts are 1236 px tall, from y=10 to 1246.
# Fit the existing 3D sections to anatomical landmarks shared by both views.
# Each station specifies model height, atlas row, original inner/outer extent
# and fitted inner/outer extent in pixels from the centerline.
SPANS = {
    "arms": [
        (0.69, 202, 104, 125, 102, 127),
        (0.666, 212, 85, 136, 77, 125),
        (0.65, 225, 77, 158, 74, 152),
        (0.63, 239, 74, 171, 77, 169),
        (0.60, 255, 95, 187, 93, 178),
        (0.57, 272, 105, 192, 103, 184),
        (0.54, 287, 108, 196, 109, 187),
        (0.50, 309, 114, 195, 115, 187),
        (0.46, 331, 123, 193, 120, 191),
        (0.42, 355, 124, 201, 121, 201),
        (0.37, 383, 134, 211, 129, 205),
        (0.32, 413, 146, 208, 142, 211),
        (0.30, 426, 149, 211, 149, 220),
        (0.26, 449, 156, 226, 155, 231),
        (0.23, 468, 165, 235, 160, 240),
        (0.18, 500, 176, 237, 168, 246),
        (0.14, 527, 185, 239, 183, 249),
        (0.10, 554, 195, 240, 202, 251),
        (0.05, 583, 208, 248, 221, 255),
        (0.03, 597, 210, 251, 223, 260),
        (0.01, 609, 212, 253, 221, 258),
        (-0.02, 626, 215, 254, 216, 258),
    ],
    "legs": [
        (0.13, 533, 0, 116, 0, 106),
        (0.094, 562, 0, 114, 0, 112),
        (0.04, 592, 0, 120, 0, 122),
        (0, 612, 0, 118, 0, 126),
        (-0.045, 636, 0, 118, 0, 132),
        (-0.09, 657, 0, 127, 0, 138),
        (-0.122, 679, 3, 134, 2, 144),
        (-0.15, 701, 5, 130, 5, 146),
        (-0.2, 734, 14, 134, 11, 151),
        (-0.26, 771, 17, 136, 25, 150),
        (-0.32, 809, 25, 134, 36, 142),
        (-0.38, 845, 31, 124, 45, 134),
        (-0.41, 864, 35, 119, 51, 134),
        (-0.445, 887, 41, 115, 58, 138),
        (-0.47, 902, 41, 115, 63, 139),
        (-0.51, 925, 45, 113, 70, 145),
        (-0.55, 948, 46, 124, 66, 155),
        (-0.59, 969, 43, 130, 62, 160),
        (-0.64, 998, 41, 132, 64, 163),
        (-0.70, 1033, 45, 123, 73, 158),
        (-0.75, 1065, 51, 112, 86, 153),
        (-0.80, 1099, 54, 106, 94, 150),
        (-0.85, 1133, 56, 103, 100, 147),
        (-0.90, 1161, 55, 108, 96, 153),
        (-0.93, 1190, 56, 109, 98, 153),
        (-0.98, 1230, 60, 104, 102, 149),
    ],
    "torso": [
        (0.02, 613, 0, 96, 0, 95),
        (0.09, 564, 0, 99, 0, 100),
        (0.122, 543, 0, 109, 0, 107),
        (0.158, 520, 0, 107, 0, 103),
        (0.20, 490, 0, 105, 0, 104),
        (0.262, 447, 0, 101, 0, 97),
        (0.31, 417, 0, 103, 0, 105),
        (0.36, 380, 0, 114, 0, 122),
        (0.40, 349, 0, 122, 0, 128),
        (0.435, 326, 0, 130, 0, 132),
        (0.49, 298, 0, 139, 0, 139),
        (0.58, 249, 0, 138, 0, 137),
        (0.635, 215, 0, 132, 0, 117),
        (0.66, 205, 0, 106, 0, 101),
        (0.68, 189, 0, 79, 0, 76),
        (0.70, 175, 0, 52, 0, 53),
        (0.73, 159, 0, 41, 0, 42),
        (0.78, 129, 0, 40, 0, 42),
        (0.84, 89, 0, 40, 0, 40),
    ],
}


def fit(section, points):
    x, y, _ = points.T
    if section == "landmarks":
        hands = abs(y) < 0.25
        feet = y < -0.8
        x[hands] += np.sign(x[hands]) * (0.018 - 0.012 * window(y[hands], -0.05, 0.0, 0.017))
        x[feet] += np.sign(x[feet]) * (0.070 + 0.004 * bell(y[feet], -0.922, 0.032))
        assert (hands | feet).all()
        rows = np.where(feet, 1246 - 828 * (y + 1), 616 - 716 * y)
    else:
        rows, inner, outer, new_inner, new_outer = curve(y, SPANS[section])
        x[:] = (new_inner + (x * 618 - inner) * (new_outer - new_inner) / (outer - inner)) / 618
    y[:] = (628 - rows) / 618
    return points


def edge_distances(vertices, faces):
    """Clearance to the real cut, before splitting the texture coordinates.
    Welding first avoids bright strokes down a circular loft's join.
    """
    points, index = np.unique(vertices, axis=0, return_inverse=True)
    triangles = index.ravel()[faces]
    edges = np.vstack([triangles[:, [0, 1]], triangles[:, [1, 2]], triangles[:, [2, 0]]])
    edges, counts = np.unique(np.sort(edges, axis=1), axis=0, return_counts=True)
    boundary = points[edges[counts == 1]]
    if not len(boundary):
        return np.ones(len(vertices))
    samples = np.vstack([boundary[:, 0], boundary[:, 1], boundary.mean(axis=1)])
    return np.clip(cKDTree(samples).query(vertices)[0] / 0.032, 0, 1)


def bake_occlusion(layers):
    """Short-range ambient occlusion from nearby, mutually facing triangles.
    Integrate projected solid angles once, not every time the user rotates.
    Use triangle area so denser cuts do not turn into artificial creases.
    """
    faces = np.vstack([v[f] for meshes in layers.values() for v, f, _, _ in meshes])
    centers = faces.mean(axis=1)
    tree = cKDTree(centers)
    a, b, c = faces.transpose(1, 0, 2)
    area_normal = np.cross(b - a, c - a) / 2
    area = np.linalg.norm(area_normal, axis=1)
    result = {}
    for meshes in layers.values():
        for v, _, normal, _ in meshes:
            shade = np.empty(len(v))
            for start in range(0, len(v), 1024):
                batch = slice(start, start + 1024)
                d, index = tree.query(v[batch], k=128)
                direction = (centers[index] - v[batch, None]) / np.maximum(d[..., None], 1e-7)
                incident = np.maximum(0, np.einsum("ijk,ik->ij", direction, normal[batch]) - 0.025)
                solid = -np.einsum("ijk,ijk->ij", area_normal[index], direction)
                weight = np.maximum(solid, 0) / (pi * d * d + area[index])
                shade[batch] = (incident * weight * np.exp(-((d / 0.055) ** 2))).sum(axis=1)
            result[id(v)] = np.clip(shade, 0, 1)
    return result


class SurfaceAtlas:
    """Two UV charts on a full-volume mesh. Duplicate vertices at chart
    boundaries so the rasterizer never interpolates across different views."""

    def __init__(self):
        from PIL import Image
        from scipy.ndimage import distance_transform_edt

        with Image.open(APP / "MuscleSurface.png") as source:
            assert source.size == (1254, 1254)
            # Measure the silhouette without modifying the texture. Keep UVs
            # inside the antialiased edge, including between fingers.
            inside = np.asarray(source.getchannel("A")) > 245
        inset = distance_transform_edt(inside) >= 4
        self.nearest = distance_transform_edt(~inset, return_distances=False, return_indices=True)

    def bind(self, vertices, faces, normal, depth, occlusion, selectable):
        rear = depth[faces].mean(axis=1) < 0
        count = len(vertices)
        chart, indices = np.unique((faces + rear[:, None] * count).ravel(), return_inverse=True)
        ids = chart % count
        v = vertices[ids]
        x = v[:, 0] * 618
        row = 628 - v[:, 1] * 618
        # Follow the slight turn of the rib cage in the front cast.
        front = 379 + 16 * bell(row, 383, 205) * bell(x, 0, 110)
        front += 4 * bell(row, 644, 169) - 7 * bell(row, 1010, 146)
        front -= 6 * window(row, 204, 680, 45) * window(abs(x), 125, 304, 28)
        back = 879 + 2 * bell(row, 691, 300) - 3 * bell(row, 89, 80)
        rear = chart >= count
        col = np.where(rear, back - x, front + x)
        # The hem hangs a little lower behind the legs in the rear chart.
        row = row + rear * window(abs(x), 0, 165, 2) * bell(row, 692, 36) * 13
        col = np.where(rear, np.maximum(col, 636), np.minimum(col, 620))
        py, px = self.nearest[:, row.round().astype(int).clip(0, 1253), col.round().astype(int).clip(0, 1253)]
        uv = (
            np.column_stack(
                (
                    np.where(abs(px - col) > 0.6, px, col) + 0.5,
                    1253.5 - np.where(abs(py - row) > 0.6, py, row),
                )
            )
            / 1254
        )
        assert np.isfinite(uv).all() and ((0 <= uv) & (uv <= 1)).all()
        # Fade both projected charts to zero before the seam. The flank
        # uses the sculpture's actual relief, never a stretched boundary texel.
        coverage = np.clip((abs(depth) - 0.014) / 0.041, 0, 1)
        coverage *= np.clip((abs(normal[:, 2]) - 0.12) / 0.48, 0, 1)
        coverage = coverage[ids] * np.clip(1 - np.hypot(px - col, py - row) / 8, 0, 1)
        coverage = coverage**2 * (3 - 2 * coverage)
        # Keep the projected face off the neck even at oblique angles.
        coverage *= 1 - np.clip((v[:, 1] - 0.653) / 0.058, 0, 1)
        assert not coverage[v[:, 1] > 0.725].any()
        distance = edge_distances(vertices, faces) if selectable else np.ones(count)
        attributes = np.column_stack([coverage, occlusion[ids], distance[ids]])
        return v, indices.reshape(-1, 3), normal[ids], uv, attributes


# The paired landmarks are measured on the muscle bellies, in the same
# chart coordinates as the contours. Positive rows face front, negative rear.
# The build resolves the depth on the actual triangles, never a bounding box.
LANDMARKS = {
    "clavicular_part_of_pectoralis_major": (55, 231),
    "sternocostal_part_of_pectoralis_major": (63, 283),
    "abdominal_part_of_pectoralis_major": (58, 323),
    "rectus_abdominis": (30, 428),
    "external_oblique": (76, 447),
    "clavicular_part_of_deltoid": (127, 259),
    "acromial_part_of_deltoid": (167, 278),
    "spinal_part_of_deltoid": (137, -263),
    "long_head_of_biceps_brachii": (174, 356),
    "short_head_of_biceps_brachii": (149, 359),
    "brachialis": (196, 397),
    "brachioradialis": (210, 462),
    "lateral_head_of_triceps_brachii": (181, -361),
    "long_head_of_triceps_brachii": (149, -351),
    "transverse_part_of_trapezius": (37, -251),
    "latissimus_dorsi": (75, -375),
    "gluteus_maximus": (65, -605),
    "rectus_femoris": (84, 751),
    "vastus_lateralis": (128, 759),
    "vastus_medialis": (63, 830),
    "long_head_of_biceps_femoris": (121, -766),
    "semitendinosus": (74, -754),
    "semimembranosus": (54, -821),
}


def surface_origin(name, vertices, triangles):
    if name not in LANDMARKS:
        return np.zeros(3)
    x, row = LANDMARKS[name]
    side = np.sign(vertices[:, 0].mean())
    xy = np.array([x * side, 628 - abs(row)]) / 618
    a, b, c = vertices[triangles].transpose(1, 0, 2)
    normal = np.cross(b - a, c - a)
    inside = normal[:, 2] * np.sign(row) > 1e-12
    for start, end in ((a, b), (b, c), (c, a)):
        dx, dy = (end - start)[:, :2].T
        px, py = (xy - start[:, :2]).T
        inside &= (dx * py - dy * px) * np.sign(row) >= -1e-12
    assert inside.any(), f"{name}: landmark falls outside the muscle"
    n = normal[inside]
    z = a[inside, 2] + ((a[inside, :2] - xy) * n[:, :2]).sum(axis=1) / n[:, 2]
    return np.r_[xy, z.max() if row > 0 else z.min()].round(6)


def export(layers):
    # Verify the selectable IDs against the actual application contract.
    swift = (APP / "Features/Trends/RecordMuscleHeatmap.swift").read_text().split("enum MuscleMapRegion:")[1]
    ids = dict(re.findall(r'case (\w+) = "(\w+)"', swift.split("var title:")[0]))
    deep = swift.split("static let atlasOnly: Set<Self> = [")[1].split("]")[0]
    expected = set(ids.values()) - {ids[key] for key in re.findall(r"\.(\w+)", deep)}
    assert set(layers) == expected | {SHORTS, SILVER}, set(layers) ^ (expected | {SHORTS, SILVER})
    assert all(len(layers[region]) == 2 for region in expected)
    assert set(LANDMARKS) == expected
    lines = [
        "#usda 1.0",
        "(",
        '    defaultPrim = "Sculpture"',
        "    metersPerUnit = 1.0",
        '    upAxis = "Y"',
        ")",
        'def Xform "Sculpture" {',
    ]

    def vectors(rows):
        assert np.isfinite(rows).all()
        return ",".join(f"({x:.6f},{y:.6f},{z:.6f})" for x, y, z in rows)

    atlas = SurfaceAtlas()
    occlusion = bake_occlusion(layers)
    for name, meshes in sorted(layers.items()):
        lines.append(f'    def Xform "{name}" {{')
        for i, mesh in enumerate(meshes):
            v, f, n, uv, attributes = atlas.bind(*mesh, occlusion[id(mesh[0])], name in expected)
            origin = surface_origin(name, v, f)
            if name in expected:
                # Prefer a broad, outward-facing triangle near the level of
                # the original pin. The app rechecks occlusion for each pose.
                outward = np.clip(n[:, 0] * np.sign(origin[0]), 0, 1)
                score = outward * attributes[:, 2] * bell(v[:, 1], origin[1], 0.075)
                lateral = v[f[score[f].mean(axis=1).argmax()]].mean(axis=0)
                lines += [
                    f'        def Xform "Side{i}" {{',
                    f"            double3 xformOp:translate = {vectors([lateral])}",
                    '            uniform token[] xformOpOrder = ["xformOp:translate"]',
                    "        }",
                ]
            lines += [
                f'        def Mesh "Part{i}" {{',
                '            uniform token subdivisionScheme = "none"',
                f"            double3 xformOp:translate = {vectors([origin])}",
                '            uniform token[] xformOpOrder = ["xformOp:translate"]',
                "            point3f[] points = [" + vectors(v - origin) + "]",
                "            texCoord2f[] primvars:st = ["
                + ",".join(f"({u:.7f},{w:.7f})" for u, w in uv)
                + '] (interpolation = "vertex")',
                "            color3f[] primvars:displayColor = ["
                + vectors(attributes)
                + '] (interpolation = "vertex")',
                "            normal3f[] normals = [" + vectors(n) + '] (interpolation = "vertex")',
                "            int[] faceVertexCounts = [" + ",".join(["3"] * len(f)) + "]",
                "            int[] faceVertexIndices = [" + ",".join(map(str, f.ravel())) + "]",
                "        }",
            ]
        lines.append("    }")
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp) / "Sculpture.usda"
        path.write_text("\n".join(lines + ["}"]) + "\n")
        subprocess.run(["usdcat", path, "-o", APP / "MuscleSculpture.usdc"], check=True)


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("Usage: python3 scripts/build-muscle-sculpture.py /path/to/LeePerrySmith.glb")
    layers = defaultdict(list)
    torso(layers)
    arms(layers)
    legs(layers)
    landmarks(layers)
    blend_junctions(layers)
    portrait(layers, Path(sys.argv[1]))
    export(layers)
