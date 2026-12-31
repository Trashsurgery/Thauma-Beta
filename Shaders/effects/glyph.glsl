// Glyph (the picture as characters): the screen cut into cells, each drawn as one of ten marks
// chosen by how bright that patch is: nothing, a dot, a colon, a dash, a plus, a cross, a ring,
// a star, a hash and a filled square, in order of how much of the cell they ink. Knob A cell size
// (8, 12, 16, 24, 32 or 48 pixels of a 1080-line picture), knob B contrast (how far the marks spread over
// the ramp: from a narrow middle range to all ten from a little brightness), knob C ink (white
// marks to marks in the patch's own colour, brought up to full brightness, since the mark's size
// already carries the brightness), knob D picture under (from a black ground to the picture
// itself at half brightness under the marks). A cell's brightness is the mean of sixteen reads
// spread over it, and a cell between two marks blends them, so the grid never flickers as
// things move through it. The marks are Thauma's own strokes, drawn by distance; no font is used.
// The amount fades it in. Thauma's own maths (study note effect-glyph.md: words only).
#define kGlyphStroke (0.075 * exp2((uDetail - 0.5) * 2.0))  // half a stroke's width, in cells

float glyphSegment(vec2 p, vec2 a, vec2 b) {
    vec2 pa = p - a, ba = b - a;
    float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
    return length(pa - ba * h);
}

