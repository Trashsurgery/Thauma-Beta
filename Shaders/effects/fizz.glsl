// Fizz: changes bubble in instead of fading in. Wherever the picture changes, the old picture
// breaks into round bubbles of mixed sizes that rise, wobble and pop one by one, and the new
// picture gathers between them. Each bubble has a dark edge, a lit rim and a glint, and bends what
// is inside it like a small lens. On a still picture a few bubbles keep streaming up (Simmer).
// The inputs are listed at the top of shaders/effects/common.glsl.
// Knob A rise: uKnob.x, runs the clock uPhase: the bubbles held still to streaming up.
// Knob B grain (shown as Size): uKnob.y, fine fizz to big bubbles.
// Knob C linger: uKnob.z, a change arrives in a tenth of a second, to the old picture hanging on 0.7 s.
// Knob D tint: uKnob.w, the plain old picture to bubbles tinted with Tint Hue (the rims always take a little of it).
// The fifth control, Hush: uDetail, every flicker fizzes, to only big changes (and fewer simmer).
// Knob 6 tint hue: uKnob2.x, the tint's colour round the whole wheel; it starts at the old green.
// Knob 7 simmer: uKnob2.y, how many bubbles stream up through a still picture, none to a full glass.
// Knob 8 lens: uKnob2.z, how much a bubble bends what is inside it, flat to a glass marble.
// It shows only the picture now or up to 0.7 s ago; the rims and glints add a little light,
// scaled by the light inside the bubble, and move smoothly, never all at once.
// 8 reads a pixel.
// Thauma's own maths.

// The bubble a point lies most inside: its centre, radius, how far out (0 centre, 1 rim), when in a
// change it pops (0..1 of the arrival), its simmer pick, and how far it is into its own burst.
struct FizzBubble {
    vec2 c;
    float r, d, pop, pick, burst;
};

