"""Composite the arms of the matched pose sheets onto a stationary body."""

from pathlib import Path

import cv2
import numpy as np
from PIL import Image


def polygon(size, points):
    mask = np.zeros((size, size), np.uint8)
    cv2.fillPoly(mask, [np.int32(points)], 255, lineType=cv2.LINE_AA)
    return mask


def cut(image, matte):
    return image * (matte.astype(np.float32)[:, :, None] / 255)


def over(front, back):
    return front + (1 - front[:, :, 3:]) * back


def transform(image, start, end, target_start, target_end, margin=0):
    # Project a limb along its new axis, preserving its width even in foreshortened views.
    def axes(a, b):
        v = np.subtract(b, a)
        normal = np.array([-v[1], v[0]]) / np.linalg.norm(v)
        return np.column_stack([v, normal])

    linear = axes(target_start, target_end) @ np.linalg.inv(axes(start, end))
    matrix = np.column_stack([linear, np.asarray(target_start) - linear @ start])
    matrix[0, 2] += margin
    return cv2.warpAffine(
        image,
        matrix,
        (image.shape[1] + 2 * margin, image.shape[0]),
        flags=cv2.INTER_LINEAR,
    )


def mix(a, b, t):
    return (1 - t) * np.asarray(a) + t * np.asarray(b)


# Landmarks in each elevated-view panel, in shoulder, elbow, grip order.
RAISE_JOINTS = np.array(
    [
        [[(214, 239), (195, 349), (170, 507)], [(416, 239), (427, 352), (454, 509)]],
        [[(213, 231), (159, 319), (92, 462)], [(418, 231), (470, 319), (535, 467)]],
        [[(215, 224), (132, 287), (56, 394)], [(418, 224), (487, 289), (567, 402)]],
        [[(215, 213), (130, 254), (58, 324)], [(422, 213), (509, 257), (574, 332)]],
    ],
    dtype=float,
)


def raise_layers(poses):
    size = poses[0].shape[0]
    proximal = [
        [(217, 191), (248, 209), (243, 239), (230, 269)],
        [(219, 187), (251, 204), (248, 232), (224, 263)],
        [(223, 174), (254, 199), (249, 224), (220, 246)],
        [(225, 171), (256, 195), (253, 218), (219, 239)],
    ]
    gap = [
        [(236, 298), (233, 350), (204, 454), (209, 507), (223, 542), (223, 575)],
        [(224, 289), (201, 339), (165, 402), (142, 540)],
        [(217, 268), (181, 314), (129, 365), (99, 467)],
        [(212, 250), (182, 279), (139, 313), (103, 381)],
    ]
    hips = [
        [(237, 310), (230, 372), (204, 454), (209, 507), (223, 542), (223, 575)],
        [(234, 300), (210, 327), (184, 394), (176, 480), (180, 551)],
        [(220, 271), (206, 306), (169, 350), (146, 430), (150, 560)],
        [(213, 260), (186, 287), (150, 323), (126, 400), (138, 552)],
    ]
    bodies, arms = [], []
    for pose, root, outline, inner in zip(poses, proximal, gap, hips):
        # Keep each shoulder attached to its own trunk while rotating the arm.
        trunk = (
            [(165, 0), (164, 164)]
            + [(x - 6, y) for x, y in root]
            + inner
            + [(130, 625)]
        )
        matte = polygon(size, trunk + [(630 - x, y) for x, y in reversed(trunk)])
        bodies.append(cut(pose, matte))
        edge = [(0, 145), (189, 163)] + root + outline + [(0, 585)]
        arms.append(
            [
                cut(pose, polygon(size, points))
                for points in [edge, [(630 - x, y) for x, y in edge]]
            ]
        )
    return bodies, arms


def projected_direction(elevation, forward, side):
    # Orthographic front camera pitched down 38 degrees. Forward travel in the
    # horizontal plane projects down the page, even at anatomical shoulder height.
    beta, alpha, pitch = np.deg2rad([elevation, forward, 38])
    x = (-1 if side == 0 else 1) * np.sin(beta) * np.cos(alpha)
    y = np.cos(beta) * np.cos(pitch) + np.sin(beta) * np.sin(alpha) * np.sin(pitch)
    vector = np.array([x, y])
    return vector / np.linalg.norm(vector)


