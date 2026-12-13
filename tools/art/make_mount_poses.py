"""Export registered stride and rest poses for the artist-designed mounts."""
from pathlib import Path

from PIL import Image, ImageDraw

ART = Path(__file__).resolve().parent
OUTPUT = ART.parents[1] / 'Assets/Resources/Dino'
SOURCES = ART / 'dinosaur-poses'


def restore_trike_socket(frame, edge, side):
    # Blend the white eye into the surrounding skin, row by row.
    for y in range(27, 32):
        outer = frame.getpixel((edge, y))
        inner = frame.getpixel((edge + 5 * side, y))
        for offset in range(1, 5):
            weight = offset / 5
            rgb = tuple(round(a + (b - a) * weight) for a, b in zip(outer[:3], inner[:3]))
            frame.putpixel((edge + offset * side, y), (*rgb, 255))


def overhead_eyes(frame, species, resting):
    draw = ImageDraw.Draw(frame)
    # Blend the original sockets into the skin, then place the visible iris on the
    # head silhouette. The trike's horns sit outside that head contour.
    if species == 'trike':
        for x, side in ((23, 1), (62, -1)):
            restore_trike_socket(frame, x, side)
            draw.line([(x + side, 26), (x, 27), (x, 28), (x + side, 28)], fill='#1c2715')
            if not resting:
                draw.point((x, 27), fill='#b99142')
    elif species == 'comps':
        for x, side in ((13, 1), (33, -1)):
            draw.polygon([(x + 3 * side, 16), (x + 7 * side, 16), (x + 9 * side, 19),
                          (x + 8 * side, 22), (x + 4 * side, 22), (x + 2 * side, 20)],
                         fill='#d0ccca')
            draw.line([(x + side, 17), (x, 18), (x, 19), (x + side, 19)], fill='#3a342d')
            if not resting:
                draw.point((x + side, 18), fill='#6a5542')
                draw.point((x, 18), fill='#b48a4c')
    elif species == 'ankylo':
        for x in (23, 41):
            draw.point((x, 11), fill='#322819' if resting else '#b2a078')
            draw.point((x, 12), fill='#322819')


def shade_trike(frame, shading):
    # Transfer only skin colors. The legs, tail and outline come from each
    # original drawing, with identical crop and origin across both frames.
    def skin_row(sprite, y):
        colors = {}
        for x in range(sprite.width):
            r, g, b, alpha = sprite.getpixel((x, y))
            if alpha >= 128 and g - r >= 8 and r > b:
                colors[x] = (r, g, b, alpha)
        return colors

    for y in range(70, frame.height):
        skin, tones = skin_row(frame, y), skin_row(shading, y)
        if len(skin) < 2 or len(tones) < 2:
            continue
        left, right = min(skin), max(skin)
        tone_left, tone_right = min(tones), max(tones)
        mix = min(1, (y - 70) / 6) * .62
        for x, color in skin.items():
            source_x = tone_left + round((x - left) * (tone_right - tone_left) / (right - left))
            tone = tones.get(source_x)
            if tone:
                rgb = tuple(round(a + (b - a) * mix) for a, b in zip(color[:3], tone[:3]))
                frame.putpixel((x, y), (*rgb, color[3]))


def export(species, poses, size, shading=None):
    for index, pose in enumerate(poses):
        frame = pose.resize(size, Image.Resampling.BOX)
        alpha = frame.getchannel('A').point(lambda a: 255 if a >= 128 else 0)
        if shading is not None:
            shade_trike(frame, shading)
        awake = frame.copy()
        overhead_eyes(awake, species, resting=False)
        awake.putalpha(alpha)
        awake.save(OUTPUT / f'mount_{species}_run{index}.png')
        if index == 0:
            overhead_eyes(frame, species, resting=True)
            frame.putalpha(alpha)
            frame.save(OUTPUT / f'mount_{species}_sleep.png')


def paintwork_row(y, landmarks):
    for (start, top), (end, bottom) in zip(landmarks, landmarks[1:]):
        if y <= end:
            progress = max(0, (y - start) / (end - start))
            return round(top + (bottom - top) * progress)
    return landmarks[-1][1]


def paint_pose(source, crop, size, art, landmarks, mirror_tail=False, sleeping=False):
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
                if mirror_tail and source_y > 1350:
                    progress = 1 - progress
                sample = round(painted[0] + progress * (painted[-1] - painted[0]))
                pr, pg, pb, pa = paint_rows[sample, ref_y]
                weight = .76 if pa >= 128 else 0
                if sleeping and source_y < 1000 and (min(r, g, b) > 215 or
                                                     (pr - pb > 50 and pg > 100)):
                    r, g, b = (62, 70, 83)
                    weight = 0
                source_rows[x, y] = (*map(round, (r + (pr - r) * weight,
                                                  g + (pg - g) * weight,
                                                  b + (pb - b) * weight)), 255)
            else:
                source_rows[x, y] = (r, g, b, 255)
    return frame


