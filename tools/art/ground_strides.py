"""Overhead T-Rex, Parasaurolophus and Ankylosaurus animations.

The small painted key drawings supply the colour and silhouette. Build each
limb behind the torso so a folded foot disappears under its own hip.
"""
from math import cos, pi, sin

from PIL import Image, ImageDraw

PHASES = ('0', '0a', '0b', '0c', '1', '1a', '1b', '1c')
RUST = ('#260e10', '#5e1c13', '#8f2c18', '#b8401d', '#d76427', '#ec8837')
GOLD = ('#230e0c', '#682e12', '#ac541b', '#de8c27', '#fabb3b', '#ffdf6c')
PLUM = ('#200e21', '#3e153f', '#5a1e56', '#812977', '#a54a9d', '#ca66b4')
PINK = ('#380e25', '#7c153d', '#a01a4b', '#d62860', '#f24a77', '#ff8da4')
OCHRE = ('#22130b', '#462617', '#683e21', '#905a2a', '#b98340', '#daa457')


def trim_flank(body, edge, sides=(1, -1)):
    """Cut the baked-in limbs away along the painted ribcage."""
    draw = ImageDraw.Draw(body)
    for (top, start), (bottom, end) in zip(edge, edge[1:]):
        for y in range(top, bottom):
            inset = round(start + (end - start) * (y - top) / (bottom - top))
            for side in sides:
                outside = 0 if side == 1 else body.width - 1
                x = outside + side * inset
                draw.line((outside, y, x - side, y), (0, 0, 0, 0))
                if body.getpixel((x, y))[3]:
                    draw.point((x, y), '#22111a')


