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