def blue_plumage(frame, palette):
    pixels = frame.load()
    for y in range(frame.height):
        for x in range(frame.width):
            r, g, b, alpha = pixels[x, y]
            value = round(.21 * r + .72 * g + .07 * b)
            if not alpha or value < 36 or (r > g * 1.15 and b < g * .65):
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


def flat_pter_pose(source, crop, size, membrane, sleeping=False):
    frame = source.crop(crop).resize(size, Image.Resampling.BOX)
    pixels = frame.load()
    for y in range(frame.height):
        for x in range(frame.width):
            r, g, b, alpha = pixels[x, y]
            if alpha < 128:
                pixels[x, y] = (0, 0, 0, 0)
            elif sleeping and y < 32 and min(r, g, b) > 175:
                pixels[x, y] = (101, 62, 16, 255)
            elif y >= 14 and 60 < r and g < 190 and .22 * r <= b <= .40 * r:
                # Merge the source's light and brown membrane fills. The
                # brown body, beak and thin outline retain their own colors.
                pixels[x, y] = (*membrane, 255)
            else:
                pixels[x, y] = (r, g, b, 255)
    return frame


def export_dein_and_pter():
    with Image.open(SOURCES / 'dein-pter-paintover.png') as sheet:
        dein = sheet.crop((265, 0, 632, sheet.height)).convert('RGBA')
    with Image.open(SOURCES / 'dein-blue-palette.png') as reference:
        palette = blue_palette(reference)
    with Image.open(SOURCES / 'pter-flat-membranes.png') as reference:
        membrane = reference.getpixel((400, 420))[:3]
    dein_crop, dein_size = (490, 784, 1110, 2434), (73, 194)
    dein_rows = ((794, 31), (908, 107), (1080, 217), (1180, 270), (1275, 319),
                 (1460, 396), (1600, 480), (1760, 560), (1880, 630), (2421, 930))
    for index, name in enumerate(('run0', 'run1', 'jump0', 'jump1')):
        with Image.open(SOURCES / f'chilong{index + 1}.png') as original:
            source = original.convert('RGBA')
            frame = paint_pose(source, dein_crop, dein_size, dein, dein_rows, index % 2 == 1)
            blue_plumage(frame, palette).save(OUTPUT / f'mount_dein_{name}.png')
            if index == 0:
                frame = paint_pose(source, dein_crop, dein_size, dein, dein_rows, sleeping=True)
                blue_plumage(frame, palette).save(OUTPUT / 'mount_dein_sleep.png')

    # Register both overhead bodies to the running pose. The release tip is
    # 116 px right and 16 px above the Unity pivot, pointing along local +X.
    with Image.open(SOURCES / 'dein-tail-whip.png') as sheet:
        for index, (left, right, spine) in enumerate(((0, 887, 437), (887, 1774, 1151))):
            cell = sheet.convert('RGBA').crop((left, 0, right, sheet.height))
            center = spine - left
            frame = cell.crop((center - 610, 23, center + 610, 993)).resize(
                (244, 194), Image.Resampling.BOX)
            frame.putalpha(frame.getchannel('A').point(lambda a: 255 if a >= 128 else 0))
            blue_plumage(frame, palette).save(OUTPUT / f'mount_dein_fire{index}.png')

    flight = (72, 780, 1528, 1580), (248, 136)
    ground = (550, 845, 1050, 1645), (85, 136)
    for index in range(4):
        flying = index < 2
        name = f'fly{index}' if flying else f'run{index - 2}'
        crop, size = flight if flying else ground
        with Image.open(SOURCES / f'yilong{index + 1}.png') as original:
            source = original.convert('RGBA')
            frame = flat_pter_pose(source, crop, size, membrane)
            frame.save(OUTPUT / f'mount_pter_{name}.png')
            if index == 2:
                frame = flat_pter_pose(source, crop, size, membrane, sleeping=True)
                frame.save(OUTPUT / 'mount_pter_sleep.png')


if __name__ == '__main__':
    with Image.open(SOURCES / 'ornithomimus-plumage.png') as art:
        pose = art.crop((307, 110, 685, 1469))
        alternate = pose.copy()
        hips = 540
        alternate.paste(pose.crop((0, hips, pose.width, pose.height)).transpose(
            Image.Transpose.FLIP_LEFT_RIGHT), (0, hips))
        export('comps', (pose, alternate), (47, 180))
    size = (86, 198)
    with Image.open(SOURCES / 'triceratops-shaded.png') as art:
        shading = art.convert('RGBA').crop((245, 195, 745, 1415)).resize(size, Image.Resampling.BOX)
    trike = []
    for index in (1, 2):
        with Image.open(SOURCES / f'sanjiaolong{index}.png') as art:
            trike.append(art.convert('RGBA').crop((454, 490, 1146, 2090)))
    export('trike', trike, size, shading)
    ankylo = []
    for index in (1, 2):
        with Image.open(SOURCES / f'jialong{index}.png') as art:
            ankylo.append(art.convert('RGBA').crop((510, 730, 1090, 2228)))
    export('ankylo', ankylo, (65, 162))
    export_dein_and_pter()
