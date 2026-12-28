"""Export registered stride and rest poses for the artist-designed mounts."""
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw

if __package__:
    from . import ground_strides, pterosaur
else:
    import ground_strides
    import pterosaur

ART = Path(__file__).resolve().parent
OUTPUT = ART.parents[1] / 'Assets/Resources/Dino'
SOURCES = ART / 'dinosaur-poses'


def overhead_eyes(frame, species, resting):
    draw = ImageDraw.Draw(frame)
    if species == 'ankylo':
        for x in (23, 41):
            draw.point((x, 13), fill='#362012' if resting else '#edab46')
            draw.point((x, 14), fill='#2d190e')
    elif species == 'dein':
        # Both tail-whip drawings have a wider canvas and a lower brow.
        whip = frame.width == 244
        y = 17 if whip else 14
        edges = (114, 129) if whip else (29, 43)
        for edge, side in zip(edges, (1, -1)):
            # Continue the blue brow over the socket. Only the thin outer
            # rim of the iris is visible from the same angle as the rex.
            for dy, inset in ((-3, 2), (-2, 2), (-1, 1), (0, 1), (1, 1), (2, 1)):
                x = edge + side * inset
                draw.line((x, y + dy, edge + 3 * side, y + dy), '#1c4da5')
                draw.point((x, y + dy), '#12285a')
            draw.point((edge + side, y), '#0c1834' if resting else '#aa6923')
            draw.point((edge + 2 * side, y), '#0e2049')


def shade_trike(frame, shading, rise, resting):
    # Keep the skull rigid through the stride. The frill overlaps the moving
    # shoulders, with its own shadow just below the last row of bone knobs.
    head = shading.crop((0, 0, frame.width, 75))
    head.putalpha(head.getchannel('A').point(lambda a: 255 if a >= 128 else 0))
    draw = ImageDraw.Draw(head)
    for x in (29, 56):
        draw.line((x, 29, x, 31), '#23220e')
        if not resting:
            draw.point((x, 30), '#c18329')
    # Remove the old frill, leaving a strip of neck under the bobbing head.
    frame.paste((0, 0, 0, 0), (0, 0, frame.width, 68))
    frame.paste((31, 46, 19, 255), (15, 68, 71, 75))
    frame.alpha_composite(head, (0, -rise))

    # Transfer only skin colors, keeping the artist's original registration.
    def skin_row(sprite, y, painted=False):
        colors = {}
        for x in range(sprite.width):
            r, g, b, alpha = sprite.getpixel((x, y))
            if alpha >= 128 and r > b and (g >= .85 * r if painted else g - r >= 8):
                colors[x] = (r, g, b, alpha)
        return colors

    for y in range(75, frame.height):
        skin, tones = skin_row(frame, y), skin_row(shading, y, painted=True)
        if len(skin) < 2 or len(tones) < 2:
            continue
        left, right = min(skin), max(skin)
        tone_left, tone_right = min(tones), max(tones)
        # The planted feet change the row width. Anchor the torso texture to
        # the saddle, then follow the moving tail below the haunches.
        follow = min(1, max(0, (y - 122) / 12))
        for x, color in skin.items():
            aligned = tone_left + (x - left) * (tone_right - tone_left) / (right - left)
            tone = tones.get(round(x + follow * (aligned - x)))
            if tone:
                rgb = tuple(round(a + (b - a) * .62) for a, b in zip(color[:3], tone[:3]))
                frame.putpixel((x, y), (*rgb, color[3]))


def trike_body(pose, size, swing, lift, rise):
    """Move the shoulders and haunches around the fixed saddle."""
    rows = [
        # y, lateral travel, fore/aft travel
        (0, 0, 0), (53, 0, 0), (62, 0, 0),
        (73, 1, -1), (84, 2, -2), (96, 0, 0),
        (109, 2, 2), (120, 2, 2), (133, 0, 0),
    ]
    sx, sy = pose.width / size[0], pose.height / size[1]
    columns = (0, 11, 29, 43, 57, 75, 86)
    grid = []
    for y, lateral, travel in rows:
        line = []
        for x in columns:
            side = 1 if x < 43 else -1
            weight = 1 if x <= 11 or x >= 75 else 0
            dx = weight * lateral * swing
            dy = weight * side * travel * swing
            if y <= 53:
                dy = -rise
            line.append(((x - dx) * sx, (y - dy) * sy))
        grid.append((y, line))

    # A turn at the hips reaches the tip later in the stride.
    for y, travel, lag in ((143, -2, 0), (155, -7, 1), (165, -8, 2),
                           (175, -5, 3), (184, 0, 4), (198, 13, 5)):
        shift = travel * swing + lag * lift
        grid.append((y, [((x - shift) * sx, y * sy) for x in columns]))

    return warp_pose(pose, columns, grid, sx, sy)