def raise_sample(data, j, t):
    bodies, arms = data
    margin = 40
    body = mix(bodies[j], bodies[j + 1], t)
    frame = cv2.copyMakeBorder(body, 0, 0, margin, margin, cv2.BORDER_CONSTANT)
    yy, xx = np.ogrid[: body.shape[0], -margin : body.shape[1] + margin]
    elevation = mix([7, 31, 59][j], [31, 59, 87][j], t)
    for side in (0, 1):
        a, b = RAISE_JOINTS[j : j + 2, side]
        shoulder = mix(a[0], b[0], t)
        length = mix(
            np.linalg.norm(np.diff(a, axis=0), axis=1),
            np.linalg.norm(np.diff(b, axis=0), axis=1),
            t,
        )
        upper = projected_direction(elevation, 25, side)
        lower = projected_direction(max(3, elevation - 3), 37, side)
        elbow = shoulder + upper * length[0]
        grip = elbow + lower * length[1]
        axis = (upper + lower) / np.linalg.norm(upper + lower)
        weight = np.clip(
            0.5 + ((xx - elbow[0]) * axis[0] + (yy - elbow[1]) * axis[1]) / 26, 0, 1
        )
        weight = weight.astype(np.float32)[:, :, None]

        def place(texture, joints):
            sh, el, hand = joints
            humerus = transform(texture, sh, el, shoulder, elbow, margin)
            forearm = transform(texture, el, hand, elbow, grip, margin)
            return humerus * (1 - weight) + forearm * weight

        frame = over(
            mix(place(arms[j][side], a), place(arms[j + 1][side], b), t), frame
        )
    return frame


# Left and right refer to the image. Each tuple defines the two plate centres,
# elbow and wrist in the same local coordinate system across the four poses.
CURL = [
    [
        ((150, 520), (240, 517), (202, 336), (193, 490)),
        ((421, 516), (492, 514), (394, 334), (451, 489)),
    ],
    [
        ((191, 425), (281, 431), (202, 338), (230, 402)),
        ((446, 429), (517, 426), (399, 337), (466, 402)),
    ],
    [
        ((217, 351), (313, 351), (202, 340), (251, 341)),
        ((442, 351), (522, 345), (397, 342), (471, 338)),
    ],
    [
        ((216, 211), (302, 221), (205, 346), (257, 240)),
        ((421, 222), (492, 213), (407, 348), (453, 240)),
    ],
]


def bell_mask(image, left, right):
    # The silhouette has two elliptical stacks and an exposed grip and hand.
    size = image.shape[0]
    lx, ly = left
    rx, ry = right
    matte = polygon(
        size,
        [
            (lx, ly - 13),
            (lx + 23, ly - 21),
            (rx - 27, ry - 20),
            (rx, ry - 9),
            (rx, ry + 10),
            (rx - 27, ry + 19),
            (lx + 31, ly + 22),
            (lx, ly + 12),
        ],
    )
    for center in (left, right):
        cv2.ellipse(matte, center, (34, 43), 0, 0, 360, 255, -1, cv2.LINE_AA)
    # Move the edge onto the painted contour where a plate crosses skin or clothing.
    kernel = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (11, 11))
    hint = np.zeros(matte.shape, np.uint8)
    hint[cv2.dilate(matte, kernel) > 0] = cv2.GC_PR_BGD
    hint[matte > 127] = cv2.GC_PR_FGD
    hint[cv2.erode(matte, kernel) > 127] = cv2.GC_FGD
    hint[image[:, :, 3] < 0.1] = cv2.GC_BGD
    color = (image[:, :, :3] * 255).astype(np.uint8)
    models = [np.zeros((1, 65), np.float64) for _ in range(2)]
    cv2.grabCut(color, hint, None, *models, 3, cv2.GC_INIT_WITH_MASK)
    return cv2.GaussianBlur(((hint & 1) * 255).astype(np.uint8), (3, 3), 0.6)


