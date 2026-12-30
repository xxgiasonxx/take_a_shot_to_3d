import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw


def _rotate(verts: np.ndarray, yaw_deg: float, pitch_deg: float) -> np.ndarray:
    yaw = math.radians(yaw_deg)
    pitch = math.radians(pitch_deg)
    cy, sy = math.cos(yaw), math.sin(yaw)
    cp, sp = math.cos(pitch), math.sin(pitch)
    x, y, z = verts[:, 0], verts[:, 1], verts[:, 2]
    x1 = x * cy + z * sy
    z1 = -x * sy + z * cy
    y2 = y * cp - z1 * sp
    z2 = y * sp + z1 * cp
    return np.stack([x1, y2, z2], axis=1)


def _render_one(verts: np.ndarray, faces: np.ndarray, colors: np.ndarray, yaw: float, pitch: float, size: int) -> Image.Image:
    v = _rotate(verts, yaw, pitch)
    center = (v.max(axis=0) + v.min(axis=0)) / 2.0
    v = v - center
    extent = max(float(np.abs(v).max()), 1e-6)
    scale = size * 0.42 / extent
    sx = v[:, 0] * scale + size * 0.5
    sy = size * 0.5 - v[:, 1] * scale
    depth = v[:, 2]
    pts = np.stack([sx, sy], axis=1)

    tri = v[faces]
    normals = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])
    nlen = np.linalg.norm(normals, axis=1, keepdims=True)
    normals = normals / np.maximum(nlen, 1e-9)
    light = np.array([0.35, 0.55, 0.75], dtype=np.float32)
    light = light / np.linalg.norm(light)
    shade = 0.32 + 0.68 * np.abs(normals @ light)

    tri_colors = colors[faces].mean(axis=1)
    tri_colors = np.clip(tri_colors * shade[:, None], 0.0, 1.0)
    face_depth = depth[faces].mean(axis=1)
    order = np.argsort(face_depth)

    img = Image.new("RGB", (size, size), (236, 238, 242))
    draw = ImageDraw.Draw(img)
    for fi in order:
        rgb = tuple(int(c * 255.0) for c in tri_colors[fi])
        poly = [tuple(pts[vi]) for vi in faces[fi]]
        draw.polygon(poly, fill=rgb)
    return img


def render_contact_sheet(vertices: np.ndarray, faces: np.ndarray, colors: np.ndarray, out_path: str, size: int = 512) -> None:
    views = [(0.0, 15.0), (90.0, 15.0), (180.0, 15.0), (270.0, 15.0)]
    tiles = [_render_one(vertices, faces, colors, yaw, pitch, size) for yaw, pitch in views]
    sheet = Image.new("RGB", (size * 2, size * 2), (236, 238, 242))
    for i, tile in enumerate(tiles):
        sheet.paste(tile, ((i % 2) * size, (i // 2) * size))
    sheet.save(out_path)