def warp_pose(pose, columns, grid, sx, sy):
    mesh = []
    for (top, upper), (bottom, lower) in zip(grid, grid[1:]):
        for i, (left, right) in enumerate(zip(columns, columns[1:])):
            box = (round(left * sx), round(top * sy), round(right * sx), round(bottom * sy))
            quad = upper[i] + lower[i] + lower[i + 1] + upper[i + 1]
            mesh.append((box, quad))
    return pose.transform(pose.size, Image.Transform.MESH, mesh)


def trike_feet(filename, positions, width):
    # Each block is a distinct left-foot pose. Mirror the drawing for the
    # opposite foot, using the shadow palette on the unlit side.
    drawings = (SOURCES / filename).read_text().strip().split('\n\n')
    colors = (
        '13180f 182710 253b19 384e21 4e682c 647d30 7d9437 736d48 bfb689 f1edba',
        '10150e 14200e 1a2e14 253719 334c23 405928 50692b 504e36 8a865e bcb789',
    )
    feet = []
    for side, ramp in enumerate(colors):
        palette = dict(zip('#@Xxo+hutT', ramp.split()))
        tiles = []
        for drawing, (x, y) in zip(drawings, positions, strict=True):
            tile = ground_strides.pixel_tile(drawing, palette)
            if side:
                tile = tile.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
                x = width - tile.width - x
            tiles.append((tile, (x, y)))
        feet.append(tiles)
    return feet


def trike_legs(frame, front, hind, phase):
    # Cut back to the shoulder and thigh. These contours overlap the changing
    # lengths of the forearm and shin, hiding the toes as the leg folds.
    draw = ImageDraw.Draw(frame)
    legs = Image.new('RGBA', frame.size)
    underlay = ImageDraw.Draw(legs)
    shoulder = (14, 14, 14, 14, 13, 13, 13, 12, 12, 12, 11, 11, 11, 10, 10,
                9, 9, 9, 9, 8, 8, 8, 8, 9, 9, 10, 11, 12, 12)
    thigh = (11, 11, 11, 10, 10, 10, 10, 10, 9, 9, 9, 9, 9, 9, 10,
             10, 10, 10, 11, 11, 11, 11, 12, 12, 13, 14, 16, 18, 18)
    for top, feet, offset, edge in ((68, front, 0, shoulder), (104, hind, 4, thigh)):
        for side, (start, step) in enumerate(((0, 1), (frame.width - 1, -1))):
            index = (phase + 4 * side + offset) % 8
            legs.alpha_composite(*feet[side][index])
            for y, x in enumerate(edge, top):
                if 6 <= y - top <= 22:
                    x += (-1, -1, 0, 1, 1, 1, 0, -1)[index]
                joint = start + step * x
                draw.line((start, y, joint - step, y), fill=(0, 0, 0, 0))
                draw.point((joint, y), '#192b13')
                # Cover seams where the shoulder swings past the source outline.
                underlay.line((joint, y, joint + step * 3, y), '#283f1c')
    return Image.alpha_composite(legs, frame)