// One lattice of bubbles. Each column climbs a whole number of rows a turn of the clock and its
// pattern repeats every that many rows, so the clock's wrap is seamless; every bubble wobbles and
// grows, bursts and is born again as it climbs, all from its height, so it never jumps. A bubble
// strays at most 0.22 of a cell from its cell's middle and is at most 0.754 of a cell across its
// half, so only the two nearer columns and the two nearer rows can reach the point.
void fizzLayer(vec2 q, float g, int kLo, int kSpan, uint salt, inout FizzBubble b) {
    float fx = q.x / g;
    int col0 = int(floor(fx));
    int colStep = fract(fx) < 0.5 ? -1 : 1;
    for (int i = 0; i < 2; ++i) {
        int col = col0 + i * colStep;
        int k = kLo + int(mixBits(uint(col) * 0x9e3779b9u + salt) % uint(kSpan));
        float shift = uPhase * float(k);
        float fy = q.y / g - shift;
        int row0 = int(floor(fy));
        int rowStep = fract(fy) < 0.5 ? -1 : 1;
        for (int j = 0; j < 2; ++j) {
            int row = row0 + j * rowStep;
            int rowId = row - k * int(floor(float(row) / float(k)));
            uint h = mixBits(uint(col) * 0x27d4eb2fu + uint(rowId) * 0x165667b1u + salt);
            float r1 = float(h & 255u) / 255.0, r2 = float((h >> 8) & 255u) / 255.0;
            float r3 = float((h >> 16) & 255u) / 255.0, r4 = float(h >> 24) / 255.0;
            float climb = (float(row) + shift) / float(k);  // height in repeats, the same either side of the wrap
            float tri = abs(fract(climb * 3.0 + r2) - 0.5) * 4.0 - 1.0;  // a smooth sway, three a repeat
            float wob = 0.12 * tri * (1.5 - 0.5 * tri * tri);
            vec2 c = g * vec2(float(col) + 0.5 + 0.2 * (r2 - 0.5) + wob, float(row) + 0.5 + 0.4 * (r3 - 0.5) + shift);
            vec2 off = q - c;
            float d2 = dot(off, off);
            float rTop = g * 0.58 * 1.3;
            if (d2 >= rTop * rTop * b.d * b.d) continue;
            float life = fract(climb * (1.0 + floor(r3 * 2.99)) + r4);
            float burst = smoothstep(0.86, 1.0, life);
            float r = g * mix(0.2, 0.58, r1 * r1) * smoothstep(0.0, 0.3, life) * (1.0 + 0.3 * burst);
            if (d2 >= r * r * b.d * b.d) continue;
            b.c = c;
            b.r = r;
            b.d = sqrt(d2) / max(r, 1e-6);
            b.pop = 0.04 + 0.8 * mix(r4, r1, 0.4);  // bigger bubbles tend to hang on longer
            b.pick = fract(r1 * 7.31 + r3 * 3.17);
            b.burst = burst;
        }
    }
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float a = uAmount;
    if (a <= 0.0) return base;
    float tint = uKnob.w, lens = uKnob2.z;
    // (1) The bubbles: a big lattice and a finer, slower one beneath it.
    vec2 q = toPlane(uv);
    float g = mix(0.022, 0.16, uKnob.y);
    FizzBubble b = FizzBubble(vec2(0.0), 0.0, 1.0, 1.0, 1.0, 0.0);
    fizzLayer(q, g, 10, 8, 0x51a3u, b);
    fizzLayer(q, 0.42 * g, 7, 6, 0xc72eu, b);
    bool inside = b.d < 1.0;
    // (2) How long ago this place changed, read at the bubble's centre so a bubble is whole: the
    // age of the oldest moment it still matches.
    vec2 at = inside ? toUV(b.c) : uv;
    float sc = mix(0.1, 0.7, uKnob.z) / 0.7;
    float h = mix(0.03, 0.25, uDetail);
    vec3 nowC = max(uFastFilled > 0 ? historySlice(uFast, uFastSlices, uFastHead, at, 0) : base, vec3(0.0));
    vec3 nowL = linearToLab(nowC);
    const float tk[4] = float[4](0.1, 0.2, 0.4, 0.7);
    float p = 0.0, chain = 1.0, prev = 0.0;
    for (int k = 0; k < 4; ++k) {
        vec3 then = linearToLab(max(pastFast(at, tk[k] * sc), vec3(0.0)));
        chain *= 1.0 - smoothstep(h - 0.02, h + 0.02, length(then - nowL));
        p += chain * (tk[k] - prev) / 0.7;
        prev = tk[k];
    }
    // (3) Is the bubble showing? Still holding the old picture until the change reaches its pop, or
    // simmering through a still picture (fewer on dark parts, unless Simmer is high).
    float popT = clamp((p - b.pop) / 0.12, 0.0, 1.0);
    float aChange = inside ? (1.0 - popT) * (1.0 - smoothstep(0.95, 1.0, p)) : 0.0;
    float simmer = 0.75 * uKnob2.y * (1.0 - 0.6 * uDetail);
    float gate = smoothstep(0.03, 0.25, lum(nowC) + 0.3 * uKnob2.y);
    float aSim = inside ? smoothstep(b.pick, b.pick + 0.08, simmer * gate) : 0.0;
    float show = max(aChange, aSim) * (1.0 - b.burst) * (1.0 - smoothstep(0.94, 1.0, b.d));
    if (p >= 0.999 && show <= 0.0) return base;
    // (4) The tint's colour, as light as the picture under it; 1/3 is the old green.
    float ang = kTurn * (uKnob2.x - 1.0 / 3.0);
    vec3 yiq = mat3(0.299, 0.596, 0.211, 0.587, -0.274, -0.523, 0.114, -0.322, 0.312) * vec3(0.45, 1.3, 0.55);
    yiq.yz = turn(yiq.yz, ang);
    vec3 tintCol = max(mat3(1.0, 1.0, 1.0, 0.956, -0.272, -1.106, 0.621, -0.647, 1.703) * yiq, vec3(0.0));
    tintCol /= max(lum(tintCol), 1e-3);
    // (5) The lens: the middle of a bubble shows what is near its centre, larger; its rim, unbent.
    vec2 n = inside ? (q - b.c) / max(b.r, 1e-6) : vec2(0.0);
    vec2 uvL = uv;
    // The bend goes as the bubble goes (popping, bursting or no longer simmering), so the picture
    // under a bubble never snaps from bent to straight.
    float bend = 0.6 * lens * sqrt(max(aChange, aSim)) * (1.0 - b.burst);
    if (inside) uvL = toUV(b.c + (q - b.c) * (1.0 - bend * sqrt(max(1.0 - b.d * b.d, 0.0))));
    vec3 old = pastFast(uvL, 0.7 * sc);
    vec3 under = mix(mix(old, lum(old) * tintCol, 0.55 * tint), base, smoothstep(0.0, 0.45, p));
    if (show <= 0.0) return fadeIn(base, under, a);
    vec3 baseL = texture(uPicture, uvL).rgb;
    // (6) The bubble: the old picture (or, simmering, the picture now) seen through it, a dark
    // edge, a lit rim from above left, a fainter one below right, and a glint; the rim swells as it pops.
    vec3 oldT = mix(old, lum(old) * tintCol, min(1.1 * tint, 1.0));
    vec3 simT = mix(baseL, lum(baseL) * tintCol, 0.55 * tint);
    vec3 bub = mix(simT, oldT, aChange / max(aChange + aSim, 1e-4));
    float ring = smoothstep(0.76, 0.9, b.d) * (1.0 - smoothstep(0.9, 0.99, b.d));
    float lit = smoothstep(0.1, 0.8, dot(n, vec2(-0.6, 0.8))) + 0.35 * smoothstep(0.3, 0.9, dot(n, vec2(0.6, -0.8)));
    vec2 gp = n - vec2(-0.33, 0.4);
    float glint = exp(-60.0 * dot(gp, gp));
    vec3 rimCol = mix(vec3(1.0), tintCol, 0.25 + 0.5 * tint);
    float swell = 1.0 + 0.6 * sin(3.14159265 * popT) * step(0.001, aChange);
    vec3 light = rimCol * (0.55 * ring * lit * swell + 0.8 * glint) * (0.2 + 0.6 * lum(bub));
    vec3 inner = bub * mix(1.0, 0.5, smoothstep(0.7, 0.97, b.d)) + light;
    return fadeIn(base, mix(under, inner, show), a);
}