def move_body(body, phase, shoulders, hips, tail, bob, weight=1, club=False):
    """Counter-rotate the shoulders and pelvis around a steady saddle.

    Tail landmarks give the original offset from the spine and how far the
    tip trails the hips. A constant offset moves the tail club as one piece.
    """
    swing = cos(phase * pi / 4) * weight
    lag = sin(phase * pi / 4) * weight
    width = body.width
    columns = (0, width // 3, width - width // 3, width)
    grid = []
    for y, twist in shoulders + hips:
        row = []
        for x, side in zip(columns, (-1, 0, 0, 1)):
            dy = bob if y <= shoulders[1][0] else 0
            row.append((x - lag * abs(twist) * .18, y - dy - side * twist * swing))
        grid.append((y, row))
    for y, offset, delay in tail:
        shift = offset * (swing - 1) + delay * lag
        grid.append((y, [(x - shift, y) for x in columns]))
    mesh = []
    for (top, upper), (bottom, lower) in zip(grid, grid[1:]):
        for i, (left, right) in enumerate(zip(columns, columns[1:])):
            mesh.append(((left, top, right, bottom),
                         upper[i] + lower[i] + lower[i + 1] + upper[i + 1]))
    pose = body.transform(body.size, Image.Transform.MESH, mesh, Image.Resampling.BILINEAR)
    pose.putalpha(pose.getchannel('A').point(lambda a: 255 if a >= 128 else 0))
    if not club:
        # Quantize each edge once. Shearing a stepped outline in the opposite
        # direction otherwise makes one-pixel spurs along a tapering tail.
        draw = ImageDraw.Draw(pose)
        widths = []
        for y in range(tail[0][0], body.height):
            bounds = body.crop((0, y, width, y + 1)).getbbox()
            widths.append(bounds[2] - bounds[0] if bounds else 0)
        for (top, a, b), (bottom, c, d) in zip(tail, tail[1:]):
            for y in range(top, bottom):
                row = body.crop((0, y, width, y + 1))
                bounds = row.getbbox()
                if not bounds:
                    continue
                t = (y - top) / (bottom - top)
                offset = (a + (c - a) * t) * swing + (b + (d - b) * t) * lag
                strip = row.crop(bounds)
                i = y - tail[0][0]
                profile = widths[max(0, i - 2):i + 3]
                radius = sum(profile) / (2 * len(profile))
                x = round(width / 2 + offset - radius)
                end = round(width / 2 + offset + radius)
                if end - x != strip.width:
                    strip = strip.resize((max(1, end - x), 1))
                draw.line((0, y, width - 1, y), (0, 0, 0, 0))
                pose.paste(strip, (x, y))
    return pose


def limb(draw, joints, ramp):
    """Shade tapered segments, with one continuous outline across the joints."""
    sections = []
    for (x, y, r), (u, v, s) in zip(joints, joints[1:]):
        steps = max(abs(x - u), abs(y - v), 1)
        for i in range(steps + 1):
            t = i / steps
            sections.append((round(x + (u - x) * t), round(y + (v - y) * t),
                             round(r + (s - r) * t)))
    for layer, color in enumerate(ramp):
        for x, y, radius in sections:
            inset = layer if layer < 2 else 1 + round((layer - 1) * radius / 4)
            if inset > radius:
                continue
            r = radius - inset
            x -= inset // 3
            if r:
                draw.ellipse((x - r, y - r, x + r, y + r), fill=color)
            else:
                draw.point((x, y), color)


def save_pose(body, left, right, path):
    left.alpha_composite(right.transpose(Image.Transpose.FLIP_LEFT_RIGHT))
    left.alpha_composite(body)
    left.save(path)


def rex_leg(size, foot, pose, small):
    # Forward knee, powerful calf, short ankle and three spreading toes.
    knee_x, knee_y, hock_x, hock_y, toe_x, toe_y, curl = pose
    leg = Image.new('RGBA', size)
    draw = ImageDraw.Draw(leg)
    radius = 2 if small else 4
    limb(draw, [(hock_x, hock_y, radius), (toe_x, toe_y, radius)], GOLD)
    limb(draw, [(knee_x, knee_y, 4 if small else 9),
                ((knee_x + hock_x) // 2 - 1, (knee_y + hock_y) // 2, 5 if small else 10),
                (hock_x, hock_y, 3 if small else 5)], RUST)
    if not small:
        for dx, dy in ((-3, -12), (-2, -9), (1, -10), (-3, -5), (0, -6)):
            draw.point((hock_x + dx, hock_y + dy), RUST[5])
    # The same claws point back at toe-off and forward during recovery.
    w = round(foot.width * (1 - .3 * abs(curl)))
    h = round(foot.height * (1 - .43 * abs(curl)))
    tile = foot.resize((w, h), Image.Resampling.NEAREST)
    if curl < 0:
        tile = tile.transpose(Image.Transpose.FLIP_TOP_BOTTOM)
    leg.alpha_composite(tile, (toe_x - w // 2, toe_y - (h - 2 if curl < 0 else 1)))
    return leg


def export_rex_fall(body, foot, output):
    # The near knee folds, the far foot kicks out, then both legs go slack.
    # Leave room either side of the hips for the splayed toes.
    poses = (
        ((41, 113, 36, 155, 32, 163, .3), (40, 115, 36, 144, 29, 137, -.7)),
        ((32, 105, 23, 136, 16, 127, -.4), (38, 117, 28, 162, 21, 171, 0)),
        ((33, 114, 24, 149, 24, 154, .2), (53, 128, 55, 167, 51, 175, .2)),
    )
    for index, (left, right) in enumerate(poses):
        size = (body.width + 48, body.height)
        torso = Image.new('RGBA', size)
        torso.alpha_composite(body, (24, 0))
        # The skull recoils and the tail trails the hips as the body rolls.
        torso = move_body(torso, (2, 4, 5)[index], [(0, 0), (56, 0), (75, 6), (91, 0)],
                          [(118, -5), (144, -8), (160, 0)],
                          [(180, 0, -2), (205, 3, -4), (232, 11, -1),
                           (252, 21, 5), (270, 33, 11)], (-4, 0, -2)[index])
        near = rex_leg(size, foot, left, False)
        far = rex_leg(size, foot, right, False).transpose(Image.Transpose.FLIP_LEFT_RIGHT)
        if index == 2:
            # On its flank the upper thigh folds across the ribcage.
            far.alpha_composite(torso)
            limb(ImageDraw.Draw(far), [(54, 135, 16), (34, 115, 10)], RUST)
            far.alpha_composite(near)
        else:
            far.alpha_composite(near)
            far.alpha_composite(torso)
        far.save(output / f'enemy_trex_fall{index}.png')


def export_rex(sources, output):
    with Image.open(sources / 'trex-adult.png') as art:
        adult = art.convert('RGBA')
    with Image.open(sources / 'trex-hatchling.png') as art:
        young = art.convert('RGBA')
    adult_foot = adult.crop((8, 181, 28, 203))
    young_foot = young.crop((6, 96, 18, 108))
    trim_flank(adult, [(94, 10), (103, 9), (113, 4), (124, 3)], (-1,))
    trim_flank(adult, [(145, 8), (152, 16), (158, 22), (167, 26), (181, 28),
                        (190, 30), (204, 32)], (1,))
    export_rex_fall(adult, adult_foot, output)
    trim_flank(young, [(55, 8), (62, 6), (69, 4), (76, 6), (81, 9),
                        (86, 13), (91, 17)], (-1,))
    trim_flank(young, [(81, 7), (86, 12), (92, 18), (108, 19)], (1,))
    adult_run = (
        (18, 130, 17, 173, 18, 181, 0), (15, 122, 15, 168, 14, 175, .35),
        (13, 113, 14, 158, 12, 162, .8), (12, 106, 15, 149, 11, 146, -1),
        (13, 101, 19, 141, 15, 132, -.45), (16, 106, 21, 148, 18, 140, -.25),
        (19, 113, 21, 160, 17, 158, -.85), (19, 123, 19, 169, 18, 175, .5),
    )
    young_run = (
        (11, 71, 11, 91, 12, 96, 0), (10, 67, 10, 89, 10, 93, .4),
        (8, 62, 9, 84, 8, 86, .8), (7, 60, 9, 78, 7, 77, -1),
        (8, 58, 10, 75, 8, 71, -.45), (10, 60, 12, 79, 11, 75, -.3),
        (12, 63, 13, 85, 12, 84, -.8), (12, 68, 12, 89, 12, 93, .45),
    )
    # Draw the knees up under the belly, then reach for the ground.
    tuck = (
        (11, 71, 11, 91, 12, 95, .25), (10, 67, 10, 89, 10, 92, .6),
        (9, 64, 10, 86, 9, 88, .8), (9, 62, 10, 83, 9, 84, 1),
        (10, 61, 11, 81, 10, 80, -1),
    )
    for phase, suffix in enumerate(PHASES):
        torso = move_body(adult, phase, [(0, 0), (56, 0), (75, 4), (91, 0)],
                          [(118, -4), (144, -6), (160, 0)],
                          [(180, 0, -2), (205, 3, -4), (232, 11, -1),
                           (252, 21, 5), (270, 33, 11)], (2, 3, 1, 0)[phase % 4])
        left = rex_leg(adult.size, adult_foot, adult_run[phase], False)
        right = rex_leg(adult.size, adult_foot, adult_run[(phase + 4) % 8], False)
        name = 'enemy_trex' if phase == 0 else 'enemy_trex_run' + suffix
        save_pose(torso, left, right, output / (name + '.png'))
        for action in ('run', 'jump'):
            if action == 'jump':
                a, b = tuck[min(phase, 7 - phase + 2)], tuck[min(phase + 2, 7 - phase)]
                weight = .4
            else:
                a, b = young_run[phase], young_run[(phase + 4) % 8]
                weight = 1
            torso = move_body(young, phase, [(0, 0), (38, 0), (46, 3), (55, 0)],
                              [(67, -2), (80, -3), (89, 0)],
                              [(98, 0, -1), (109, 2, -2), (119, 6, 1), (128, 15, 5)],
                              (1, 0, 1, 2)[phase % 4], weight)
            save_pose(torso, rex_leg(young.size, young_foot, a, True),
                      rex_leg(young.size, young_foot, b, True),
                      output / f'mount_trex_{action}{suffix}.png')


def pixel_tile(drawing, palette):
    rows = drawing.splitlines()
    tile = Image.new('RGBA', (len(rows[0]), len(rows)))
    draw = ImageDraw.Draw(tile)
    for v, row in enumerate(rows):
        for u, key in enumerate(row):
            if key != '.':
                draw.point((u, v), '#' + palette[key])
    return tile


def para_feet(sources, chick):
    # Eight adult poses followed by eight smaller hatchling poses. The shin
    # occludes the returning toes within each drawing, the hip covers both.
    drawings = (sources / 'para-hind-feet.txt').read_text().strip().split('\n\n')
    if chick:
        palette = '380e25 660f2e 9b1644 cf2359 ef4270 ff839c'
        places = ((7, 70), (6, 69), (5, 66), (5, 63),
                  (7, 61), (7, 64), (7, 67), (7, 69))
        nails = '.###.\n#tTt#\n#uou#\n#o+o#'
        drawings = drawings[8:]
    else:
        palette = '200e21 300f33 4b1749 6c2268 93398b c065bb'
        places = ((6, 114), (5, 112), (4, 107), (5, 102),
                  (8, 99), (8, 103), (7, 108), (6, 112))
        nails = '..###..\n##tTt##\n#ttutt#\n#uooou#\n#xo+ox#'
        drawings = drawings[:8]
    colors = dict(zip('#Xxo+hutT', palette.split() + ['583844', 'af7755', 'efc17f']))
    hind = [(pixel_tile(tile, colors), pos) for tile, pos in zip(drawings, places, strict=True)]
    return pixel_tile(nails, colors), hind


def para_side(size, phase, chick, hand, feet, inside=0):
    leg = Image.new('RGBA', size)
    foot, (x, y) = feet[phase]
    # Shorten the inside step and push off with the outside leg. The
    # opposite feet are half a stride apart even while changing direction.
    reach = round(inside * 3 * cos(phase * pi / 4))
    leg.alpha_composite(foot, (x, y - reach))
    draw = ImageDraw.Draw(leg)
    if chick:
        color = PINK
        shoulder = (14, 45, 3)
        elbows = ((11, 46), (11, 47), (10, 48), (10, 49),
                  (11, 50), (12, 49), (12, 48), (12, 47))
        hands = ((12, 42), (11, 43), (10, 45), (10, 48),
                 (11, 50), (12, 49), (13, 46), (13, 43))
        knee = (7, (63, 62, 60, 58, 57, 58, 60, 62)[phase], 3)
        hip = (9, 69, 3)
    else:
        color = PLUM
        shoulder = (16, 68, 5)
        elbows = ((12, 69), (11, 70), (10, 72), (10, 75),
                  (11, 77), (12, 76), (13, 73), (13, 70))
        hands = ((13, 60), (12, 62), (10, 66), (9, 71),
                 (10, 75), (12, 74), (14, 69), (14, 63))
        knee = (10, (99, 97, 93, 89, 87, 89, 93, 97)[phase], 5)
        hip = (10, 110, 4)
    # Only the outside of the knee is visible alongside the hip. Keep the
    # rest of the thigh under the flank so it doesn't run straight to the foot.
    limb(draw, [knee, (knee[0] - 1, (knee[1] + hip[1]) // 2, knee[2]), hip], color)
    # Reach under the chest opposite the hind foot. The elbow travels
    # back with the load, then folds in against the ribs on recovery.
    elbow = (*elbows[phase], 3 if chick else 4)
    hx, hy = hands[phase]
    hy += reach
    wrist = (hx, hy, 2 if chick else 3)
    forearm = ((hx + elbow[0]) // 2, (hy + elbow[1]) // 2, elbow[2])
    limb(draw, [shoulder, elbow, forearm, wrist], color)
    leg.alpha_composite(hand, (hx - hand.width // 2, hy - 4))
    return leg


def para_turn(torso, neck, tail):
    """Steer the neck ahead of the saddle and let the tail trail the pelvis."""
    # At the 40% Unity pivot (row 128) the spine stays fixed. The skull
    # rotates as a unit, with the change of angle spread down the neck.
    # The tail points outside the turn relative to the rearward axis.
    stations = ((0, 14 * neck, -.20 * neck), (44, 5.2 * neck, -.20 * neck),
                (64, 2 * neck, -.10 * neck), (86, 0, 0), (128, 0, 0),
                (153, 1 * tail, .08 * tail), (182, 6 * tail, .24 * tail),
                (213, 16 * tail, .40 * tail))
    pad = 8
    width = torso.width + 2 * pad
    mesh = []
    for (top, a, slope), (bottom, b, end_slope) in zip(stations, stations[1:]):
        def point(x, y, offset, tangent):
            u = x - pad - offset
            return u, y + (u - torso.width / 2) * tangent
        quad = (point(0, top, a, slope) + point(0, bottom, b, end_slope)
                + point(width, bottom, b, end_slope) + point(width, top, a, slope))
        mesh.append(((0, top, width, bottom), quad))
    pose = torso.transform((width, torso.height), Image.Transform.MESH, mesh, Image.Resampling.BILINEAR)
    pose.putalpha(pose.getchannel('A').point(lambda a: 255 if a >= 128 else 0))
    return pose


def export_para_turns(torso, phase, suffix, hand, feet, output):
    for direction, side in (('left', -1), ('right', 1)):
        for stage, neck, tail in (('reach', .5, .15), ('bank', 1, .65),
                                  ('follow', .4, 1), ('settle', 0, .5)):
            body = para_turn(torso, side * neck, side * tail)
            legs = []
            for sign, step in ((-1, phase), (1, (phase + 4) % 8)):
                leg = para_side(torso.size, step, False, hand, feet, sign * side * neck)
                layer = Image.new('RGBA', body.size)
                layer.alpha_composite(leg, ((body.width - leg.width) // 2, 0))
                legs.append(layer)
            save_pose(body, *legs, output / f'mount_para_turn_{direction}_{stage}{suffix}.png')


def export_para(sources, output):
    for chick in (False, True):
        hand, feet = para_feet(sources, chick)
        with Image.open(sources / ('para-chick.png' if chick else 'para-adult.png')) as art:
            body = art.convert('RGBA')
        if chick:
            trim_flank(body, [(33, 14), (38, 14), (46, 10), (51, 10)])
            trim_flank(body, [(55, 7), (64, 4), (70, 5), (77, 10), (84, 14), (88, 15)])
            shoulders = [(0, 0), (32, 0), (45, 2), (53, 0)]
            hips = [(64, -2), (76, -2), (82, 0)]
            tail = [(93, 0, -1), (105, 2, -2), (118, 7, 1), (129, 13, 4)]
        else:
            trim_flank(body, [(47, 18), (54, 17), (61, 12), (72, 10), (75, 11)])
            trim_flank(body, [(75, 11), (82, 11), (88, 10), (98, 6), (109, 6),
                               (117, 8), (126, 13), (134, 17), (144, 17)])
            shoulders = [(0, 0), (48, 0), (66, 3), (79, 0)]
            hips = [(98, -3), (119, -4), (133, 0)]
            tail = [(145, 1, -1), (163, 4, -3), (187, 8, 0), (213, 15, 5)]
        for phase, suffix in enumerate(PHASES):
            # Keep the long tail balanced behind the hips at running speed.
            torso = move_body(body, phase, shoulders, hips, tail, (1, 0, 0, 1)[phase % 4],
                              weight=.58 if chick else .66)
            name = 'mount_para_run' + suffix
            if chick:
                name = 'enemy_para_baby' if phase == 0 else 'enemy_para_baby_run' + suffix
            else:
                export_para_turns(torso, phase, suffix, hand, feet, output)
            save_pose(torso, para_side(body.size, phase, chick, hand, feet),
                      para_side(body.size, (phase + 4) % 8, chick, hand, feet), output / (name + '.png'))


def ankylo_side(size, phase):
    # Short load-bearing legs. The heel comes out from under the armour
    # during the lift, with the hind foot following three poses later.
    leg = Image.new('RGBA', size)
    draw = ImageDraw.Draw(leg)
    for front, index in ((True, phase), (False, (phase + 5) % 8)):
        if front:
            root = (18, 45, 6)
            foot = ((10, 29), (9, 32), (8, 36), (8, 39),
                    (7, 42), (6, 39), (6, 34), (8, 30))
        else:
            root = (17, 74, 7)
            foot = ((6, 73), (6, 77), (7, 81), (8, 85),
                    (10, 88), (8, 86), (6, 82), (6, 77))
        x, y = foot[index]
        planted = index <= 4
        radius = 5 if planted else 4
        limb(draw, [root, (x + 1, y + 4, radius), (x, y, radius - 1)], OCHRE)
        for toe in (-1, 0, 1):
            u = x + toe * (3 if planted else 2)
            v = y + abs(toe) - (3 if planted else 1)
            draw.ellipse((u - 1, v - 1, u + 1, v + 2), '#8e7542', '#291e0d')
            draw.point((u, v), '#e9d297')
    return leg


def export_ankylo(body, output):
    for phase, suffix in enumerate(PHASES):
        torso = move_body(body, phase, [(0, 0), (21, 0), (36, 2), (51, 0)],
                          [(64, -1), (79, -2), (93, 0)],
                          [(108, 4, -1), (124, 6, 2), (136, 9, 5), (162, 9, 5)],
                          (1, 1, 0, 0)[phase % 4], club=True)
        save_pose(torso, ankylo_side(body.size, phase),
                  ankylo_side(body.size, (phase + 4) % 8),
                  output / f'mount_ankylo_run{suffix}.png')