def comps_body(pose, phase, resting):
    # Keep the original open-arm silhouette. The claws lead the elbow
    # through a shallow arc while the shoulder stays attached to the saddle.
    sx, sy = pose.width / 47, pose.height / 180
    wave = (1, .71, 0, -.71, -1, -.71, 0, .71)
    swing = 0 if resting else wave[phase]
    lag = 0 if resting else wave[phase - 2]
    reach = 0 if resting else (1, 2, 1, 0)[phase % 4]
    columns = (0, 8, 17, 30, 39, 47)
    grid = []
    # Row, arm travel, hip rotation. Anchor the neck independently.
    for y, arms, hips in ((0, 0, 0), (22, 0, 0), (36, 1, 0), (48, 1, 0),
                          (64, .45, 0), (77, 0, 0), (91, 0, .7),
                          (106, 0, 1), (117, 0, 0)):
        row = []
        for x, side in zip(columns, (-1, -1, 0, 0, 1, 1)):
            dx = -hips * lag
            if side:
                dx -= arms * (side + 1.5 * swing)
            dy = side * (arms * (5.5 * swing - lag) - hips * 2.5 * swing)
            if side == 0 and y <= 48:
                dy -= reach
            row.append(((x - dx) * sx, (y - dy) * sy))
        grid.append((y, row))

    # Let the tail follow the hip turn, keeping the red tip inside the stride.
    for y, spine, lead, follow in ((124, 23.5, 1, -1), (135, 26, 3, -1),
                                   (148, 30, 5, 1), (160, 34, 7, 3),
                                   (170, 39, 8, 6), (180, 46, 8, 9)):
        shift = 23.5 + lead * swing + follow * lag - spine
        grid.append((y, [((x - shift) * sx, y * sy) for x in columns]))
    frame = warp_pose(pose, columns, grid, sx, sy).resize((47, 180), Image.Resampling.BOX)
    frame.putalpha(frame.getchannel('A').point(lambda a: 255 if a >= 128 else 0))
    return frame, reach


def comps_leg(phase, feet):
    # Left leg viewed from above. Knee reaches ahead of the hip, hock folds
    # back, toes curl during recovery and open again before landing.
    # The planted foot moves back 12 px per base-speed pose. Keep the
    # recovery close to the hip so the knee doesn't flash outside the flank.
    knee, hock, ankle, toes = (
        ((12, 98), (15, 130), (16, 144), 3),
        ((11, 94), (13, 133), (14, 146), 0),
        ((10, 88), (11, 125), (11, 133), 1),
        ((10, 84), (11, 112), (10, 113), 2),
        ((10, 82), (12, 104), (12, 97), 3),
        ((11, 84), (13, 107), (13, 108), 3),
        ((12, 88), (14, 113), (14, 120), 3),
        ((12, 94), (15, 120), (16, 132), 3),
    )[phase]
    layer = Image.new('RGBA', (47, 180))
    draw = ImageDraw.Draw(layer)
    ink = '#18181e'
    for width, color in ((5, ink), (3, '#70401a'), (1, '#bf7726')):
        draw.line([hock, ankle], color, width)
    # Feathered shank narrows towards the hock.
    for y in range(knee[1], hock[1] + 1):
        t = (y - knee[1]) / (hock[1] - knee[1])
        x = round(knee[0] + (hock[0] - knee[0]) * t)
        radius = round(5 - 3 * t)
        draw.line((x - radius, y, x + radius, y), ink)
        draw.line((x - radius + 1, y, x + radius - 1, y), '#9294a0')
        draw.line((x - radius + 2, y, x + radius - 1, y), '#d5d4da')
        draw.point((x - radius + 2, y), '#f4efe3')
    x, y = knee
    draw.ellipse((x - 5, y - 2, x + 5, y + 11), '#a1a5b0', ink)
    draw.ellipse((x - 4, y - 1, x + 4, y + 8), '#dad9de')
    draw.ellipse((x - 3, y, x, y + 5), '#f8f3e8')
    layer.alpha_composite(feet[toes], (ankle[0] - 5, ankle[1] - (7 if toes == 3 else 0)))
    return layer


