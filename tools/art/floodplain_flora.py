"""Compose wetland stands and shoreline vegetation using the grove sprite library."""
from functools import lru_cache
from math import cos, pi, sin
from random import Random

from PIL import Image, ImageDraw

from make_grove import draw_grass, load

# Match the grove's subdued leaf colours. Only new growth gets the lightest tips.
LEAF = ('#23432a', '#33582e', '#457137', '#5b8540', '#72964a', '#88a452', '#a4b863')
BARK = ('#4c3426', '#66452e', '#805336', '#975e3b', '#ac744a')


sprite = lru_cache(maxsize=128)(load)


def plant(canvas, name, x, y, size=1, flip=False):
    spr = sprite(name, size, flip)
    canvas.alpha_composite(spr, (x - spr.width // 2, y - spr.height))


def horsetails(draw, rng, x, y, height, count):
    """Long articulated stalks with alternating whorls, sheaths and spore cones."""
    for i in range(count):
        a = x + round((i - (count - 1) / 2) * height * .14)
        b = y + rng.randint(-4, 4)
        h = round(height * rng.uniform(.54, 1))
        lean = rng.uniform(-.14, .14)
        pale = rng.randint(0, 1)
        gap = max(6, height // 9)
        for j in range(h):
            u, v = a + round(lean * j), b - j
            # The bases sit in the shade of the lower leaves.
            tone = pale + (1 if j > h * .28 else 0)
            draw.line((u - 1, v, u + 1, v), LEAF[tone])
            draw.point((u, v), LEAF[tone + 2])
            if j % gap > 1:
                draw.point((u - 1, v), LEAF[tone + 3])
            if j % gap or j > h - 5:
                continue
            draw.line((u - 2, v, u + 2, v), LEAF[0])
            draw.line((u - 1, v - 1, u + 1, v - 1), '#878941')
            if i % 3 == 1:
                continue
            for side in (-1, 1):
                for width in (3, 6, 10):
                    dx = side * round(width * (1 - .5 * j / h))
                    tip = v - rng.randint(4, 11)
                    bend = (u + round(dx * .65), v - 3)
                    draw.line([(u, v), bend, (u + dx, tip)], LEAF[tone + rng.randint(1, 3)])
                    draw.point((u + dx, tip), LEAF[5])
        if i % 3:
            top = b - h
            for k, r in enumerate([1, 2, 3, 3, 3, 3, 3, 2, 2, 1]):
                u = a + round((h + k) * lean)
                draw.line((u - r, top - k, u + r, top - k), BARK[k % 2])
                draw.line((u - r + 1, top - k, u, top - k), BARK[2 + k % 3])
                if k % 2:
                    draw.point((u + 1, top - k), '#b7944a')


def sword_palm(draw, rng, x, y):
    """Forked trunks with old leaf scars and tufts of tapering, curved blades."""
    for base, h, lean, length in [(y, 83, 5, 51), (y - 22, 24, -25, 29)]:
        for j in range(h):
            a = x + round(lean * (j / h)**1.5)
            radius = round(5 - j * 2 / h + 4 * (1 - j / h)**10) if base == y else 3
            for dx in range(-radius, radius + 1):
                scar = (j + abs(dx) // 2) % 6
                tone = 1 + (dx < 0) + (scar > 3) - (scar == 0) + rng.choice([-1, 0, 0, 0, 1])
                draw.point((a + dx, base - j), BARK[max(0, min(4, tone))])
        for i in range(19):
            angle = (i - 9) * .159 + rng.uniform(-.1, .1)
            reach = length * rng.uniform(.54, 1)
            tone = rng.randint(0, 2)
            for j in range(round(2 * reach)):
                t = j / (2 * reach)
                a = x + lean + round(sin(angle) * reach * t * (.5 + .5 * t))
                b = base - h - round(reach * t * (1 - (1 - cos(angle)) * t))
                r = round(reach * .055 * sin(pi * t)**.75)
                draw.line((a - r, b, a + r, b), LEAF[tone])
                draw.line((a - r, b, a, b), LEAF[tone + 1 + int(t * 2)])
                if t < .2:
                    draw.point((a, b), BARK[3])


def colonies(out):
    """Place a taller specimen, a shorter companion and a skirt of low fronds."""
    for i, name in enumerate(('tree_fern', 'cycad_bed', 'giant_horsetail', 'sword_palm')):
        rng = Random(628 + i)
        im = Image.new('RGBA', (200, 180))
        draw = ImageDraw.Draw(im)
        x, y = 100, 155
        for _ in range(20):
            a, b = x + rng.randint(-50, 50), y + rng.randint(-6, 6)
            draw.ellipse((a - 16, b - 6, a + 16, b + 5), (35, 56, 30, 95))
            draw_grass(im, rng, a, b, 14, rng.randint(6, 13))
        if i == 0:
            plant(im, 'tree_3', x - 15, y)
            plant(im, 'bush', x + 22, y - 3)
            plant(im, 'cycad', x + 39, y + 1, .76)
        elif i == 1:
            plant(im, 'cycad', x - 26, y - 5, 1.14, True)
            plant(im, 'cycad', x + 19, y + 1, 1.55)
            plant(im, 'bush', x + 48, y + 2, .8)
        elif i == 2:
            plant(im, 'horsetail', x + 32, y - 7, 1.3)
            horsetails(draw, rng, x - 6, y - 5, 92, 8)
        else:
            sword_palm(draw, rng, x + 6, y)
            plant(im, 'bush', x - 27, y, .8, True)
            plant(im, 'fern', x + 4, y + 5, .7)
        for a, size in [(-42, .85), (-12, .56), (41, .62)]:
            plant(im, 'fern', x + a, y + rng.randint(5, 10), size, a < 0)
        for a in [-49, -36, -22, 12, 27, 40]:
            small = rng.choice(['fern_frond', 'flower', 'clubmoss_small', 'crown_small'])
            plant(im, small, x + a, y + rng.randint(8, 13), rng.choice([.65, .85, 1]))
        im.crop(im.getbbox()).save(out / f'marsh_{name}.png')


def floating_leaf(draw, rng, x, y, w):
    """Broken rim, radial veins and the dark lip sitting just above the water."""
    h = round(w * rng.uniform(.47, .68))
    notch = rng.randrange(360)
    tone = rng.choice([1, 2, 3])
    box = (x - w, y - h, x + w, y + h)
    draw.ellipse((x - w, y - h + 3, x + w, y + h + 3), '#386358')
    draw.pieslice(box, notch + 23, notch + 360, LEAF[tone + 1], LEAF[tone])
    for i in range(1, 7):
        angle = notch * pi / 180 + .88 * i
        dx, dy = round(.8 * w * cos(angle)), round(.8 * h * sin(angle))
        draw.line((x, y, x + dx, y + dy), LEAF[tone + (2 if dy < 0 else 0)])
    draw.arc(box, 190, 279, LEAF[tone + 3])
    draw.point((x, y), '#b5b762')


def reeds(draw, shore, index):
    """A few arching blades lean out from each stem over a broken reflection."""
    rng = Random(153 + index)
    for _ in range(80):
        x, y = rng.randrange(50, 334), rng.randrange(50, 334)
        if not -23 < shore[y, x] < 1:
            continue
        for _ in range(rng.randint(5, 11)):
            a, b = 2 * x + rng.randint(-24, 24), 2 * y + rng.randint(-7, 7)
            h = rng.randint(20, 52)
            tip = a + rng.randint(-7, 7)
            for d in range(1, h):
                if shore[(b + d) // 2, a // 2] < 0 and d % 7 < 5:
                    draw.point((a + (d // 4) % 3, b + d), '#527251')
            draw.line((a, b, tip, b - h), '#53632e', 2)
            draw.line((a - 1, b - 3, tip - 1, b - h), '#9eaa4b')
            for side in (1, -1):
                dx = side * rng.randint(5, 15)
                end = b - rng.randint(8, h - 5)
                fold = (a + dx // 2, end + 2)
                draw.polygon([(a, b), (fold[0] - side * 3, end), (a + dx, end - 2), fold], LEAF[2])
                draw.line([(a, b - 2), fold, (a + dx, end - 2)], '#8e9b41')
            if rng.random() < .55:
                draw.ellipse((tip - 1, b - h - 7, tip + 1, b - h), '#874d28')
                draw.line((tip - 1, b - h - 6, tip - 1, b - h - 3), '#c09045')


def understory(canvas, shore, index):
    """Draw small shoreline leaves at 32 pixels/unit over the 16 px/unit soil."""
    rng = Random(812 + index)
    draw = ImageDraw.Draw(canvas)
    reeds(draw, shore, index)
    for _ in range(56):
        x, y = rng.randint(65, 318), rng.randint(65, 318)
        if not -48 < shore[y, x] < -10:
            continue
        for _ in range(rng.randint(4, 10)):
            a, b = x + rng.randint(-17, 17), y + rng.randint(-10, 10)
            if shore[b, a] < -4:
                floating_leaf(draw, rng, a * 2, b * 2, rng.randint(6, 15))

    sites = []
    for _ in range(180):
        x, y = rng.randint(45, 339), rng.randint(52, 336)
        if shore[y, x] < -9 or (x - 192)**2 + (y - 192)**2 > 151**2:
            continue
        if any((a - x)**2 + (b - y)**2 < 22**2 for b, a in sites):
            continue
        sites.append((y, x))
    for y, x in sorted(sites):
        level = shore[y, x]
        a, b = 2 * x, 2 * y
        for _ in range(5):
            draw_grass(canvas, rng, a + rng.randint(-26, 26), b + rng.randint(-7, 7),
                       rng.randint(13, 24), rng.randint(6, 18))
        if level < 5:
            horsetails(draw, rng, a, b, rng.randint(37, 55), rng.randint(3, 6))
        elif level > 18:
            plant(canvas, rng.choice(['fern', 'fern', 'bush']), a, b,
                  rng.choice([.78, 1, 1.25, 1.45]), rng.random() < .5)
        for side in (-1, 1):
            small = rng.choice(['fern_frond', 'clubmoss_small', 'flower', 'horsetail_cone'])
            plant(canvas, small, a + side * rng.randint(9, 27), b + rng.randint(1, 9),
                  rng.choice([.65, .9, 1]), side < 0)
