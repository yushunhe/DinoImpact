"""Inbetweens registered to the original painted Pteranodon keys."""
from shutil import copyfile

from PIL import Image, ImageDraw

if __package__:
    from .ground_strides import PHASES
else:
    from ground_strides import PHASES


# Half-span from the spine, leading edge and trailing edge. The spine, hip,
# ankle, wrist and tip are homologous across the two overhead drawings.
# The little fingers at the wrist and the toes extend beyond these contours.
DOWN = (
    (0, 64, 111), (13, 63, 113), (20, 62, 116), (24, 60, 121),
    (29, 56, 123), (32, 54, 104), (34, 53, 100), (36, 53, 98),
    (42, 55, 94), (50, 62, 93), (60, 73, 98), (68, 87, 104),
    (73, 101, 109), (75, 105, 110),
)
SPREAD = (
    (0, 64, 111), (13, 63, 113), (20, 61, 115), (24, 60, 120),
    (31, 56, 123), (35, 53, 106), (44, 45, 92), (54, 41, 84),
    (63, 43, 80), (77, 46, 77), (96, 57, 77), (110, 68, 79),
    (118, 77, 81), (121, 80, 82),
)

# Each pose specifies the opening of the hip, wrist and wing finger
# separately. The wrist leads on recovery. The outer finger trails the arm
# on the power stroke. A positive sweep carries the tip towards the feet.
BEAT = (
    (0, 0, 0, 0), (.08, .24, .11, 2), (.42, .61, .47, 3),
    (.84, .91, .86, 1), (1, 1, 1, 0), (.93, .81, .91, -2),
    (.59, .39, .56, -3), (.16, .08, .18, -1),
)


def mix(a, b, t):
    return a + (b - a) * t