def export_comps():
    with Image.open(SOURCES / 'ornithomimus-plumage.png') as art:
        pose = art.crop((307, 110, 685, 1469)).convert('RGBA')
    # Clear the old head, forward knee and trailing leg from the body layer.
    draw = ImageDraw.Draw(pose)
    clear = (0, 0, 0, 0)
    draw.rectangle((0, 0, pose.width, 279), clear)
    flank = pose.crop((0, 580, 91, 700))
    pose.paste(flank.transpose(Image.Transpose.FLIP_LEFT_RIGHT), (pose.width - 91, 580))
    draw.polygon([(0, 866), (88, 866), (117, 901), (145, 920), (162, 957),
                  (171, 1026), (171, 1220), (0, 1220)], clear)

    # The brow hides most of each eye in the overhead view.
    colors = dict(zip('#mdsewhbgrtavpfR', (
        '15141a 302735 594859 92909e d9d9df e7e5e3 fff6df '
        '654229 af7335 e3a453 f9cc70 ffad25 806876 771723 c02024 ff4630').split(), strict=True))
    head = (SOURCES / 'comps-head.txt').read_text()
    feet = [ground_strides.pixel_tile(tile, dict(zip('#bgrtc', '19151a 63340e a8601a d68d31 f3bd55 ffe0ab'.split())))
            for tile in (SOURCES / 'comps-feet.txt').read_text().strip().split('\n\n')]
    legs = [comps_leg(i, feet) for i in range(8)]
    for i, name in enumerate(('run0', 'run0a', 'run0b', 'run0c',
                              'run1', 'run1a', 'run1b', 'run1c', 'sleep')):
        resting = name == 'sleep'
        phase = i % 8
        body, reach = comps_body(pose, phase, resting)
        face = ground_strides.pixel_tile(head, {**colors, 'a': colors['m']} if resting else colors)
        body.alpha_composite(face, (16, 2 - reach))
        frame = legs[5 if resting else phase].copy()
        opposite = 5 if resting else (phase + 4) % 8
        frame.alpha_composite(legs[opposite].transpose(Image.Transpose.FLIP_LEFT_RIGHT))
        frame.alpha_composite(body)
        frame.save(OUTPUT / f'mount_comps_{name}.png')


def export(species, poses, size, shading=None):
    def prepare(pose, resting=False, rise=0):
        frame = pose.resize(size, Image.Resampling.BOX)
        alpha = frame.getchannel('A').point(lambda a: 255 if a >= 128 else 0)
        frame.putalpha(alpha)
        if shading is not None:
            shade_trike(frame, shading, rise, resting)
        else:
            overhead_eyes(frame, species, resting)
        return frame

    prepare(poses[0], resting=True).save(OUTPUT / f'mount_{species}_sleep.png')
    if species == 'ankylo':
        ground_strides.export_ankylo(prepare(poses[0]), OUTPUT)
        return

    front = trike_feet('trike-front-feet.txt', (
        (4, 77), (1, 78), (0, 73), (2, 69), (5, 68), (6, 70), (6, 72), (5, 75)), size[0])
    hind = trike_feet('trike-hind-feet.txt', (
        (5, 114), (3, 116), (1, 112), (1, 107), (3, 104), (5, 106), (6, 109), (6, 112)), size[0])
    for index, pose in enumerate(poses):
        direction = 1 if index == 0 else -1
        steps = (
            ('', pose, 0, 0, 0),
            ('a', pose, .20, .71, 1),
            ('b', pose, .50, 1, 2),
            ('c', poses[1 - index], -.20, .71, 1),
        )
        for i, (suffix, source, swing, lift, rise) in enumerate(steps):
            if i:
                source = trike_body(source, size, direction * swing, direction * lift, rise)
            frame = trike_legs(prepare(source, rise=rise), front, hind, index * 4 + i)
            frame.save(OUTPUT / f'mount_trike_run{index}{suffix}.png')


def paintwork_row(y, landmarks):
    for (start, top), (end, bottom) in zip(landmarks, landmarks[1:]):
        if y <= end:
            progress = max(0, (y - start) / (end - start))
            return round(top + (bottom - top) * progress)
    return landmarks[-1][1]


