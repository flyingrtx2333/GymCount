"""Interpolate the six registered poses of an anatomical exercise illustration."""
import cv2
import numpy as np
from PIL import Image


def atlas_frames(path, half):
    sheet = Image.open(path).convert("RGBA")
    width = sheet.width // 3
    if sheet.size != (3 * width, 2 * width):
        raise ValueError(f"Expected six square poses in {path}")
    poses = []
    for i in range(6):
        x, y = i % 3 * width, i // 3 * width
        pose = np.asarray(sheet.crop((x, y, x + width, y + width)), np.float32) / 255
        pose[:, :, :3] *= pose[:, :, 3:]
        poses.append(pose)
    # Include each authored pose exactly once in the outward half of the loop.
    ticks = np.rint(np.linspace(0, half, len(poses))).astype(int)
    flow = cv2.DISOpticalFlow_create(cv2.DISOPTICAL_FLOW_PRESET_MEDIUM)
    flow.setFinestScale(0)
    grid = np.dstack(np.meshgrid(np.arange(width), np.arange(width))).astype(np.float32)

    def guide(pose):
        luma = cv2.cvtColor(pose[:, :, :3], cv2.COLOR_RGB2GRAY)
        return np.uint8(np.clip((luma + .18 * (1 - pose[:, :, 3])) * 255, 0, 255))

    def warp(pose, field, fraction):
        # Invert the forward displacement at the intermediate pixel, including
        # fast hands/weights which may travel farther than their own width.
        inverse = grid - fraction * field
        for _ in range(2):
            delta = cv2.remap(field, inverse, None, cv2.INTER_LINEAR, borderMode=cv2.BORDER_REPLICATE)
            inverse = grid - fraction * delta
        return cv2.remap(pose, inverse, None, cv2.INTER_LINEAR)

    def image(pose):
        rgb = pose.copy()
        rgb[:, :, :3] /= np.maximum(rgb[:, :, 3:], 1 / 255)
        return Image.fromarray(np.uint8(np.clip(rgb * 255 + .5, 0, 255)))

    frames = [image(poses[0])]
    for j, (a, b) in enumerate(zip(poses, poses[1:])):
        a_gray, b_gray = guide(a), guide(b)
        forward = flow.calc(a_gray, b_gray, None)
        backward = flow.calc(b_gray, a_gray, None)
        steps = ticks[j + 1] - ticks[j]
        for k in range(1, steps):
            t = float(k / steps)
            left, right = warp(a, forward, t), warp(b, backward, 1 - t)
            tween = left * (1 - t) + right * t
            # Optical flow can streak an isolated weight outside the framing
            # of both illustrations. Preserve the shared transparent gutter.
            visible = np.maximum(a[:, :, 3], b[:, :, 3]) > .12
            y, x = np.where(visible)
            tween[:max(0, y.min() - 2)] = 0
            tween[y.max() + 3:] = 0
            tween[:, :max(0, x.min() - 2)] = 0
            tween[:, x.max() + 3:] = 0
            frames.append(image(tween))
        frames.append(image(b))
    return frames