def register(art, source, target):
    """Follow both wing edges in small strips across the joint tracks.

    The same continuous surface carries skin, membrane and feet. The leading
    edge keeps its painted thickness and the toes move with the ankle.
    """
    mid = art.width // 2
    mesh = []
    for i, (a, b) in enumerate(zip(target, target[1:])):
        for x in range(a[0], b[0]):
            u = (x - a[0]) / (b[0] - a[0])
            v = (x + 1 - a[0]) / (b[0] - a[0])
            height = mix(a[1], b[1], (u + v) / 2)
            edge = mix(a[2], b[2], (u + v) / 2)
            top, bottom = round(height), round(edge)
            p, q = source[i], source[i + 1]
            left, right = mix(p[0], q[0], u), mix(p[0], q[0], v)
            first = mix(p[1], q[1], (u + v) / 2)
            last = mix(p[2], q[2], (u + v) / 2)
            # Carry the fractional pixel into the source coordinates so
            # neighbouring strips agree when the raster edge steps a row.
            first += top - height
            last += bottom - edge
            margin = min(6, (bottom - top) // 3, int(last - first) // 3)
            lines = ((0, top, 0, first), (top, top + margin, first, first + margin),
                     (top + margin, bottom, first + margin, last),
                     (bottom, art.height, last, art.height + last - bottom))
            for y0, y1, t, s in lines:
                if y0 == y1:
                    continue
                for dx, l, r in ((x, left, right), (-x - 1, -right, -left)):
                    box = (mid + dx, y0, mid + dx + 1, y1)
                    quad = (mid + l, t, mid + l, s, mid + r, s, mid + r, t)
                    mesh.append((box, quad))
    return art.transform(art.size, Image.Transform.MESH, mesh, Image.Resampling.BILINEAR)


def solid(frame):
    frame.putalpha(frame.getchannel('A').point(lambda a: 255 if a >= 128 else 0))
    return frame


def flight_skin(key, wrist, height):
    # The free fingers are a few pixels wide. Keep their silhouette out of
    # the deforming skin, then put them back rigidly on the joint.
    skin = key.copy()
    draw = ImageDraw.Draw(skin)
    mid = skin.width // 2
    for x in (mid + wrist, mid - wrist - 1):
        draw.rectangle((x - 9, height - 10, x + 9, height - 1), (0, 0, 0, 0))
    for x in (mid + 29, mid - 30):
        draw.rectangle((x - 6, 127, x + 7, 135), (0, 0, 0, 0))
    return skin


def digits(frame, key, target, extended):
    mid = frame.width // 2
    ankle, wrist = target[4], target[7]
    for right in (False, True):
        def attach(x, y, w, h, u, v):
            start = mid + x if right else mid - x - w
            piece = key.crop((start, y, start + w, y + h))
            frame.alpha_composite(piece, (mid + u if right else mid - u - w, v))

        if extended:
            attach(51, 35, 11, 7, wrist[0] - 3, round(wrist[1]) - 6)
        else:
            attach(34, 48, 10, 6, wrist[0] - 2, round(wrist[1]) - 5)
        attach(28 if extended else 26, 126, 8, 9,
               ankle[0] - 3, round(ankle[2]) + 3)
    return frame


def flight(down, spread, pose):
    hip, wrist, finger, sweep = pose
    target = []
    for i, (a, b) in enumerate(zip(DOWN, SPREAD)):
        t = hip if i < 6 else wrist if i <= 7 else finger
        drag = sweep * max(0, (i - 7) / 6)
        target.append((round(mix(a[0], b[0], t)), mix(a[1], b[1], t) + drag,
                       mix(a[2], b[2], t) + drag))
    low = register(flight_skin(down, 36, 53), DOWN, target)
    high = register(flight_skin(spread, 54, 41), SPREAD, target)
    frame = solid(Image.blend(low.convert('RGBa'), high.convert('RGBa'), finger).convert('RGBA'))
    return digits(frame, spread if wrist > .5 else down, target, wrist > .5)


# Wrists separate before the outer wing sweeps back. The trailing edge stays
# pinned to the ankle while each leg extends out from under the body.
OPENING = (
    (
        (0, 58, 100), (11, 57, 107), (15, 56, 111), (17, 55, 113),
        (20, 53, 115), (24, 51, 101), (27, 49, 96), (30, 47, 93),
        (34, 46, 86), (39, 47, 79), (45, 50, 72), (51, 55, 68),
        (55, 61, 66), (57, 64, 66),
    ),
    (
        (0, 62, 106), (12, 61, 110), (17, 59, 114), (21, 57, 117),
        (25, 54, 120), (28, 52, 102), (31, 50, 98), (34, 49, 94),
        (39, 50, 91), (46, 54, 88), (54, 61, 88), (61, 70, 89),
        (65, 79, 90), (67, 85, 90),
    ),
)


def unfolding(down, target):
    frame = register(flight_skin(down, 36, 53), DOWN, target)
    return digits(solid(frame), down, target, False)


# The supporting hand travels under the shoulder. On recovery the elbow
# opens first and the long folded finger follows it outwards.
# Distances from the spine: (wrist x, wrist y, tip x, elbow x).
WALK = (
    (30, 96, 22, 22), (32, 93, 26, 24), (34, 87, 29, 25), (33, 82, 29, 24),
    (30, 80, 25, 22), (29, 82, 23, 21), (29, 86, 20, 21), (29, 92, 20, 21),
)


def folded_finger(art, hand, contact, tip):
    """Carry the curved, folded finger on the wrist, with rigid claws."""
    source = art.crop((0, 0, 43, 136)).transpose(Image.Transpose.FLIP_LEFT_RIGHT)
    wing = Image.new('RGBA', source.size)
    # The thin end has a little inward bend. Round each contour once after
    # rotation to keep single pixels from jutting out of the long edges.
    for y in range(21, 87):
        t = (y - 21) / 66
        bend = t * (1 - t) * (17 * t - 8)
        center = mix(tip, hand - 1, t) + bend
        radius = min(2.25, .55 + (y - 21) * .65) + min(1.6, max(0, (y - 43) / 16))
        radius -= max(0, (y - 72) * .095)
        start = round(center - radius)
        stop = round(center + radius)
        inner = 15 if y < 49 else 21 if y < 62 else 22 if y < 81 else 23
        row = source.crop((inner, y, 30, y + 1))
        strip = row.crop(row.getbbox()).resize((stop - start, 1), Image.Resampling.BILINEAR)
        strip.putpixel((0, 0), (52, 22, 12, 255))
        strip.putpixel((strip.width - 1, 0), (37, 16, 8, 255))
        wing.paste(strip, (start, y + contact - 92))
    claws = source.crop((23, 87, 34, 94))
    for y in range(3):
        claws.putpixel((0, y), (49, 24, 10, 255))
    wing.alpha_composite(claws, (hand - 3, contact - 5))
    return wing


def forelimb(side, finger, phase):
    """Bend the forearm from the shoulder and hinge the folded wing at its wrist."""
    hand, contact, tip, elbow = WALK[phase]
    draw = ImageDraw.Draw(side)
    # Follow the painted upper arm and clear the folded web above it.
    for x, y in enumerate((60, 61, 63, 65, 67, 69, 71, 73), 15):
        draw.line((x, 0, x, y - 1), (0, 0, 0, 0))
        draw.point((x, y), '#30150c')
    draw.rectangle((23, 0, 42, 104), (0, 0, 0, 0))
    draw.rectangle((21, 87, 22, 96), (0, 0, 0, 0))
    # Stretch only the arm and its web. Keep both the shoulder highlight
    # and the membrane behind the knee registered to the original painting.
    mesh = []
    for x in range(12, hand + 1):
        if x <= elbow:
            u = (x - 12) / (elbow - 12)
            src = mix(12, 18, u)
            shift = (contact - 84) * .34 * u
        else:
            u = (x - elbow) / (hand - elbow)
            src = mix(18, 22, u)
            shift = (contact - 84) * (.34 + .66 * u)
        y = 77 + round(shift)
        floor = max(105 - max(0, x - 17), y + 4)
        rows = ((38, 38), (y, 77), (floor, 105))
        for (a, top), (b, bottom) in zip(rows, rows[1:]):
            quad = (src, top, src, bottom, src + 1, bottom, src + 1, top)
            mesh.append(((x, a, x + 1, b), quad))
    arm = solid(side.transform(side.size, Image.Transform.MESH, mesh, Image.Resampling.BILINEAR))
    draw.rectangle((12, 38, 42, 104), (0, 0, 0, 0))
    side.alpha_composite(arm)
    # The slack edge recedes when the hand lifts. Close the silhouette
    # cleanly all the way from the wrist to the back leg.
    for y in range(contact - 3, 107):
        t = (y - contact + 3) / (109 - contact)
        edge = round(mix(hand - 2, 16, t) - 5 * t * (1 - t))
        draw.line((edge + 1, y, 42, y), (0, 0, 0, 0))
        for x in range(edge, 14, -1):
            if side.getpixel((x, y))[3]:
                draw.point((x, y), '#371a0d')
                if x > 19:
                    for j, color in enumerate(('#a45419', '#d48728', '#e79732'), 1):
                        if side.getpixel((x - j, y))[0] > 195:
                            draw.point((x - j, y), color)
                break
    side.alpha_composite(folded_finger(finger, hand, contact, tip))
    return side


def stride(first, opposite, phase):
    heel = (0, 1, 4, 7, 8, 7, 4, 1)[phase]
    art = first
    if 3 <= phase <= 6:
        art = opposite
        heel -= 8
    mesh = []
    mid = art.width // 2
    for x in range(art.width):
        side = 1 if x < mid else -1
        toe_weight = min(1, max(0, (abs(x - mid) - 4) / 5))
        foot = side * heel * toe_weight
        recovery = (phase + (4 if side > 0 else 0)) % 8
        curl = (0, 0, 0, 0, 0, 1, 2, 1)[recovery] * toe_weight * side
        rows = ((0, 0, 0), (95, 0, 0), (111, foot, -curl), (136, foot, -curl))
        for (a, dy, dx), (b, ey, ex) in zip(rows, rows[1:]):
            box = (x, a, x + 1, b)
            quad = (x + dx, a - dy, x + ex, b - ey,
                    x + 1 + ex, b - ey, x + 1 + dx, a - dy)
            mesh.append((box, quad))
    frame = solid(art.transform(art.size, Image.Transform.MESH, mesh, Image.Resampling.BILINEAR))
    left = frame.crop((0, 0, mid + 1, frame.height)).transpose(Image.Transpose.FLIP_LEFT_RIGHT)
    right = frame.crop((mid, 0, frame.width, frame.height))
    frame.paste(forelimb(left, first, phase).transpose(Image.Transpose.FLIP_LEFT_RIGHT))
    frame.paste(forelimb(right, first, (phase + 4) % 8), (mid, 0))
    return frame


def export(sources, output):
    def read(name):
        with Image.open(sources / f'pter-{name}.png') as art:
            return art.convert('RGBA')

    # Keep the original flight extremes and resting pose.
    for name, pose in (('down', 'fly0'), ('flight', 'fly1'), ('rest', 'sleep')):
        copyfile(sources / f'pter-{name}.png', output / f'mount_pter_{pose}.png')

    down, spread = read('down'), read('flight')
    first, opposite = read('folded'), read('step')
    for i, suffix in enumerate(PHASES):
        if i not in (0, 4):
            flight(down, spread, BEAT[i]).save(output / f'mount_pter_fly{suffix}.png')
        stride(first, opposite, i).save(output / f'mount_pter_run{suffix}.png')
    for i, target in enumerate(OPENING):
        unfolding(down, target).save(output / f'mount_pter_fly_open{i}.png')