def paint_pose(source, crop, size, art, landmarks):
    frame = source.crop(crop).resize(size, Image.Resampling.BOX)
    source_rows = frame.load()
    paint_rows = art.load()
    for y in range(frame.height):
        visible = [x for x in range(frame.width) if source_rows[x, y][3] >= 128]
        source_y = crop[1] + (y + .5) * (crop[3] - crop[1]) / frame.height
        ref_y = paintwork_row(source_y, landmarks)
        painted = [x for x in range(art.width) if paint_rows[x, ref_y][3] >= 128]
        for x in range(frame.width):
            r, g, b, a = source_rows[x, y]
            if a < 128:
                source_rows[x, y] = (0, 0, 0, 0)
            elif painted and max(r, g, b) > 40:
                progress = (x - visible[0]) / max(1, visible[-1] - visible[0])
                sample = round(painted[0] + progress * (painted[-1] - painted[0]))
                pr, pg, pb, pa = paint_rows[sample, ref_y]
                weight = .76 if pa >= 128 else 0
                source_rows[x, y] = (*map(round, (r + (pr - r) * weight,
                                                  g + (pg - g) * weight,
                                                  b + (pb - b) * weight)), 255)
            else:
                source_rows[x, y] = (r, g, b, 255)
    return frame


def blue_plumage(frame, palette, body_only=False):
    pixels = frame.load()
    for y in range(frame.height):
        for x in range(frame.width):
            r, g, b, alpha = pixels[x, y]
            value = round(.21 * r + .72 * g + .07 * b)
            keep_amber = not body_only or y < 30
            if not alpha or value < 36 or (keep_amber and r > g * 1.15 and b < g * .65):
                continue  # Preserve the outline, amber eyes and claws.
            pixels[x, y] = (*palette[value], alpha)
    return frame


def blue_palette(reference):
    # Match the blue paintover across all poses without changing registration.
    stops = [(35, (11, 22, 53)), (95, reference.getpixel((397, 730))[:3]),
             (165, reference.getpixel((500, 140))[:3]),
             (218, reference.getpixel((466, 485))[:3]),
             (255, reference.getpixel((227, 416))[:3])]
    palette = [(11, 22, 53)] * stops[0][0]
    for (lo, dark), (hi, light) in zip(stops, stops[1:]):
        for value in range(lo, hi):
            t = (value - lo) / (hi - lo)
            palette.append(tuple(round(a + t * (b - a)) for a, b in zip(dark, light)))
    palette.append(stops[-1][1])
    return palette


def dein_body(source, opposite, crop):
    # The common silhouette of the two drawings excludes the projecting knee
    # and the back of the hock. Keep one continuous set of tail feathers.
    left, top, right, _ = crop
    hips = (left, top + 510, right, top + 870)
    outline = ImageChops.darker(source.crop(hips).getchannel('A'),
                               opposite.crop(hips).getchannel('A'))
    alpha = source.getchannel('A')
    alpha.paste(outline, hips)
    # Separate the inner sickle claw from the first overlapping tail plume.
    edge = [(238, 870), (238, 1035), (244, 1052), (246, 1074), (235, 1086),
            (226, 1120), (0, 1120), (0, 870)]
    ImageDraw.Draw(alpha).polygon([(left + x, top + y) for x, y in edge], 0)
    source.putalpha(alpha)


def dein_pose(body, phase, jumping):
    # Shoulder action leads the wing tips. The rider sits on the centreline
    # at y=72. The airborne sequence plays once from takeoff to landing.
    swing = (1, .71, 0, -.71, -1, -.71, 0, .71)[phase]
    lag = (0, .71, 1, .71, 0, -.71, -1, -.71)[phase]
    if jumping:
        span = (.56, .8, .95, 1, 1, .94, .78, .56)[phase]
        sweep = (3, 1, -2, -5, -3, 0, 3, 4)[phase]
        bob = (1, 0, 0, 1, 1, 2, 2, 1)[phase]
        swing *= .35
        lag *= .35
    else:
        span = (1, 1.1, 1.18, 1.1)[phase % 4]
        sweep = (1, 0, -1, 0)[phase % 4]
        bob = (1, 0, 1, 2)[phase % 4]

    columns = (0, 23, 31, 42, 50, 73)
    grid = []
    for y, wing, hip in ((0, 0, 0), (26, 0, 0), (31, 1, 0), (59, 1, 0),
                         (63, 0, 0), (72, 0, .6), (83, 0, 1), (97, 0, 0)):
        row = []
        for x, side in zip(columns, (-1, -1, 0, 0, 1, 1)):
            reach = x - min(50, max(23, x))
            source_x = x + wing * reach * (1 / span - 1) - hip * lag
            dy = bob if y <= 27 else 0
            dy += wing * (sweep + 3 * side * swing) * abs(reach) / (23 if jumping else 12)
            dy -= hip * side * 3 * swing
            row.append((source_x, y - dy))
        grid.append((y, row))

    # Follow the centre of the painted shaft. The base turns first, the
    # trailing fan keeps travelling through the next footfall.
    for y, spine, bend, trail in ((107, 37, 1, 0), (123, 36, 3, 0),
                                  (142, 34, 1, -2), (157, 30, -5, -4),
                                  (175, 24, -11, -7), (194, 19, -15, -10)):
        shift = 36.5 + bend * swing + trail * lag - spine
        grid.append((y, [(x - shift, y) for x in columns]))
    return warp_pose(body, columns, grid, 1, 1)


