#!/usr/bin/env python3
"""Compare two ordered jaw contours in eye-distance units. See references/face.md."""
import argparse
import json
import math
from pathlib import Path


def point(p):
    x, y = p
    if not (math.isfinite(x) and math.isfinite(y)):
        raise ValueError("non-finite landmark")
    return complex(x, y)


def align(row, name):
    a, b = map(point, row[name])
    if a.real >= b.real:
        raise ValueError(f"{name}: supply distinct anchors from image left to right")

    def local(p):
        return (point(p) - (a + b) / 2) / (b - a)

    path = [local(p) for p in row[name + "Path"]]
    if len(path) < 3 or path[0].real >= path[-1].real:
        raise ValueError(f"{name}: trace from the image-left cheek around the chin to image right")
    bottom = max(p.imag for p in path)
    if bottom <= max(path[0].imag, path[-1].imag):
        raise ValueError(f"{name}: chin or cheek is missing")
    tips = [p.real for p in path if math.isclose(p.imag, bottom, abs_tol=1e-9)]
    chin = complex((min(tips) + max(tips)) / 2, bottom)
    mouth = local(row[name + "Mouth"]) if name + "Mouth" in row else None
    return path, chin, mouth


def section(path, y):
    # Half-open segments count a shared vertex once. Reject unsupported cuts.
    hits = []
    for a, b in zip(path, path[1:]):
        if min(a.imag, b.imag) <= y < max(a.imag, b.imag):
            t = (y - a.imag) / (b.imag - a.imag)
            hits.append(a.real + t * (b.real - a.real))
    if len(hits) != 2 or hits[0] >= hits[1]:
        raise ValueError(f"unclear or missing outline at y={y:.4f}, check trace and crop")
    return hits[0], hits[1], hits[1] - hits[0]


def compare(row):
    ref, chin, lip = align(row, "ref")
    mesh, other, mouth = align(row, "mesh")
    if lip is None or not 0 < lip.imag < chin.imag:
        raise ValueError("refMouth must be below the eyes and above the chin")
    samples = {}
    for label, fraction in (("mouth", 0), ("halfway", 0.5), ("lower", 0.75)):
        y = lip.imag + fraction * (chin.imag - lip.imag)
        a, b, width = section(ref, y)
        x, z, measured = section(mesh, y)
        samples[label] = {
            "y": y, "reference_width": width, "mesh_width": measured,
            "width_error_percent": 100 * (measured / width - 1),
            "left_dx": x - a, "right_dx": z - b,
        }
    result = {"at": row.get("at"), "sections": samples,
              "chin_delta": [other.real - chin.real, other.imag - chin.imag]}
    if mouth is not None:
        result["mouth_delta"] = [mouth.real - lip.real, mouth.imag - lip.imag]
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("landmarks", type=Path, help="JSON array of paired traces")
    args = parser.parse_args()
    try:
        rows = json.loads(args.landmarks.read_text(encoding="utf-8"))
        if not isinstance(rows, list) or not rows:
            raise ValueError("expected a nonempty array")
        results = [compare(row) for row in rows]
        print(json.dumps(results, indent=2, ensure_ascii=False, allow_nan=False))
    except (OSError, KeyError, TypeError, ValueError, OverflowError) as error:
        parser.error(str(error))


if __name__ == "__main__":
    main()