def curl_layers(poses):
    size = poses[0].shape[0]
    # Preserve the original upper arms down to the elbows. The flexed pose supplies
    # the unobstructed shorts where the resting dumbbells would otherwise remain.
    top = poses[0].copy()
    top[319:] = 0
    matte = polygon(
        size,
        [
            (244, 294),
            (344, 276),
            (376, 298),
            (385, 373),
            (392, 389),
            (241, 389),
            (247, 364),
        ],
    )
    for c, axes in [((204, 315), (28, 40)), ((396, 316), (19, 34))]:
        cv2.ellipse(matte, c, axes, 0, 0, 360, 255, -1, cv2.LINE_AA)
    middle = cut(poses[0], matte)
    body = over(top, middle)
    bottom = poses[3].copy()
    bottom[:378] = 0
    body = over(bottom, body)
    arms, bells = [], []
    for pose, sides in zip(poses, CURL):
        frame_arms, frame_bells = [], []
        for l, r, e, w in sides:
            e, w = np.array(e), np.array(w)
            axis = (w - e) / np.linalg.norm(w - e)
            n = np.array([-axis[1], axis[0]])
            mid = mix(e, w, 0.34)
            outline = [
                e - axis * 17 + n * 15,
                mid + n * 26,
                w + n * 16,
                w + axis * 14,
                w - n * 16,
                mid - n * 25,
                e - axis * 17 - n * 17,
                e - axis * 21,
            ]
            arm = cut(pose, polygon(size, outline))
            bell = cut(pose, bell_mask(pose, l, r))
            frame_arms.append(arm)
            frame_bells.append(bell)
        arms.append(frame_arms)
        bells.append(frame_bells)
    return body, arms, bells


def curl_sample(data, j, t):
    body, arms, bells = data
    frame = body.copy()
    for side in (1, 0):
        l, r, e, w = CURL[j][side]
        l2, r2, e2, w2 = CURL[j + 1][side]
        elbow, wrist = mix(e, e2, t), mix(w, w2, t)
        forearm = mix(
            transform(arms[j][side], e, w, elbow, wrist),
            transform(arms[j + 1][side], e2, w2, elbow, wrist),
            t,
        )
        # Both plate centres and the hand move together, with a small perspective change.
        left, right = mix(l, l2, t), mix(r, r2, t)
        weight = mix(
            transform(bells[j][side], l, r, left, right),
            transform(bells[j + 1][side], l2, r2, left, right),
            t,
        )
        frame = over(weight, over(forearm, frame))
    return frame


def render_keyframes(path: Path, half: int):
    if path.stem not in {"lateral_raise", "bicep_curl"}:
        raise ValueError(f"No joint layout for {path.stem}")
    is_raise = path.stem == "lateral_raise"
    dx, dy, size = (630, 622, 630) if is_raise else (583, 632, 620)
    sheet = Image.open(path).convert("RGBA")
    poses = []
    for i in range(4):
        x, y = i % 2 * dx, i // 2 * dy
        pose = np.asarray(sheet.crop((x, y, x + size, y + size)), np.float32) / 255
        pose[:, :, :3] *= pose[:, :, 3:]
        poses.append(pose)
    data, sample = (
        (raise_layers(poses), raise_sample)
        if is_raise
        else (curl_layers(poses), curl_sample)
    )
    # At each endpoint the source drawing captures contact and occlusion exactly.
    # Restore its edge detail as the moving parts settle into that pose.
    residuals = (
        [pose - sample(data, min(i, 2), float(i == 3)) for i, pose in enumerate(poses)]
        if not is_raise
        else []
    )
    frames = []
    for i in range(half + 1):
        phase = 1.5 * (1 - np.cos(np.pi * i / half))
        j = min(int(phase), 2)
        t = phase - j
        image = sample(data, j, t)
        if residuals:
            image += (1 - t) ** 5 * residuals[j] + t**5 * residuals[j + 1]
        image = image.clip(0, 1)
        image[:, :, :3] /= np.maximum(image[:, :, 3:], 1e-6)
        frames.append(Image.fromarray((image.clip(0, 1) * 255).astype(np.uint8)))
    return frames