def dein_leg(pose, talons):
    knee, hock, foot, claw = pose
    leg = Image.new('RGBA', (73, 194))
    draw = ImageDraw.Draw(leg)
    # Short scaled metatarsus. The toes fold forward under the hock in recovery.
    for dx, color in enumerate(('#101423', '#816348', '#bc955c', '#534331', '#101423'), -2):
        draw.line([(x + dx, y) for x, y in (hock, foot)], color)

    # The feathered calf bulges out from the hip and tapers into a rounded
    # hock. Keep its volume as the leg foreshortens underneath the body.
    for y in range(knee[1] - 3, hock[1] + 2):
        t = max(0, min(1, (y - knee[1]) / (hock[1] - knee[1])))
        x = round(knee[0] + (hock[0] - knee[0]) * t - 6 * t * (1 - t))
        radius = min(y - knee[1] + 5, round(6 - 3.4 * t * t))
        if y > hock[1]:
            radius = 2
        left = x - radius
        draw.line((left, y, x + radius, y), '#0b1635')
        draw.line((left + 1, y, x + radius - 1, y), '#132d69')
        draw.line((left + 2, y, x + radius - 2, y), '#1b499c')
        if radius >= 4:
            shaft = left + 2 + int(4 * t) % 2
            draw.line((shaft, y, x, y), '#2364c7')
            if .04 < t < .38 or .49 < t < .76:
                draw.point((shaft, y), '#2583e0')
    heel = 6 if claw == 3 else 0
    leg.alpha_composite(talons[claw], (foot[0] - 5, foot[1] - heel))
    return leg


def export_dein_cycle(body, name, talons):
    # Knee, hock, toe pad and claw drawing. On landing the leading foot
    # opens while the other is still tucked behind the haunch.
    jumping = name == 'jump'
    run = (
        ((24, 80), (21, 103), (23, 110), 0),
        ((23, 77), (20, 101), (21, 106), 1),
        ((22, 73), (20, 97), (19, 99), 2),
        ((21, 69), (21, 93), (19, 90), 3),
        ((22, 66), (24, 90), (23, 83), 3),
        ((23, 68), (25, 94), (24, 88), 3),
        ((24, 72), (25, 99), (23, 98), 3),
        ((24, 77), (23, 102), (24, 106), 1),
    )
    tuck = (
        ((24, 78), (22, 102), (23, 108), 1),
        ((23, 75), (21, 100), (22, 104), 2),
        ((22, 72), (21, 97), (20, 99), 2),
        ((22, 70), (22, 95), (21, 96), 2),
        ((22, 69), (23, 93), (22, 93), 2),
    )
    for phase, suffix in enumerate(('0', '0a', '0b', '0c', '1', '1a', '1b', '1c')):
        if jumping:
            left = tuck[(0, 1, 2, 3, 4, 4, 3, 2)[phase]]
            right = tuck[(2, 3, 4, 4, 3, 2, 1, 0)[phase]]
        else:
            left, right = run[phase], run[(phase + 4) % 8]
        frame = dein_leg(left, talons)
        frame.alpha_composite(dein_leg(right, talons).transpose(Image.Transpose.FLIP_LEFT_RIGHT))
        frame.alpha_composite(dein_pose(body, phase, jumping))
        frame.save(OUTPUT / f'mount_dein_{name}{suffix}.png')