// The distance from `p` (in cells, -0.5..0.5 across) to mark `i`; inside is below zero.
// Knob 6 Set (effect upgrades train G, 13 Nov 2026), a list of three: 0 dots (a disc that grows
// with the brightness, from nothing to the whole cell), 1 the ten marks (the old set, the middle of
// the knob), 2 squares (a square that grows the same way).
// Sets 3 to 7 (knobs set A, 15 Nov 2026; look format 19 keeps an old look's set): shade blocks (a
// four by four grid of small squares filling in a fixed order), hatching (diagonal lines thickening,
// then crossed), a dot matrix (three by three dots lighting from the middle out), arrows (an upward
// arrow growing and thickening) and circuit marks (a via, then traces running to the cell's edges so
// neighbours join up: a stub, a straight, a corner, a tee, a cross, a cross on a pad, a chip with
// pins, a solid pad). All drawn here, by distance, as the old marks are.
const int kGlyphShadeOrder[16] = int[16](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
const int kGlyphDotRank[9] = int[9](1, 5, 3, 7, 0, 8, 4, 6, 2);
float glyphMarkMore(int set, int i, vec2 p) {
    float f = float(i) / 9.0;
    if (set == 3) {
        ivec2 sub = ivec2(clamp(floor((p + 0.5) * 4.0), 0.0, 3.0));
        vec2 local = p + 0.5 - (vec2(sub) + 0.5) / 4.0;
        bool on = kGlyphShadeOrder[sub.y * 4 + sub.x] < int(ceil(f * 16.0 - 0.01));
        return on ? max(abs(local.x), abs(local.y)) - 0.115 : 1.0;
    }
    if (set == 4) {
        float w = 0.025 + 0.1 * f;
        float a = abs(fract((p.x + p.y) * 2.1213) - 0.5) / 2.1213 - w;
        if (i < 5) return a;
        float b = abs(fract((p.x - p.y) * 2.1213) - 0.5) / 2.1213 - w;
        return min(a, b);
    }
    if (set == 5) {
        ivec2 sub = ivec2(clamp(floor((p + 0.5) * 3.0), 0.0, 2.0));
        vec2 local = p + 0.5 - (vec2(sub) + 0.5) / 3.0;
        return kGlyphDotRank[sub.y * 3 + sub.x] < i ? length(local) - 0.13 : 1.0;
    }
    if (set == 6) {
        float s = 0.35 + 0.65 * f, w = kGlyphStroke * (0.7 + 0.8 * f);
        float shaft = glyphSegment(p, vec2(0.0, -0.42 * s), vec2(0.0, 0.4 * s));
        float head = min(glyphSegment(p, vec2(0.0, 0.42 * s), vec2(-0.26 * s, 0.14 * s)), glyphSegment(p, vec2(0.0, 0.42 * s), vec2(0.26 * s, 0.14 * s)));
        return min(shaft, head) - w;
    }
    // Circuit marks.
    float w = kGlyphStroke;
    float left = glyphSegment(p, vec2(-0.5, 0.0), vec2(0.0, 0.0)), right = glyphSegment(p, vec2(0.0, 0.0), vec2(0.5, 0.0));
    float up = glyphSegment(p, vec2(0.0, 0.0), vec2(0.0, 0.5)), down = glyphSegment(p, vec2(0.0, -0.5), vec2(0.0, 0.0));
    float via = abs(length(p) - 0.12) - w;
    if (i == 1) return via;
    if (i == 2) return min(left - w, via);
    if (i == 3) return min(left, right) - w;
    if (i == 4) return min(left, up) - w;
    if (i == 5) return min(min(left, right), up) - w;
    if (i == 6) return min(min(left, right), min(up, down)) - w;
    if (i == 7) return min(min(min(left, right), min(up, down)) - w, length(p) - 0.16);
    vec2 q = abs(p);
    if (i == 8) {
        float chip = abs(max(q.x, q.y) - 0.24) - w;
        float pins = min(glyphSegment(q, vec2(0.12, 0.24), vec2(0.12, 0.46)), glyphSegment(q, vec2(0.24, 0.12), vec2(0.46, 0.12))) - w;
        return min(chip, pins);
    }
    return max(q.x, q.y) - 0.38;
}

float glyphMark(int i, vec2 p) {
    if (i <= 0) return 1.0;
    if (uChoice2.x == 0) return length(p) - 0.5 * float(i) / 9.0;
    if (uChoice2.x == 2) return max(abs(p.x), abs(p.y)) - 0.45 * float(i) / 9.0;
    if (uChoice2.x >= 3) return glyphMarkMore(uChoice2.x, i, p);
    if (i == 1) return length(p) - 0.11;
    if (i == 2) return min(length(p - vec2(0.0, 0.22)), length(p + vec2(0.0, 0.22))) - 0.09;
    float plus = min(glyphSegment(p, vec2(-0.3, 0.0), vec2(0.3, 0.0)), glyphSegment(p, vec2(0.0, -0.3), vec2(0.0, 0.3))) - kGlyphStroke;
    float cross = min(glyphSegment(p, vec2(-0.26), vec2(0.26)), glyphSegment(p, vec2(-0.26, 0.26), vec2(0.26, -0.26))) - kGlyphStroke;
    if (i == 3) return glyphSegment(p, vec2(-0.28, 0.0), vec2(0.28, 0.0)) - kGlyphStroke;
    if (i == 4) return plus;
    if (i == 5) return cross;
    if (i == 6) return abs(length(p) - 0.28) - kGlyphStroke;
    if (i == 7) return min(plus, cross);
    if (i == 8) {
        float a = min(glyphSegment(p, vec2(-0.15, -0.36), vec2(-0.15, 0.36)), glyphSegment(p, vec2(0.15, -0.36), vec2(0.15, 0.36)));
        float b = min(glyphSegment(p, vec2(-0.36, -0.15), vec2(0.36, -0.15)), glyphSegment(p, vec2(-0.36, 0.15), vec2(0.36, 0.15)));
        return min(a, b) - kGlyphStroke;
    }
    vec2 q = abs(p) - 0.36;
    return max(q.x, q.y);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    // 32 and 48 pixels added at the end (knobs set A, 15 Nov 2026), twice as far zoomed in.
    const float sizes[6] = float[6](8.0, 12.0, 16.0, 24.0, 32.0, 48.0);
    float cellPx = sizes[uChoice.x] * uPixelScale;
    vec2 size = vec2(textureSize(uPicture, 0));
    vec2 pixel = uv * size;
    vec2 cell = floor(pixel / cellPx);
    vec2 p = (pixel - (cell + 0.5) * cellPx) / cellPx;
    // Knob 7 Rain (effect upgrades train J, 13 Nov 2026): the marks fall down the screen. Still in
    // the middle; to the right they slide down through their cells and come round from the top, one
    // to four cells a cycle of the effect's clock (whole, so the wrap never jumps), each column at
    // its own offset; to the left they rise. The cells still read the picture where they are.
    if (abs(uKnob2.y - 0.5) > 1e-4) {
        float side = uKnob2.y - 0.5;
        float cells = sign(side) * ceil(abs(side) * 8.0 - 1e-4);
        float drop = side * 0.5 + cells * uPhase + abs(side) * 2.0 * cellRandom(ivec2(cell.x, 0), 0x52414eu);
        p.y = fract(p.y + 0.5 + drop) - 0.5;
    }

    // The cell's colour: sixteen reads spread over it, each the mean of four pixels.
    vec3 c = vec3(0.0);
    for (int j = 0; j < 4; ++j)
        for (int i = 0; i < 4; ++i) c += texture(uPicture, ((cell + (vec2(i, j) + 0.5) / 4.0) * cellPx) / size).rgb;
    c /= 16.0;

    float light = toScreen(vec3(lum(c))).x;
    float contrast = mix(0.5, 3.0, uKnob.y);
    float k = clamp((light - 0.5) * contrast + 0.5, 0.0, 1.0) * 9.0;
    // Scramble (knob 8, knobs set A, 15 Nov 2026): cells take a mark they did not earn, for a spell
    // of a quarter of the effect's clock (a second at its pace, so a cell changes at most once a
    // second, two and a half at Yin-Yang's top: under the flash limit), each cell's spells set off
    // its own way. Toward the right a growing share of the cells (all at the end) shows a random
    // mark; toward the left each shows the mark of a cell up to two away. Every mark as earned in the
    // middle. The clock's four spells a turn are whole, so the wrap never jumps.
    if (abs(uKnob2.z - 0.5) > 1e-4) {
        float t = abs(uKnob2.z - 0.5) * 2.0;
        ivec2 ic = ivec2(cell);
        float spell = mod(floor(4.0 * uPhase + 4.0 * cellRandom(ic, 0x5c4a3bu)), 4.0);
        ivec2 key = ic * 4 + ivec2(int(spell), 0);
        if (cellRandom(key, 0x5c4a3cu) < t) {
            if (uKnob2.z > 0.5) {
                k = floor(cellRandom(key, 0x5c4a3du) * 9.0) + 1.0;
            } else {
                vec2 other = cell + floor(vec2(cellRandom(key, 0x5c4a3eu), cellRandom(key, 0x5c4a3fu)) * 5.0) - 2.0;
                vec3 o = texture(uPicture, ((other + 0.5) * cellPx) / size).rgb;
                k = clamp((toScreen(vec3(lum(o))).x - 0.5) * contrast + 0.5, 0.0, 1.0) * 9.0;
            }
        }
    }
    int lo = int(min(floor(k), 8.0));
    float between = smoothstep(0.3, 0.7, k - float(lo));
    // On a picture under 1080 lines a pixel is read at up to 4 by 4 points, each softened over
    // its own width, so a mark inks the same share of its cell at every picture size (softened
    // over a whole real pixel, thin strokes on a small picture swelled and the picture came out
    // brighter). At 1080 lines and over it is one point, as it always was.
    int n = int(clamp(ceil(sizes[uChoice.x] / cellPx - 0.01), 1.0, 4.0));
    float aa = 1.0 / (cellPx * float(n));
    float inked = 0.0;
    for (int j = 0; j < n; ++j)
        for (int i = 0; i < n; ++i) {
            vec2 q = p + ((vec2(i, j) + 0.5) / float(n) - 0.5) / cellPx;
            float inkA = 1.0 - smoothstep(-aa, aa, glyphMark(lo, q));
            float inkB = 1.0 - smoothstep(-aa, aa, glyphMark(lo + 1, q));
            inked += mix(inkA, inkB, between);
        }
    inked /= float(n * n);

    vec3 ink = mix(vec3(1.0), min(c / max(maxChannel(c), 1e-4), vec3(1.0)), uKnob.z);
    // Tint (knob 9, knobs set A, 15 Nov 2026): the ink turns to one hue, fully just off the middle,
    // terminal green next to the middle on either side and going round the wheel each way to its
    // opposite at the ends; dimmer ink gives a darker tint. As before in the middle.
    if (abs(uKnob2.w - 0.5) > 1e-4) {
        float side = uKnob2.w - 0.5;
        float hue = 2.2 + side * kTurn;  // green, about 126 degrees in OkLab
        vec3 tint = labToLinear(vec3(0.86, 0.2 * cos(hue), 0.2 * sin(hue)));
        tint = min(tint / max(maxChannel(tint), 1e-4), vec3(1.0));
        ink = mix(ink, tint * min(lum(ink) / max(lum(tint), 1e-4), 1.0), smoothstep(0.0, 0.06, abs(side)));
    }
    vec3 ground = 0.5 * base * uKnob.w;
    return fadeIn(base, mix(ground, ink, inked), uAmount);
}
