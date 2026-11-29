"""Export registered stride and rest poses for the artist-designed mounts."""
from pathlib import Path

from PIL import Image, ImageDraw

ART = Path(__file__).resolve().parent
OUTPUT = ART.parents[1] / 'Assets/Resources/Dino'
SOURCES = ART / 'dinosaur-poses'


def restore_trike_socket(frame, edge, side):
    # Use undamaged skin at either end of each scanline. Sampling each row
    # separately preserves the light falloff from the brow to the horn base.
    spans = ((25, 1, 2), (26, 0, 3), (27, 0, 4), (28, 0, 4),
             (29, 1, 5), (30, 2, 5), (31, 4, 5))
    edge_top = frame.getpixel((edge, 25))
    edge_bottom = frame.getpixel((edge, 29))
    for y, first, last in spans:
        # The old amber also reached the rim here, so take the edge color
        # from the clean rows above and below it.
        if first == 0:
            outer = tuple(round(a + (b - a) * (y - 25) / 4) for a, b in zip(edge_top, edge_bottom))
        else:
            outer = frame.getpixel((edge + (first - 1) * side, y))
        inner = frame.getpixel((edge + (last + 1) * side, y))
        for offset in range(first, last + 1):
            weight = (offset - first + 1) / (last - first + 2)
            rgb = tuple(round(a + (b - a) * weight) for a, b in zip(outer[:3], inner[:3]))
            frame.putpixel((edge + offset * side, y), (*rgb, 255))


def overhead_eyes(frame, species, resting):
    draw = ImageDraw.Draw(frame)
    # Blend the original sockets into the skin, then place the visible iris on the
    # head silhouette. The trike's horns sit outside that head contour.
    if species == 'trike':
        for x, side in ((25, 1), (60, -1)):
            restore_trike_socket(frame, x, side)
            draw.line([(x + side, 23), (x, 24), (x, 25), (x + side, 25)], fill='#1c2715')
            if not resting:
                draw.point((x, 24), fill='#b99142')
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


def trike_stride(pose):
    # Move the outside legs in opposite directions, keeping the shaded torso
    # registered. The reference stride changes which shoulder is advanced.
    xs = (0, 65, 175, 325, 435, 500)
    ys = (0, 405, 520, 660, 790, 900, 990, 1220)
    mesh = []
    for top, bottom in zip(ys, ys[1:]):
        for left, right in zip(xs, xs[1:]):
            corners = []
            for x, y in ((left, top), (left, bottom), (right, bottom), (right, top)):
                stride = {520: 39, 660: 22, 790: -28, 900: -20}.get(y, 0)
                side = 1 if x <= 65 else -1 if x >= 435 else 0
                # Shift the tip left-to-right without flipping its lighting.
                tail = max(0, y - 990) * .18
                corners.extend((x - tail, y + stride * side))
            mesh.append(((left, top, right, bottom), tuple(corners)))
    return pose.transform(pose.size, Image.Transform.MESH, mesh, Image.Resampling.BILINEAR)


def export(species, poses, size):
    for index, pose in enumerate(poses):
        frame = pose.resize(size, Image.Resampling.BOX)
        alpha = frame.getchannel('A').point(lambda a: 255 if a >= 128 else 0)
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
    with Image.open(SOURCES / 'triceratops-shaded.png') as art:
        pose = art.crop((245, 195, 745, 1415))
        export('trike', (pose, trike_stride(pose)), (86, 198))
    ankylo = []
    for index in (1, 2):
        with Image.open(SOURCES / f'jialong{index}.png') as art:
            ankylo.append(art.convert('RGBA').crop((510, 730, 1090, 2228)))
    export('ankylo', ankylo, (65, 162))
