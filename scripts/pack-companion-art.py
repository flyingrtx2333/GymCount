"""Bake Chestnut's joint poses into 5×5 progress atlases.

From the checkout, run with Pillow, NumPy and opencv-python installed.
"""
import argparse
import json
from math import atan2, cos, hypot, pi, sin, sqrt
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw

SIZE = 224
SCALE = 3
UPPER_ARM = 28
FOREARM = 25
THIGH = 26
SHIN = 26
SOURCE = Path("design/training-companion")
CATALOG = Path("GymCount iOS/TrainingArtwork.xcassets")
CLIPS = (
    "bicep_curl", "hammer_curl", "lateral_raise", "front_raise",
    "dumbbell_shoulder_press", "squat", "bulgarian_split_squat", "bench_press",
)


def clean(cell):
    pixels = np.array(cell)
    alpha = pixels[:, :, 3]
    _, labels, stats, _ = cv2.connectedComponentsWithStats((alpha >= 20).astype(np.uint8))
    largest = stats[1:, cv2.CC_STAT_AREA].argmax() + 1
    mask = cv2.dilate((labels == largest).astype(np.uint8), np.ones((3, 3), np.uint8))
    alpha[mask == 0] = 0
    return Image.fromarray(pixels).crop(Image.fromarray(alpha).getbbox())


