#!/usr/bin/env python3
"""Makes game/turrets/smoke.webp from the smoke of the game (models/fx/volumes.png, book 1: 16 frames of a puff). The atlas has the form of the marks
(4 x 4 tiles, colour and alpha), so the smoke of a broken turret goes through the material of the bullet marks (game/fx/mark.gdshader), whose
pipeline each frame has. A tile is one moment of the life: the alpha grows in the first tiles and is gone in the last one.

  python3 tools/turret_smoke.py        needs numpy and Pillow
"""
import os

import numpy as np
from PIL import Image, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SIDE, EDGE = 128, 6
DARK, LIGHT = np.array([0.055, 0.052, 0.05]), np.array([0.21, 0.2, 0.19])      # linear: burnt rubber and oil
MOST = 0.5


def main():
    book = Image.open(os.path.join(ROOT, 'models/fx/volumes.png')).convert('RGB')
    out = np.zeros((4 * SIDE, 4 * SIDE, 4))
    y, x = np.mgrid[0:SIDE, 0:SIDE] + 0.5
    rim = np.clip((SIDE / 2 - EDGE - np.hypot(x - SIDE / 2, y - SIDE / 2)) / 18, 0, 1)      # no hard edge where the gas left its box
    for i in range(16):
        f = 8 + i // 2                                     # the torn frames; the first ones are two balls
        cell = book.crop((f % 4 * 256, 1024 + f // 4 * 256, f % 4 * 256 + 256, 1280 + f // 4 * 256))
        # the puff in the middle of its tile and always as large: the particle grows by itself
        a = np.asarray(cell).astype(float) / 255
        alpha = a[..., 2] ** 2
        ys, xs = np.nonzero(alpha > 0.03)
        half = max(ys.max() - ys.min(), xs.max() - xs.min()) / 2 * 1.08
        cy, cx = (ys.max() + ys.min()) / 2, (xs.max() + xs.min()) / 2
        cell = cell.transform((SIDE, SIDE), Image.EXTENT, (cx - half, cy - half, cx + half, cy + half), Image.BICUBIC).filter(ImageFilter.GaussianBlur(4.5))
        a = (np.asarray(cell).astype(float) / 255) ** 2
        alpha, lit = a[..., 2], np.clip(a[..., 1] / np.maximum(a[..., 2], 0.02), 0, 1)
        life = (i + 0.5) / 16
        color = DARK + (LIGHT - DARK) * lit[..., None]
        tile = out[i // 4 * SIDE:(i // 4 + 1) * SIDE, i % 4 * SIDE:(i % 4 + 1) * SIDE]
        tile[..., :3] = np.where(color <= 0.0031308, color * 12.92, 1.055 * color ** (1 / 2.4) - 0.055)
        tile[..., 3] = alpha * rim * MOST * min(1, life / 0.12) * (1 - life) ** 1.3
    path = os.path.join(ROOT, 'game/turrets/smoke.webp')
    Image.fromarray((out * 255 + 0.5).astype(np.uint8), 'RGBA').save(path, quality=88, exact=True)
    print(f'{os.path.getsize(path)} bytes in {os.path.relpath(path, ROOT)}')


if __name__ == '__main__':
    main()
