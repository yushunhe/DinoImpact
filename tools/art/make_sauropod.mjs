// Export a 16-frame walk from the dorsal sprite (Node + ImageMagick 7).
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const source = fileURLToPath(new URL('dinosaur-poses/sauropod.png', import.meta.url));
const output = fileURLToPath(new URL('../../Assets/Resources/Dino/', import.meta.url));
const width = 2172, height = 724;
const skin = execFileSync('magick', [source, '-depth', '8', 'rgba:-'], { maxBuffer: 8 << 20 });
if (skin.length !== width * height * 4) throw new Error('Unexpected sauropod sprite size');

function smooth(start, end, value) {
    const t = Math.min(1, Math.max(0, (value - start) / (end - start)));
    return t * t * (3 - 2 * t);
}

// Blend the far and near poses only inside the shoulders and hips.
// Follow the contour at each joint so the markings on the back stay fixed.
function legBlend(x, distance, front, hind) {
    if (front && x < 950) {
        const joint = 115 + 19 * smooth(780, 885, x);
        return smooth(625, 680, x) * smooth(950, 931, x)
            * smooth(joint - 18, joint + 14, distance);
    }
    if (hind && x > 960) {
        const joint = 160 - 39 * smooth(1080, 1175, x) - 15 * smooth(1240, 1280, x);
        return smooth(965, 989, x) * smooth(1307, 1289, x)
            * smooth(joint - 16, joint + 14, distance);
    }
    return 0;
}

function paintPose(front, hind, phase) {
    const frame = Buffer.alloc(skin.length);
    // Follow through at each extreme. The four original tail positions are
    // reached at quarter turns, with the tip lagging behind the hips.
    const swing = 66 * (1 - Math.cos(phase) - Math.sin(phase));
    const nod = 6 * Math.sin(2 * phase);
    for (let x = 0; x < width; x++) {
        const offset = Math.round(swing * Math.max(0, (x - 1510) / 646) ** 3
            + nod * smooth(635, 0, x));
        // Align the four pads with the original contact ellipses.
        const mirror = height + Math.round(10 * smooth(894, 936, x) * smooth(972, 944, x));
        const depth = 21 * smooth(620, 685, x) * smooth(880, 775, x)
            + 9 * smooth(950, 1000, x) * smooth(1320, 1220, x);
        const toe = 14 * smooth(600, 660, x) * smooth(750, 685, x)
            + 14 * smooth(925, 990, x) * smooth(1260, 1130, x)
            + 16 * smooth(1080, 1120, x) * smooth(1190, 1130, x);
        for (let y = Math.max(80, offset); y < 650; y++) {
            const distance = Math.abs(y - height / 2);
            const sx = x + Math.round(toe * smooth(98, 175, distance));
            const sy = y - Math.sign(y - height / 2) * Math.round(depth * smooth(114, 219, distance));
            const body = 4 * (sy * width + sx);
            const opposite = 4 * ((mirror - sy) * width + sx);
            const dest = 4 * ((y - offset) * width + x);
            let blend = legBlend(x, distance, front, hind);
            if (skin[body + 3] < 128 || skin[opposite + 3] < 128) blend = Math.round(blend);
            for (let channel = 0; channel < 4; channel++) {
                const value = skin[body + channel] * (1 - blend) + skin[opposite + channel] * blend;
                frame[dest + channel] = Math.round(value);
            }
        }
    }
    return frame;
}

// Between keys only one pair steps. Swing the advancing foot around the
// planted one, with the wrist following the shoulder and the toes leading.
function stepPair(frame, front, direction, progress, lift) {
    const stride = front ? 92 : 132;
    const root = front ? 800 : 1122;
    const result = Buffer.from(frame);
    for (const side of [-1, 1]) {
        const advancing = side === -direction;
        const dx = (advancing ? -1 : 1) * stride * progress;
        const reach = (advancing ? 12 : -4) * lift;
        const dy = (reach + (front ? 0 : (advancing ? 10 : -10) * progress)) * height / 608;
        for (let d = 90; d < 280; d++) {
            const y = height / 2 + side * d;
            const joint = smooth(front ? 95 : 120, front ? 158 : 182, d);
            const toes = dx < 0 ? joint : smooth(front ? 87 : 103, front ? 119 : 144, d);
            for (let x = root - 210; x < root + 210; x++) {
                const bend = joint + (toes - joint) * smooth(root + 2, root - 48, x);
                const weight = bend * smooth(210, 77, Math.abs(x - root));
                const sx = x - Math.round(dx * weight);
                const sy = y - side * Math.round(dy * weight * smooth(120, 173, d));
                const src = 4 * (sy * width + sx);
                const dest = 4 * (y * width + x);
                frame.copy(result, dest, src, src + 4);
            }
        }
    }
    return result;
}

function savePose(name, frame) {
    // Trim only the empty top and bottom margins, keeping the torso pivot
    // and full native pixel density across the 16 textures.
    execFileSync('magick', [
        '-size', width + 'x' + height, '-depth', '8', 'rgba:-',
        '-sample', '2172x608!', '-background', 'none', '-extent', '2560x480-160+64',
        '-channel', 'A', '-threshold', '45%', '+channel',
        '-strip', 'PNG32:' + output + 'enemy_sauropod_walk' + name + '.png',
    ], { input: frame });
}

const keys = [
    { name: '1', front: false, hind: false },
    { name: '2', front: false, hind: true },
    { name: '4', front: true, hind: true },
    { name: '3', front: true, hind: false },
];
// Same three passing poses per footfall as the Triceratops.
const steps = [['', 0, 0], ['a', .2, .7], ['b', .5, 1], ['c', .8, .7]];
for (const [index, key] of keys.entries()) {
    const next = keys[(index + 1) % keys.length];
    const front = key.front !== next.front;
    const direction = (front ? key.front : key.hind) ? -1 : 1;
    for (const [step, [suffix, travel, lift]] of steps.entries()) {
        const pose = travel <= .5 ? key : next;
        const phase = (index + step / steps.length) * 2 * Math.PI / keys.length;
        const frame = paintPose(pose.front, pose.hind, phase);
        const distance = travel <= .5 ? travel : travel - 1;
        savePose(key.name + suffix, suffix ? stepPair(frame, front, direction, distance, lift) : frame);
    }
}