def read_parts():
    sheet = Image.open(SOURCE / "companion-ceramic.png").convert("RGBA")
    width, height = sheet.size
    names = ("head", "body", "upper", "lower", "thigh", "boot", "paw", "rest", "idle")
    parts = {}
    for index, name in enumerate(names):
        row, column = divmod(index, 3)
        cell = sheet.crop((width * column // 3, height * row // 3,
                           width * (column + 1) // 3, height * (row + 1) // 3))
        parts[name] = clean(cell)
    # Plant the shoes independently of the calf angle.
    boot = parts.pop("boot")
    parts["shin"] = boot.crop((0, round(boot.height * .11), boot.width, round(boot.height * .75)))
    parts["foot"] = boot.crop((0, round(boot.height * .65), boot.width, boot.height))
    parts["foot_left"] = parts["foot"].transpose(Image.Transpose.FLIP_LEFT_RIGHT)
    lower = parts["lower"]
    parts["lower"] = lower.crop((0, round(lower.height * .15), lower.width, round(lower.height * .72)))
    parts["upper_right"] = parts["upper"].transpose(Image.Transpose.FLIP_LEFT_RIGHT)
    parts["head_left"] = parts["head"].transpose(Image.Transpose.FLIP_LEFT_RIGHT)
    parts["bar"] = weight(164, 28, 13)
    parts["dumbbell"] = weight(41, 18, 11)
    return parts


def weight(width, height, plate):
    tile = Image.new("RGBA", (width * SCALE, height * SCALE))
    ink = ImageDraw.Draw(tile)
    ink.rounded_rectangle((plate * SCALE // 2, (height - 4) * SCALE // 2,
                           (width - plate // 2) * SCALE, (height + 4) * SCALE // 2),
                          2 * SCALE, fill="#8c8982")
    for x in (0, width - plate):
        points = ((x + 3, 0), (x + plate - 2, 0), (x + plate - 1, 3),
                  (x + plate - 1, height - 3), (x + plate - 4, height - 1),
                  (x + 2, height - 1), (x, height - 4), (x, 3))
        ink.polygon([(a * SCALE, b * SCALE) for a, b in points], fill="#494947", outline="#282923", width=SCALE)
        ink.line(((x + 3) * SCALE, 2 * SCALE, (x + plate - 4) * SCALE, 2 * SCALE),
                 fill="#85837c", width=SCALE)
    return tile


def joint(root, tip, first, second, bend):
    """Intersect circles around the endpoints to keep both bone lengths fixed."""
    dx, dy = tip[0] - root[0], tip[1] - root[1]
    distance = hypot(dx, dy)
    assert abs(first - second) < distance <= first + second, (root, tip, distance)
    along = (first * first - second * second + distance * distance) / (2 * distance)
    across = bend * sqrt(max(0, first * first - along * along))
    return (root[0] + (dx * along - dy * across) / distance,
            root[1] + (dy * along + dx * across) / distance)


def turn(point, angle):
    x, y = point
    return x * cos(angle) - y * sin(angle), x * sin(angle) + y * cos(angle)


class Frame:
    def __init__(self, parts):
        self.parts = parts
        self.image = Image.new("RGBA", (SIZE * SCALE, SIZE * SCALE))

    def part(self, name, center, width, height, angle=0):
        sprite = self.parts[name].resize((round(width * SCALE), round(height * SCALE)),
                                         Image.Resampling.LANCZOS)
        if angle:
            sprite = sprite.rotate(-angle * 180 / pi, resample=Image.Resampling.BICUBIC, expand=True)
        self.image.alpha_composite(sprite, (round(center[0] * SCALE - sprite.width / 2),
                                            round(center[1] * SCALE - sprite.height / 2)))

    def bone(self, name, start, end, width, top, bottom, offset=0):
        dx, dy = end[0] - start[0], end[1] - start[1]
        length = hypot(dx, dy)
        center = (start[0] + dx * (.5 + offset / length), start[1] + dy * (.5 + offset / length))
        self.part(name, center, width, length + top + bottom, atan2(-dx, dy))

    def arm(self, shoulder, elbow, wrist, weight_angle=None, far=False):
        upper = "upper_right" if far else "upper"
        self.bone(upper, shoulder, elbow, 17 if far else 19, 9, 5, -2)
        self.bone("lower", elbow, wrist, 13 if far else 15, 3, 3)
        if weight_angle is not None:
            self.part("dumbbell", wrist, 39 if far else 42, 17 if far else 19, weight_angle)
            self.grip(wrist, weight_angle)

    def grip(self, wrist, angle=0):
        self.part("paw", wrist, 13, 14, angle)

    def leg(self, hip, ankle, bend, foot_angle=0, left=False):
        knee = joint(hip, ankle, THIGH, SHIN, bend)
        self.bone("thigh", hip, knee, 19, 7, 6, -.5)
        self.bone("shin", knee, ankle, 17, 3, 4, .5)
        self.part("foot_left" if left else "foot", ankle, 24, 17, foot_angle)

    def platform(self, bounds, radius, color):
        ImageDraw.Draw(self.image).rounded_rectangle(
            tuple(round(value * SCALE) for value in bounds), radius * SCALE, fill=color)


def standing(frame, clip, progress):
    p = progress
    split = clip == "bulgarian_split_squat"
    squat = clip == "squat"
    front = clip == "front_raise"
    depth = p if squat or split else 0
    lean = -.20 * depth if squat or split else (-.08 if front else 0)
    center = (138 if front else (114 if split else 112), 123 + 23 * depth)

    def body_point(x, y):
        dx, dy = turn((x, y), lean)
        return center[0] + dx, center[1] + dy

    if split:
        frame.platform((149, 178, 205, 188), 5, "#474945")
        frame.platform((154, 186, 162, 206), 3, "#2d302e")
        frame.platform((194, 186, 202, 206), 3, "#2d302e")
        frame.leg(body_point(12, 30), (165, 172), 1, -.28, left=True)
        frame.leg(body_point(-12, 30), (80, 200), 1, left=True)
    else:
        left = 117 if front else 87
        right = 152 if front else 137
        frame.leg(body_point(12, 30), (right, 203), -1, left=front)
        frame.leg(body_point(-12, 30), (left, 203), 1, left=True)

    def arm(side, far=False):
        if front:
            shoulder = body_point(-3 if far else -21, -27 if far else -22)
        else:
            shoulder = body_point(side * 23, -28)
        sx, sy = shoulder
        if squat:
            wrist = body_point(side * 53, -31)
            elbow = joint(shoulder, wrist, UPPER_ARM, FOREARM, -side)
            weight_angle = None
        elif clip == "dumbbell_shoulder_press":
            wrist = (sx + side * (15 + 9 * sin(pi * p)), sy + 5 - 62 * p)
            elbow = joint(shoulder, wrist, 33, 27, side)
            weight_angle = side * .09
        else:
            if clip in ("bicep_curl", "hammer_curl"):
                elbow = (sx + side * 3, sy + sqrt(UPPER_ARM ** 2 - 9))
                flex = .12 + 2.86 * p
                # Face-on projection of elbow flexion. The middle of the arc
                # comes forward toward the viewer, with little sideways travel.
                wrist = (elbow[0] + side * (2 + 10 * sin(flex)), elbow[1] + FOREARM * cos(flex))
                weight_angle = side * (-.27 + .32 * p) if clip == "bicep_curl" else side * (1.22 - .08 * p)
                frame.arm(shoulder, elbow, wrist, weight_angle, far)
                return wrist
            elif clip == "lateral_raise":
                upper_angle, lower_angle = .12 + 1.48 * p, .18 + 1.29 * p
                weight_angle = side * (.07 - 1.14 * p)
            elif front:
                upper_angle, lower_angle = .13 + 1.28 * p, .16 + 1.44 * p
                weight_angle = .38 + .28 * p if far else .12 + .14 * p
            else:
                upper_angle, lower_angle, weight_angle = .04, .12, side * .20
            direction = -1 if front else side
            elbow = (sx + direction * UPPER_ARM * sin(upper_angle), sy + UPPER_ARM * cos(upper_angle))
            wrist = (elbow[0] + direction * FOREARM * sin(lower_angle),
                     elbow[1] + FOREARM * cos(lower_angle))
        frame.arm(shoulder, elbow, wrist, weight_angle, far)
        return wrist

    if squat:
        left, right = arm(-1), arm(1, True)
        frame.part("bar", body_point(0, -31), 144, 25, lean)
        frame.grip(left, lean)
        frame.grip(right, lean)
    frame.part("body", center, 51, 81, lean)
    if front:
        arm(1, True)
    head_turn = lean + (.035 if front else -.035) * p
    frame.part("head_left" if front else "head", body_point(-4 if front else 0, -64), 71, 67, head_turn)
    if not squat:
        arm(-1)
        if not front:
            arm(1, True)


def bench(frame, p):
    frame.platform((30, 164, 170, 177), 5, "#474945")
    frame.platform((56, 175, 64, 206), 3, "#2d302e")
    frame.platform((148, 175, 157, 206), 3, "#2d302e")
    frame.leg((147, 153), (182, 188), -1)
    frame.leg((141, 159), (166, 202), -1)
    frame.part("body", (109, 143), 49, 78, -pi / 2)
    frame.part("head", (49, 138), 59, 56, -.93)
    bar_y = 84 + 38 * p
    grip_x = 115
    for side in (-1, 1):
        shoulder = (110 + 16 * side, 133)
        wrist = (grip_x + 29 * side, bar_y)
        elbow = joint(shoulder, wrist, UPPER_ARM, FOREARM, side)
        frame.arm(shoulder, elbow, wrist, far=side == 1)
    frame.part("bar", (grip_x, bar_y), 108, 23)
    for side in (-1, 1):
        frame.grip((grip_x + 29 * side, bar_y))


def pose(parts, clip, p):
    frame = Frame(parts)
    if clip == "bench_press":
        bench(frame, p)
    else:
        standing(frame, clip, p)
    result = frame.image.resize((SIZE, SIZE), Image.Resampling.LANCZOS)
    x0, y0, x1, y1 = result.getchannel("A").point(lambda value: 255 if value > 16 else 0).getbbox()
    assert 0 < x0 < x1 < SIZE and 0 < y0 < y1 < SIZE, (clip, p, (x0, y0, x1, y1))
    return result


def breathing(sprite, step, height_limit):
    scale = min(196 / sprite.width, height_limit / sprite.height)
    height = round(sprite.height * scale * (1 - .010 * (1 - cos(step * pi / 8))))
    width = round(sprite.width * scale)
    image = Image.new("RGBA", (SIZE, SIZE))
    image.alpha_composite(sprite.resize((width, height), Image.Resampling.LANCZOS),
                          ((SIZE - width) // 2, 211 - height))
    return image


def write(clip, frames):
    atlas = Image.new("RGBA", (5 * SIZE, 5 * SIZE))
    for index, frame in enumerate(frames):
        atlas.alpha_composite(frame, ((index % 5) * SIZE, (index // 5) * SIZE))
    target = CATALOG / ("CompanionStudio-" + clip + ".dataset")
    target.mkdir(exist_ok=True)
    atlas.save(target / "atlas.webp", "WEBP", quality=94, method=5, alpha_quality=100)
    metadata = {"data": [{"filename": "atlas.webp", "idiom": "universal"}],
                "info": {"author": "xcode", "version": 1}}
    (target / "Contents.json").write_text(json.dumps(metadata, indent=2) + "\n")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--preview", type=Path, help="Write a pose grid in place of the atlases.")
    args = parser.parse_args()
    parts = read_parts()
    if args.preview:
        grid = Image.new("RGB", (SIZE * 5, SIZE * len(CLIPS)), "#1a1a22")
        labels = ImageDraw.Draw(grid)
        for row, clip in enumerate(CLIPS):
            for column in range(5):
                image = pose(parts, clip, column / 4)
                grid.paste(image, (column * SIZE, row * SIZE), image)
            labels.text((8, row * SIZE + 5), clip, fill="white")
        grid.save(args.preview)
        return
    for clip in CLIPS:
        write(clip, [pose(parts, clip, step / 24) for step in range(25)])
    for clip, height in (("idle", 202), ("rest", 171)):
        write(clip, [breathing(parts[clip], step, height) for step in range(17)])
    breathing(parts["idle"], 0, 202).save(CATALOG / "TrainingCompanion-idle.imageset" / "sprite.png")


if __name__ == "__main__":
    main()