def export_dein():
    with Image.open(SOURCES / 'dein-pter-paintover.png') as sheet:
        dein = sheet.crop((265, 0, 632, sheet.height)).convert('RGBA')
    with Image.open(SOURCES / 'dein-blue-palette.png') as reference:
        palette = blue_palette(reference)
    dein_crop, dein_size = (490, 784, 1110, 2434), (73, 194)
    dein_rows = ((794, 31), (908, 107), (1080, 217), (1180, 270), (1275, 319),
                 (1460, 396), (1600, 480), (1760, 560), (1880, 630), (2421, 930))
    colors = dict(zip('#xbogth', '0c0e18 23283c 534331 816348 bc955c e6c887 647693'.split()))
    talons = [ground_strides.pixel_tile(tile, colors) for tile in
              (SOURCES / 'dein-talons.txt').read_text().strip().split('\n\n')]
    for index, name in ((1, 'run'), (3, 'jump')):
        with Image.open(SOURCES / f'chilong{index}.png') as original:
            source = original.convert('RGBA')
        with Image.open(SOURCES / f'chilong{index + 1}.png') as opposite:
            dein_body(source, opposite.convert('RGBA'), dein_crop)
        body = paint_pose(source, dein_crop, dein_size, dein, dein_rows)
        blue_plumage(body, palette, body_only=True)
        if name == 'run':
            # Both feet rest under the haunches at the swap point.
            rest = dein_leg(((23, 72), (23, 97), (22, 96), 2), talons)
            rest.alpha_composite(rest.transpose(Image.Transpose.FLIP_LEFT_RIGHT))
            rest.alpha_composite(body)
            overhead_eyes(rest, 'dein', resting=True)
            rest.save(OUTPUT / 'mount_dein_sleep.png')
        overhead_eyes(body, 'dein', resting=False)
        export_dein_cycle(body, name, talons)

    # Register both overhead bodies to the running pose. The release tip is
    # 116 px right and 16 px above the Unity pivot, pointing along local +X.
    with Image.open(SOURCES / 'dein-tail-whip.png') as sheet:
        for index, (left, right, spine) in enumerate(((0, 887, 437), (887, 1774, 1151))):
            cell = sheet.convert('RGBA').crop((left, 0, right, sheet.height))
            center = spine - left
            frame = cell.crop((center - 610, 23, center + 610, 993)).resize(
                (244, 194), Image.Resampling.BOX)
            frame.putalpha(frame.getchannel('A').point(lambda a: 255 if a >= 128 else 0))
            blue_plumage(frame, palette)
            overhead_eyes(frame, 'dein', resting=False)
            frame.save(OUTPUT / f'mount_dein_fire{index}.png')


def export_trike():
    size = (86, 198)
    with Image.open(SOURCES / 'triceratops-hide.png') as art:
        shading = art.convert('RGBA').crop((230, 181, 762, 1415)).resize(size, Image.Resampling.BOX)
    trike = []
    for index in (1, 2):
        with Image.open(SOURCES / f'sanjiaolong{index}.png') as art:
            trike.append(art.convert('RGBA').crop((454, 490, 1146, 2090)))
    export('trike', trike, size, shading)


def export_ankylo():
    size = (65, 162)
    with Image.open(SOURCES / 'ankylosaurus-hide.png') as art:
        body = art.convert('RGBA').crop((171, 0, 821, art.height))
    # Register the painted tail to the rightmost stride key. Keep the
    # entire club on one offset so it stays rigid through the swing.
    sx, sy = body.width / size[0], body.height / size[1]
    columns = (0, size[0])
    offsets = ((0, 0), (93, 0), (108, 3.5), (124, 4.5), (162, 4.5))
    grid = [(y, [((x - dx) * sx, y * sy) for x in columns]) for y, dx in offsets]
    export('ankylo', [warp_pose(body, columns, grid, sx, sy)], size)


if __name__ == '__main__':
    export_comps()
    export_trike()
    export_ankylo()
    ground_strides.export_rex(SOURCES, OUTPUT)
    ground_strides.export_para(SOURCES, OUTPUT)
    pterosaur.export(SOURCES, OUTPUT)
    export_dein()
