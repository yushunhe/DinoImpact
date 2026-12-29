#!/usr/bin/env python3
"""Draw 24-unit floodplain patches with fine foliage over coarse ground pixels."""
from pathlib import Path
from random import Random

import numpy as np
from PIL import Image, ImageDraw

from floodplain_flora import colonies, understory

OUT = Path(__file__).resolve().parents[2] / "Assets/Resources/Dino"
SIZE = 384
Y, X = np.mgrid[:SIZE, :SIZE] - SIZE // 2


def field(rng, nx, ny):
    grid = rng.uniform(-1, 1, (ny, nx)).astype('f')
    return np.asarray(Image.fromarray(grid).resize((SIZE, SIZE), Image.Resampling.BICUBIC))


def ground(index):
    rng = np.random.default_rng(8237 + index)
    fine = field(rng, 105, 160)
    moss = field(rng, 19, 23) + .35 * field(rng, 48, 63)
    # Bend each pool around a sandbar, then break up the high water line.
    bend = 35 * np.sin(Y / 45 + index * 1.6)
    u = X + bend * .6 + field(rng, 7, 6) * 29
    v = Y + 19 * np.cos(X / 50 + index) + field(rng, 6, 7) * 20
    width, height = [(98, 96), (117, 74), (91, 107), (106, 87)][index]
    shore = (np.hypot(u / width, v / height) - 1) * 95 + 9 * moss + fine * 3
    if index == 1:
        shore = np.maximum(shore, 30 - np.hypot(X + 25, Y - 34) + moss * 7)
    edge = np.hypot(X, Y) + 18 * field(rng, 8, 8) + moss * 8 + fine * 5
    alpha = np.clip((181 - edge) / 34, 0, 1)
    shore = np.maximum(shore, edge - 137)

    # Damp silt, peach sand, then moss fading into the underlying meadow.
    bank = shore + 11 * field(rng, 9, 10) + 5 * moss
    tones = [(-20, '6e7256'), (0, '817656'), (10, 'ad8b6d'), (18, 'b5987b'),
             (29, '99855e'), (37, '7e7945'), (53, '657840'), (75, '456135')]
    colors = np.array([list(bytes.fromhex(c)) for _, c in tones])
    land = np.stack([np.interp(bank, [t for t, _ in tones], c) for c in colors.T], axis=-1)
    land += (moss * 9 + fine * 7 + field(rng, 23, 86) * 6)[..., None]
    land[(shore >= 0) & (shore < 2)] *= .73

    # Ripples break up reflections of sky and the tall forest on the far bank.
    ripples = field(rng, 23, 165)
    sky = field(rng, 6, 7) + .22 * ripples
    wavex = (X + np.rint(ripples * 4 + fine * 1.5) + SIZE // 2).astype(int) % SIZE
    trees = field(rng, 67, 4)[Y + SIZE // 2, wavex]
    intensity = np.clip(.54 + .32 * sky + .16 * trees, 0, 1)[..., None]
    water = [41, 79, 76] + intensity * [74, 85, 96]
    shallow = np.clip(1 + shore / 26 + moss * .16, 0, 1)[..., None]
    water = water * (1 - shallow) + shallow * [125, 134, 77]
    water[shore > -2] += [27, 23, 19]
    rgb = np.where((shore < 0)[..., None], water, land)
    rgba = np.dstack((np.round(rgb / 4) * 4, np.round(alpha * 255))).astype('uint8')
    return Image.fromarray(rgba), shore


def stump(draw, x, y, scale, flip, rng):
    """A hollow snag with fluted roots, a broken crown and moss on its shoulders."""
    def point(a, b):
        return x + round(a * scale) * flip, y + round(b * scale)

    def facet(color, *points):
        draw.polygon([point(a, b) for a, b in points], '#' + color)

    facet('505032', (-39, 4), (-13, -6), (33, -3), (38, 1), (21, 2),
          (29, 8), (8, 6), (-6, 11), (-19, 5))
    facet('392e32', (-36, 3), (-19, -9), (-13, -21), (-12, -39), (-7, -31),
          (-5, -57), (-2, -62), (1, -60), (5, -37), (12, -44), (15, -20),
          (22, -8), (36, 0), (17, -1), (24, 7), (7, 3), (-4, 9), (-16, 1))
    facet('6a4437', (-31, 1), (-17, -10), (-11, -33), (-6, -27), (-3, -59),
          (0, -58), (5, -29), (11, -40), (14, -16), (19, -6), (30, -2),
          (14, -3), (21, 5), (7, 1), (1, -6), (-7, 4), (-15, -2))
    facet('bb7950', (-27, -2), (-15, -13), (-11, -35), (-9, -26), (-12, -9))
    facet('925738', (-14, 0), (-6, -14), (-4, -52), (0, -60), (1, -28), (-3, -10))
    facet('dba560', (-5, -30), (-4, -56), (-1, -60), (-3, -39))
    facet('a86943', (3, -17), (10, -38), (12, -41), (10, -21), (19, -7), (12, -11))
    facet('492f2f', (6, -24), (8, -11), (17, 2), (7, -4))
    facet('bd7951', (-6, 5), (0, -14), (1, -25), (3, -12), (10, -1), (1, -8))
    facet('281f29', (-14, 0), (-6, -7), (-3, -6), (-6, 2))
    for _ in range(43):
        a, b = rng.randint(-10, 10), rng.randint(-22, -7)
        draw.line([point(a, b), point(a + a / 5, b + rng.randint(1, 7))],
                  rng.choice(['#422d2d', '#754233', '#ba7a49']))
    for _ in range(40):
        a = rng.choice([-16, -10, 14]) + rng.randint(-4, 4)
        b = abs(a) * .7 - 19 + rng.randint(-2, 3)
        draw.line([point(a, b), point(a + 2, b - 1)],
                  rng.choice(['#454b25', '#6f7728', '#99a039', '#bdad47']))


def driftwood(draw, x, y, rng):
    """A split, half-submerged trunk with two branches and flecks of lichen."""
    def bark(color, *coords):
        draw.polygon([(x + a, y + b) for a, b in coords], '#' + color)

    bark('3c4231', (-52, 11), (24, -8), (52, -5), (37, 1), (-35, 17))
    bark('422f2d', (-48, 10), (-39, -6), (-34, -2), (-30, -7), (12, -12),
         (27, -28), (23, -15), (51, -24), (43, -16), (51, -14), (29, -4),
         (-22, 10), (-42, 8), (-56, 15))
    bark('835236', (-43, 4), (-30, -5), (13, -10), (44, -21), (37, -13), (-12, 4))
    bark('bb8757', (-41, 2), (-29, -5), (17, -11), (-20, -1))
    bark('57392d', (-7, 1), (-20, -21), (-10, -14), (-5, -17), (-6, -11), (1, -3))
    for _ in range(67):
        a = rng.randint(-39, 34)
        b = round(-.24 * a) + rng.randint(-10, -1)
        draw.line((x + a, y + b, x + a + 4, y + b - 1),
                  rng.choice(['#502f28', '#936134', '#92842a', '#657227']))


def details(image, shore, index):
    rng = Random(432 + index)
    draw = ImageDraw.Draw(image)
    # Find the actual upper shoreline for the snag and the rippled image below it.
    sx = [147, 228, 139, 251][index]
    sy = int(np.where(shore[:, sx] < 0)[0][0])
    for d in range(47 if index >= 2 else 0):
        w = int(14 * np.exp(-d / 12) + 3)
        x = sx + rng.randint(-3, 3)
        for a in range(x - w, x + w):
            if shore[sy + d, a] < 0 and d % 6 != 4:
                draw.point((a, sy + d), rng.choice(['#485655', '#485653', '#425251']))

    for _ in range(1060):
        x, y = rng.randrange(15, 369), rng.randrange(15, 369)
        h = shore[y, x]
        if image.getpixel((x, y))[3] < 232:
            continue
        if h < -6:
            # Broken streaks of skylight, a few long glints and ripple rings.
            light = rng.choice(['#b3cdc0', '#94b9b1', '#507c7d', '#699a9d'])
            w = rng.randint(2, 10)
            draw.line((x, y, x + w, y), light)
            if rng.random() < .065:
                draw.arc((x - w, y - 2, x + w, y + 2), 15, 147, '#c1d6bd')
                draw.line((x - 2, y, x + 2, y), '#dedeb7')
        elif h < 18:
            for _ in range(3):
                a, b = x + rng.randint(-6, 6), y + rng.randint(-3, 3)
                draw.line((a, b, a + rng.randint(1, 4), b), rng.choice(['#876f53','#d9b98e','#af9369']))
        else:
            for _ in range(6):
                a, b = x + rng.randint(-7, 7), y + rng.randint(-4, 4)
                draw.line((a, b, a + 2, b - rng.randint(0, 2)),
                          rng.choice(['#5b642e','#93953a','#ada548','#6b7634']))
    for _ in range(65):
        x, y = rng.randrange(50, 334), rng.randrange(50, 334)
        if not -25 < shore[y, x] < 4:
            continue
        for _ in range(24):
            a, b = x + rng.randint(-14, 14), y + rng.randint(-6, 6)
            draw.line((a, b, a + rng.randint(1, 4), b), rng.choice(['#76893b','#b3b347','#a0a033']))

    if index >= 2:
        stump(draw, sx, sy, .83 if index == 2 else 1.05, (-1)**index, rng)
    elif index == 0:
        driftwood(draw, 123, 249, rng)


if __name__ == '__main__':
    colonies(OUT)
    for i in range(4):
        patch, level = ground(i)
        details(patch, level, i)
        patch = patch.resize((2 * SIZE, 2 * SIZE), Image.Resampling.NEAREST)
        understory(patch, level, i)
        patch.save(OUT / f'terrain_floodplain_{i}.png', optimize=True)
