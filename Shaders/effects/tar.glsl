// Tar (reworked 15 Nov 2026, Athron's test note "way too noisy and boring, more tar like"): the
// dark parts of the picture seep thick, glossy tar. It wells up out of them, swells into rounded
// pools, and runs down the picture in slow, heavy drips: a faster tongue pulls ahead, the tar
// behind it stretches into a thin string and the tip stays round. Where the tar is thin it
// is a see-through amber brown, where it is thick it is black; its skin is a dark mirror with wet
// highlights, and the picture shows in it, bent by the bulges. Old tar keeps running after the dark
// thing that fed it has gone, then sets and fades. Switched to Molten, the bright parts seep
// glowing liquid light instead.
// The inputs are listed at the top of shaders/effects/common.glsl.
//
// The kept picture (a keeping effect, docs/design/effect-keep.md) holds the tar, at half size:
// .r its thickness (0 none, about 1 a full pool), .gba the colour of what fed it. Each frame the tar
// moves down by a speed that grows faster than its thickness (thick tar runs, a thin film
// crawls), its thickness carried along the run and thinned where the run stretches it (so
// strings thin), smoothed a little (the skin pulls it round), topped up where the picture seeps,
// and let go a little (the leak: tar sets and fades over its life).
//
// Knob A reach, shown Run: uKnob.x, tar that barely moves and sets in a second, to tar that runs
// fast and lasts about nine seconds.
// Knob B stick, shown Thick: uKnob.y, a runny syrup (thin, see-through, many fine drips) to heavy
// pitch (fat, black, rounded, slow).
// Knob C sag, shown Drips: uKnob.z, an even curtain to separate drips that pull ahead, the tar
// coming in slow waves.
// Knob D shine: uKnob.w, matte pitch to wet, glassy highlights.
// The fifth control, Mirror: uDetail, a skin that shows nothing of the picture, to a dark mirror
// of it (0.5, its middle, the start).
// Knob 6 tone: uChoice2.x, dark parts seep tar, or bright parts seep molten light.
// Knob 7 tones: uKnob2.y, only the deepest darks (or brightest lights) seep, to most of them.
// Knob 8 bubbles: uKnob2.z, none, to slow bubbles that swell in the thick pools and pop.
// Knob 9 sheen: uKnob2.w, none, to an oily rainbow that slides over the skin as it moves.
// Its clock is the keep's own (uKeepClock), so it moves even on a still picture. The keep step
// reads 10 kept pixels and 2 softened picture pixels; the picture step reads 5 kept pixels and 2
// picture pixels with knobs 10 to 12 at rest. Clay adds 5 kept pixels, Texture 2 kept and 2 softened
// picture pixels, Strings up to 19 kept pixels near a drip lane. Thauma's own maths.

// Knobs 10 to 12 (16 Nov 2026, Athron: deep rework, "realistic and clay animated styles", three more
// knobs, each from subtle to intense). All three rest at 0, where Tar is exactly as before.
// Style (uKnob3.x): real tar, to clay. Clay is a look only (Athron, 16 Nov: "must be animated
// smoothly ... I just want the clay texture"): it moves on the same smooth clock as real tar, with
// no held poses, so the keep step never reads knobs 10 to 12.

// How much the picture seeps here, 0..1: the darks (tar) or the lights (molten), by the tones
// knob. A part seeps when it is dark (or bright) outright, or dark (or bright) for its own
// neighbourhood, so a bright picture still seeps from its shadows and a dark one from its glints.
float tarSeeps(vec3 c, vec3 around) {
    float Lt = sqrt(max(lum(c), 0.0)), Lm = sqrt(max(lum(around), 0.0));
    if (uChoice2.x == 0) {
        float kD = max(mix(0.18, 0.62, uKnob2.y), Lm * mix(0.75, 1.0, uKnob2.y));
        return 1.0 - smoothstep(kD - 0.07, kD + 0.07, Lt);
    }
    float kP = min(mix(0.86, 0.50, uKnob2.y), Lm * mix(1.6, 1.08, uKnob2.y) + 0.04);
    return smoothstep(kP - 0.07, kP + 0.07, Lt);
}
float tarSeepsAt(vec2 uv) { return tarSeeps(texture(uBlur2, uv).rgb, texture(uBlur4, uv).rgb); }

float tarH(vec2 uv) { return texture(uKeep, uv).r; }

// How readily the tar runs down this column, about 1 on average: the drips knob makes some
// columns run much faster than others, slowly wandering, so tongues pull ahead.
float tarFlow(vec2 uv) {
    float x = toPlane(uv).x;
    // Drip lanes across the picture, fewer and fatter for thick tar; each lane's centre wanders a
    // little and each runs at its own pace.
    float f = mix(16.0, 7.0, uKnob.y);
    float lx = x * f + 1000.0;
    float best = 0.0;
    for (int j = -1; j <= 1; ++j) {
        int lane = int(floor(lx)) + j;
        float c = float(lane) + 0.5 + 0.6 * (softNoise(vec2(float(lane) * 7.3, 0.04 * uKeepClock), 0x7a31u) - 0.5);
        float pace = 0.6 + 1.4 * cellRandom(ivec2(lane, 0), 0x7a32u);
        float w = mix(0.13, 0.22, uKnob.y);
        float e = (lx - c) / w;
        best = max(best, pace * exp(-e * e));
    }
    return mix(1.0, 0.12 + 2.6 * best, uKnob.z);
}

// The drip lane tarFlow gives its pace to here: its middle across the plane, and a number for it.
vec2 tarLane(vec2 uv) {
    float x = toPlane(uv).x;
    float f = mix(16.0, 7.0, uKnob.y);
    float lx = x * f + 1000.0;
    float best = -1.0, centre = lx, id = 0.0;
    for (int j = -1; j <= 1; ++j) {
        int lane = int(floor(lx)) + j;
        float c = float(lane) + 0.5 + 0.6 * (softNoise(vec2(float(lane) * 7.3, 0.04 * uKeepClock), 0x7a31u) - 0.5);
        float pace = 0.6 + 1.4 * cellRandom(ivec2(lane, 0), 0x7a32u);
        float w = mix(0.13, 0.22, uKnob.y);
        float e = (lx - c) / w;
        float v = pace * exp(-e * e);
        if (v > best) { best = v; centre = c; id = float(lane); }
    }
    return vec2((centre - 1000.0) / f, id);
}

// Its speed down the picture, in kept pixels a second. The front of a run takes its speed from
// just behind it, so a tongue of tar can move into the dry picture below it.
float tarSpeed(vec2 uv, float flow, float held) {
    vec2 up = vec2(0.0, uKeepTexel.y);
    // Tar still sitting on the dark part that feeds it clings there; it runs once it is past.
    flow = mix(flow, 0.35, held);
    // Read between kept pixels (two rows at once), so the speed is smooth from pixel to pixel.
    float H = max(tarH(uv + 0.5 * up), 0.9 * tarH(uv + 2.0 * up));
    float V = mix(3.0, 150.0, uKnob.x * uKnob.x) * mix(1.3, 0.5, uKnob.y) * uPixelScale;
    return V * flow * min(H * sqrt(H), 2.0);
}

// How thick the tar wants to be where the picture seeps, with the drips knob's slow pulses.
float tarFeed(vec2 uv, float seep) {
    // Slow, broad swells, so the tar comes in waves, not as a steady stream.
    float swell = softNoise(vec2(toPlane(uv).x * 2.0, 0.12 * uKeepClock), 0x7a33u);
    return seep * mix(0.55, 1.15, uKnob.y) * (1.0 - 0.45 * uKnob.z * swell);
}

vec4 keepStart(vec2 uv) {
    vec3 c = texture(uBlur2, uv).rgb;
    return vec4(tarFeed(uv, tarSeepsAt(uv)), min(c, vec3(8.0)));
}

vec4 keepStep(vec2 uv) {
    float dt = uKeepDt;
    vec2 up = vec2(0.0, uKeepTexel.y), across = vec2(uKeepTexel.x, 0.0);
    float flow = tarFlow(uv);
    vec3 c = texture(uBlur2, uv).rgb;
    float held = tarSeeps(c, texture(uBlur4, uv).rgb);
    // (1) The run: from where the tar arriving here was a frame ago, up the picture.
    float u = tarSpeed(uv, flow, held);
    vec2 from = uv + up * min(u * dt, 24.0);
    // Stretched where the tar below runs faster than here: a string thins (never squeezed thicker,
    // which made the strings bead).
    float uBelow = tarSpeed(uv - 2.0 * up, flow, held);
    vec4 k = texture(uKeep, from);
    // Nothing runs in from above the top of the picture.
    k.r *= 1.0 - smoothstep(1.0 - uKeepTexel.y, 1.0, from.y);
    float h = k.r * exp(-(1.0 - held) * clamp(0.3 * dt * (uBelow - u), 0.0, 0.4));
    // (2) The skin pulls it round: a little smoothing, more for thick tar.
    // Read about where the tar came from, so the smoothing moves with the run.
    float hc = tarH(from);
    float lap = tarH(from + across) + tarH(from - across) + tarH(from + up) + tarH(from - up) - 4.0 * hc;
    h += lap * clamp(dt * mix(4.0, 9.0, uKnob.y), 0.0, 0.15);
    h = max(h, 0.0);
    // (3) The picture seeps: tar wells up towards the thickness the picture asks for, never down.
    float want = tarFeed(uv, held);
    float added = max(want - h, 0.0) * (1.0 - exp(-3.0 * dt));
    h += added;
    // (4) The leak: tar sets and fades over its life; a thin film dries away.
    float life = mix(0.8, 9.0, uKnob.x);
    h = clamp(h * exp(-dt / life) - 0.05 * dt, 0.0, 1.6);
    // The colour of what fed it, carried with it.
    // Its colour leaks slowly towards the live picture's too.
    vec3 col = mix(k.gba, min(c, vec3(8.0)), clamp(added / max(h, 1e-3) + 0.2 * dt, 0.0, 1.0));
    return vec4(h, col);
}

// Bubbles in the thick pools: in each cell of a grid one bubble swells over a few seconds and
// pops, leaving a ring that spreads and fades. Returns the slope it gives the skin.
vec2 tarBubble(vec2 p, float h) {
    if (uKnob2.z <= 0.0) return vec2(0.0);
    float cell = mix(0.12, 0.18, uKnob.y);
    vec2 q = p / cell;
    ivec2 ci = ivec2(floor(q));
    vec2 f = q - floor(q) - 0.5;
    float on = cellRandom(ci, 0x7a34u);
    if (on > uKnob2.z) return vec2(0.0);
    vec2 centre = 0.18 * (vec2(cellRandom(ci, 0x7a35u), cellRandom(ci, 0x7a36u)) - 0.5);
    float period = mix(3.0, 7.0, cellRandom(ci, 0x7a37u));
    float age = fract(uKeepClock / period + cellRandom(ci, 0x7a38u));
    vec2 d = f - centre;
    float r = length(d);
    float grow = 0.34 * sqrt(smoothstep(0.0, 0.92, age));
    float thick = smoothstep(0.35, 0.75, h);
    vec2 b = vec2(0.0);
    if (age < 0.92 && r < grow) {
        // A dome: its slope grows towards its rim.
        float z = max(sqrt(max(grow * grow - r * r, 0.0)), 0.25 * grow);
        b = d / z * 0.45 * smoothstep(0.0, 0.2, age);
    } else if (age >= 0.92) {
        float since = (age - 0.92) / 0.08;
        float e = (r - 0.34 - 0.2 * since) / 0.06;
        float ring = exp(-e * e) * (1.0 - since);
        b = d / max(r, 1e-3) * ring * 0.25;
    }
    return b * thick;
}

// Strings (knob 12): drops that let go of the tar and fall, pulling out a thread. Tar is so thick that
// a drop does not just fall off: it swells at the tip of a drip, loses its balance, and sinks slowly,
// stretching a thread behind it. The thread thins as the drop pulls away, breaks up into beads
// joined by ever thinner necks (a stretchy thread's "beads on a string"), and snaps. Each drip lane
// has its own drop on its own slow clock. The tip is found by looking straight up the middle of
// the lane for the tar. Returns (thickness, slope across, slope down) of the drop and thread here,
// thickness 0 where there is none.
//
// The shape is one body, round across, drawn by its half width at each depth below the tip: a
// teardrop (a round bottom, a shoulder, then a long concave taper up into the thread), the drip's
// own end pulled down into a cone that narrows into the same thread, and the thread between. Once
// the thread snaps both tapers end in points: a falling tear with a tail, and a nub on the drip.
float tarDropW(float b, float rb, float yc, float rt, float rtBead, float s, float snap) {
    b = max(b, 0.0);                                   // (no edge at the tip itself: it runs into the drip)
    float w = 0.0;
    float v = yc - b;                                  // height above the drop's middle
    if (v <= 0.0) {
        w = rb * sqrt(max(1.0 - v * v / (rb * rb), 0.0));
    } else {
        // While it hangs, the neck closes right at the drip's tip, never cut off wide there.
        float Ln = min(rb * mix(1.5, 2.6, s) * (1.0 - 0.35 * snap), yc);
        float u = v / Ln;
        if (u < 1.0) w = mix(rtBead, rb, 1.0 - u * u * (3.0 - 2.0 * u));
    }
    {
        // The drip's end, pulled: it narrows quickly from the drip and eases into the thread.
        float Lt = rb * mix(1.2, 3.0, s) * (1.0 - 0.5 * snap);
        float u = b / Lt;
        if (u < 1.0) w = max(w, mix(max(0.25 * rb, rt), rtBead, 1.0 - (1.0 - u) * (1.0 - u)));
        // When it snaps, it parts in the middle and each half springs back to its own end.
        float gap = abs(b - 0.5 * yc) - 0.5 * yc * snap + 0.15 * yc * (1.0 - snap);
        if (b < yc) w = max(w, rtBead * smoothstep(-0.15 * yc, 0.0, gap));
    }
    // The drip ends in a point, so whatever hangs from it starts at that point and flares out from
    // it (never a flat top wider than the drip's end).
    return min(w, 0.1 * rb + 0.9 * b);
}
vec3 tarString(vec2 uv, vec2 pp) {
    float R = uKnob3.z;
    vec2 lane = tarLane(uv);
    // The drop, screen heights: bigger as Strings turns up (Athron's pick: fewer, bigger drops), never
    // wider than its lane, so a drop is never cut by the next lane's edge.
    float rMax = min(mix(0.009, 0.02, uKnob.y) * mix(0.6, 2.2, R), 0.45 / mix(16.0, 7.0, uKnob.y));
    float dx = pp.x - lane.x;
    if (abs(dx) > 1.2 * rMax) return vec3(0.0);
    ivec2 li = ivec2(int(lane.y), 5);
    // A few lanes drop; more join in as Strings turns up, each one's drops growing from nothing. The
    // first sixth of the knob grows the first drops from nothing too, so the knob starts subtly.
    float laneOn = smoothstep(0.0, 0.12, mix(0.2, 0.3, R) - cellRandom(li, 0x7a60u)) * smoothstep(0.0, 0.15, R);
    if (laneOn <= 0.0) return vec3(0.0);
    // The drop hangs from where the drip's end thins to kTip, so its root lies over the drip's own thin
    // end and grows out of it (drawn only where it is thicker than the tar there). Asked down the
    // middle of the lane, not at this pixel, so a drop is drawn whole in front of tar beside its lane.
    const float kTip = 0.3;
    if (tarH(toUV(vec2(lane.x, pp.y))) > kTip) return vec3(0.0);
    // The tip: the nearest tar straight above, then pinned down to a pixel or two.
    float reach = mix(0.05, 0.30, R);
    // Look far enough up for the whole drop and its tail, to the bottom of its fall.
    // The steps sit at fixed heights on the screen, not from this pixel, so the rows of one drop all
    // find the same tip (stepping from each pixel gave neighbouring rows different tips: a striped drop).
    float look = reach + 2.5 * rMax, stepY = look / 12.0;
    float y0 = floor(pp.y / stepY) * stepY;
    float lo = y0, hi = -1e9;
    for (int i = 1; i <= 13; ++i) {
        float y = y0 + stepY * float(i);
        if (tarH(toUV(vec2(lane.x, y))) > kTip) { hi = y; break; }
        lo = y;
    }
    if (hi < -1e8) return vec3(0.0);
    for (int i = 0; i < 5; ++i) {
        float m = 0.5 * (lo + hi);
        if (tarH(toUV(vec2(lane.x, m))) > kTip) hi = m; else lo = m;
    }
    float below = hi - pp.y;  // how far below the tip this pixel is
    if (below > look) return vec3(0.0);
    // This lane's drop: where it is in its slow cycle (thicker tar: slower).
    float period = mix(2.5, 4.5, cellRandom(li, 0x7a61u)) * mix(0.8, 1.4, uKnob.y);
    float t = fract(uKeepClock / period + cellRandom(li, 0x7a62u));
    float swell = smoothstep(0.0, 0.35, t);           // the drop swells at the tip
    float s = clamp((t - 0.35) / 0.65, 0.0, 1.0);     // then sinks, slowly at first
    float fall = reach * s * s;
    float rb = rMax * laneOn * (0.45 + 0.55 * swell) * smoothstep(0.0, 0.1, t) * (1.0 - smoothstep(0.85, 1.0, s));
    if (rb <= 1e-6) return vec3(0.0);
    float yc = rb * mix(1.0, 1.25, swell) + fall;     // the drop's middle, below the tip
    // The thread: thinner as it stretches; beads grow along it and the necks between them narrow
    // until it snaps.
    float snap = smoothstep(mix(0.97, 0.75, R), 1.0, s);
    float rt = min(rMax * laneOn * 0.42 * (1.0 - 0.7 * s), 0.6 * rb) * (1.0 - snap);
    // Beads: short round swellings a few drop-widths apart, joined by necks a third as thick (a long
    // bead read as a separate rod).
    float lam = rMax * 3.0;
    float a = (below - 0.5 * fall) / lam + cellRandom(li, 0x7a63u);
    float bead = 0.5 + 0.5 * cos(kTurn * a);
    bead *= bead; bead *= bead; bead *= bead;         // to the 8th: round beads, long necks
    float rtBead = rt * mix(1.0, 0.35 + 1.4 * bead, smoothstep(0.35, 0.9, s) * R * (1.0 - snap));
    float px = 1.0 / (1080.0 * uPixelScale);
    float w = tarDropW(below, rb, yc, rt, rtBead, s, snap);
    if (abs(dx) >= w) return vec3(0.0);
    // Round across: its height at this point, and its slopes from how the width changes.
    float Z = sqrt(w * w - dx * dx);
    float e = 0.6 * px;
    float dw = (tarDropW(below + e, rb, yc, rt, rtBead, s, snap) - tarDropW(below - e, rb, yc, rt, rtBead, s, snap)) / (2.0 * e);
    float zs = max(Z, 0.15 * w);
    vec2 g = vec2(-dx, -w * clamp(dw, -6.0, 6.0)) / zs;
    // As thick as it really is through: a full drop is dark, a thread and the drip's pulled end are as
    // thin, brown and see-through as the drip's own end, so the drip runs on into them with no seam.
    // Never thinner than the drip's own see-through end, so a thread or a pulled point keeps its shape
    // instead of vanishing at the tar's wet edge.
    float out_h = max(min(1.1 * Z / max(rMax * laneOn, 1e-5), 1.2), 0.14 * Z / w);
    // A thread thinner than a pixel fades out (lighter) rather than being cut off.
    out_h *= smoothstep(0.3 * px, 1.0 * px, w);
    return vec3(out_h, g);
}

// Texture (knob 11), real: the skin that grows on tar that has stopped. Ropy wrinkles across the run
// (the flow underneath squeezes the cooled skin, as on ropy lava), fine wavy stripes on old pools
// (wax that crystallises on cooling bitumen), and grit stuck to it. A height, about -1..1.
float tarSkin(vec2 p, float still) {
    float warp = 0.9 * softNoise(p * vec2(5.0, 2.5), 0x7a40u) + 0.45 * softNoise(p * 13.0, 0x7a41u);
    // Ropes: round crests, sharp creases between them, wandering with the noise.
    // The skin forms in patches, not all over.
    float skinPatch = smoothstep(0.3, 0.7, softNoise(p * 4.0, 0x7a45u));
    float rope = skinPatch * abs(sin(kHalfTurn * (p.y * 30.0 + 4.0 * warp)));
    float stripes = (1.0 - skinPatch) * abs(sin(kHalfTurn * (dot(p, vec2(0.8, 0.6)) * 70.0 + 6.0 * warp)));
    return still * (0.75 * rope + 0.2 * stripes);
}
// Grit and dust stuck to the skin: dull grey specks, 0..1.
float tarGrit(vec2 p) {
    ivec2 gc = ivec2(floor(p * 300.0));
    vec2 gf = fract(p * 300.0) - 0.5 - 0.3 * (vec2(cellRandom(gc, 0x7a42u), cellRandom(gc, 0x7a43u)) - 0.5);
    return step(0.9, cellRandom(gc, 0x7a44u)) * smoothstep(0.12, 0.02, dot(gf, gf));
}

// Clay worked by hand (Style, more with Texture). No mark stands alone: the whole surface is
// finger-pad presses laid over one another, as kneaded plasticine is (the clay review, 16 Nov, after
// Athron found lone thumb dents "cheap"; the same family as Gunge's clay). Each press is a wide
// shallow dish tilted its own way with a low heap of pushed-up clay past it; some were pressed
// straight down and keep part of the print's fine ridges, a few were dragged and leave a burnished
// stroke with fine lines along it. Tar's clay is stiffer than Gunge's: deeper ledges, fewer drags.
// Under it, the palm's two broad lumps. Height change (about -1..1); sets tarClayGloss (how
// rubbed-smooth this spot is, 0..1).
float tarClayGloss;
const float kTarPad = 0.1;  // one finger pad, in screen heights
float tarClay(vec2 p, float X) {
    float lumps = 1.1 * (softNoise(p * 5.0, 0x7a4fu) - 0.5) + 0.55 * (softNoise(p * 11.0, 0x7a50u) - 0.5);
    vec2 q = p / kTarPad;
    q += 0.16 * sin(q.yx * vec2(2.3, 1.9));  // no two presses the same shape
    vec2 c0 = floor(q - 0.5);  // the four presses that can reach this spot
    float hgt = 0.0, ridge = 0.0, wr = 0.0, gloss = 0.0, cover = 0.0;
    for (int k = 0; k < 4; ++k) {
        vec2 cell = c0 + vec2(k & 1, k >> 1);
        ivec2 c = ivec2(cell);
        float r1 = cellRandom(c, 0x7a70u), r2 = cellRandom(c, 0x7a71u), r3 = cellRandom(c, 0x7a72u), r4 = cellRandom(c, 0x7a73u);
        vec2 o = turn(q - cell - 0.5 - 0.5 * (vec2(r1, r2) - 0.5), kTurn * r3);
        bool drag = r4 < 0.3;
        vec2 e = o / ((drag ? vec2(0.74, 0.36) : vec2(0.62, 0.5)) * (0.82 + 0.18 * fract(r2 * 9.1)));
        float d2 = dot(e, e);
        if (d2 >= 1.0) continue;
        float d = sqrt(d2);
        float w = (1.0 - d2) * (1.0 - d2);
        float deep = fract(r4 * 7.3);
        deep = 0.2 + 0.8 * deep * deep;  // most presses are light, a few deep
        // A finger goes in at a slant: a clear ledge on the side it pushed to, with a low heap of
        // pushed-up clay past it, and no edge at all on the side it came from. Stiff clay keeps a
        // crisp ledge even at low Texture.
        float side = 0.5 + 0.5 * o.x / sqrt(dot(o, o) + 0.03);
        float wall = smoothstep(0.95, mix(0.15, mix(0.3, 0.6, X * deep), side), d);
        float t = smoothstep(0.6, 1.0, d);
        float heap = 4.0 * t * (1.0 - t) * side * side;
        hgt += deep * (-0.6 * wall * (0.3 + 0.7 * side) + 0.2 * heap) + 1.2 * w * dot(o, vec2(r1 - 0.5, r2 - 0.5));
        // What the skin left: part of a print's ridges round a core off to one side, or the fine
        // lines of a drag.
        float line;
        if (drag) {
            line = 0.5 * sin((o.y + 0.02 * sin(o.x * 9.0 + 6.0 * r1)) * 170.0) + 0.6 * sin(o.y * 97.0 + 2.0 * o.x + 6.0 * r2) * sin(o.y * 23.0 + 1.3 * o.x + 6.0 * r1);
            line *= smoothstep(-0.9, 0.2, e.x);  // fades out where the finger lifted
        } else {
            vec2 u = o - vec2(0.5 * (r1 - 0.5), -0.55 - 0.5 * r2) + 0.05 * sin(o.yx * 6.0 + 6.0 * vec2(r1, r2));
            line = sin(length(u * vec2(1.0, 0.75)) * 170.0);
            line *= smoothstep(0.35, 0.8, fract(r3 * 5.7) + 0.3 + 0.3 * sin(o.x * 5.0 + 6.0 * r4) * sin(o.y * 4.1 + 6.0 * r1));  // only part of a print takes
        }
        line /= sqrt(line * line + 0.12);  // skin ridges are flat-topped with narrow valleys
        float w2 = w * w * (0.5 + deep);   // the deeper press wins where two overlap
        ridge += w2 * line;
        wr += w2;
        gloss += w * (drag ? 1.0 : 0.35);
        cover += w;
    }
    tarClayGloss = clamp(gloss, 0.0, 1.0);
    // The ridges ride in the same height, fine and low; they fade out before they get finer than
    // about 3 pixels a ridge, so they never shimmer.
    float fine = smoothstep(2.0, 3.4, kTarPad / 27.0 * 1080.0 * uPixelScale);
    return 0.5 * lumps + hgt + 0.009 * fine * ridge / max(wr, 0.02) * min(1.0, 3.0 * cover);  // fainter than Gunge's: stiffer clay
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float fa = uAmount;
    if (fa <= 0.0) return base;
    // Amount is a straight mix of the full effect, so it fades in evenly.
    vec2 kt = uKeepTexel;
    vec4 k = texture(uKeep, uv);
    float h = k.r;
    float S = uKnob3.x, X = uKnob3.y, R = uKnob3.z;
    vec2 pp = toPlane(uv);
    // (1) The skin's slope, from the kept thickness either side.
    // Read a little wide, so the skin is smooth and only the real swells catch the light.
    vec2 ox = vec2(2.5 * kt.x, 0.0), oy = vec2(0.0, 2.5 * kt.y);
    float gx = (tarH(uv + ox) - tarH(uv - ox)) * 0.6;
    float gy = (tarH(uv + oy) - tarH(uv - oy)) * 0.6;
    float relief = mix(2.2, 4.0, uKnob.y);
    vec2 slope = vec2(gx, gy) * relief;
    slope += tarBubble(pp, h);
    // Strings: a falling drop and its thread, where they are in front of the tar.
    bool falling = false;
    if (R > 0.0) {
        vec3 st = tarString(uv, pp);
        if (st.x > h) {
            h = st.x;
            slope = st.yz;
            falling = true;
        }
    }
    // Where the tar is at all: a sharp wet edge, not a fade. Strings show thinner tar.
    float cov = smoothstep(0.05, 0.10, h);
    vec3 full = base, clay = base;
    // ---- Real tar ----
    if (S < 1.0) {
        // Texture, real: the skin grows on tar that has stopped (fresh running tar stays smooth and
        // wet); grit dulls its shine.
        float still = 0.0, dust = 0.0;
        vec2 slopeR = slope;
        // (Below h 0.1 still and dust are both exactly 0, so the work is skipped there: same picture.)
        if (X > 0.0 && !falling && h > 0.1) {
            float held = tarSeeps(texture(uBlur2, uv).rgb, texture(uBlur4, uv).rgb);
            float run = tarSpeed(uv, tarFlow(uv), held) / max(uPixelScale, 1e-3);
            // Tar still welling up where it is fed is fresh and hot: it skins over less.
            still = (1.0 - smoothstep(3.0, 25.0, run)) * smoothstep(0.12, 0.45, h) * (1.0 - 0.5 * held);
            float e = 0.0012;
            float s0 = tarSkin(pp, still);
            vec2 ds = vec2(tarSkin(pp + vec2(e, 0.0), still) - s0, tarSkin(pp + vec2(0.0, e), still) - s0) / e;
            slopeR += ds * 0.003 * X;
            dust = X * (0.35 * still + 0.15) * (0.3 + tarGrit(pp)) * smoothstep(0.1, 0.4, h);
        }
        vec3 n = normalize(vec3(-slopeR, 1.0));
        float edge = clamp(1.0 - n.z, 0.0, 1.0);  // 0 on the flat top of a pool, up to 1 on its steep edges
        // (2) What the skin mirrors: the picture, softened and bent by the bulges.
        vec2 ruv = uv + n.xy * 0.12 * vec2(1.0 / uAspect, 1.0);
        vec3 seen = texture(uBlur2, clamp(ruv, vec2(0.0), vec2(1.0))).rgb;
        float fres = 0.04 + 0.96 * edge * edge * edge;
        float mirror = 2.0 * uDetail;
        // (3) The highlights: a small hard one and a broad soft one, from a light up and to the left.
        vec3 Ld = normalize(vec3(-0.45, 0.6, 0.66));
        vec3 Hh = normalize(Ld + vec3(0.0, 0.0, 1.0));
        float nh = max(dot(n, Hh), 0.0);
        float shine = uKnob.w;
        if (X > 0.0) {
            // An old dusty skin is duller: its highlights spread and dim.
            shine *= 1.0 - 0.65 * X * still;
            mirror *= 1.0 - 0.6 * X * still;
        }
        float hard = pow(nh, mix(30.0, 260.0, shine)) * mix(0.3, 2.4, shine);
        float soft = pow(nh, 8.0) * 0.12 * shine;
        // Only the slopes catch the light: what a flat face would catch is taken off, so a still pool
        // is a deep black, not a grey wash.
        float flatHard = pow(Hh.z, mix(30.0, 260.0, shine)) * mix(0.3, 2.4, shine);
        float flatSoft = pow(Hh.z, 8.0) * 0.12 * shine;
        float spec = max(hard - flatHard, 0.0) + max(soft - flatSoft, 0.0);
        // (4) The oily rainbow (knob 9): thin-film colours that slide with the thickness.
        float film = h * 5.0 + 1.5 * softNoise(pp * 4.0 + vec2(0.0, 0.03 * uKeepClock), 0x7a39u);
        vec3 rainbow = 0.5 + 0.5 * cos(kTurn * (film + vec3(0.0, 0.33, 0.67)));
        vec3 oil = uKnob2.w * rainbow * (0.10 + 0.9 * fres + 0.6 * spec);
        if (uChoice2.x == 0) {
            // Tar: thin, it is a see-through amber brown over the picture; thick, it is black.
            float tau = h * mix(4.0, 11.0, uKnob.y);
            vec3 through = exp(-tau * vec3(0.55, 1.0, 1.7));
            vec3 body = k.gba * 0.02 + vec3(0.006, 0.004, 0.003);
            if (X > 0.0) body += dust * vec3(0.05, 0.043, 0.035);
            vec3 skin = base * through + body * (1.0 - through.g);
            skin += seen * fres * mirror * 0.6 + spec * vec3(1.0, 0.97, 0.92) + oil * 0.5;
            full = mix(base, skin, cov);
            full = limitBrightness(full, max(1.0, maxChannel(base)));
        } else {
            // Molten: glowing liquid light in the colour of what seeped, hottest where it is thickest,
            // cooling to a dark red crust at its thin edges.
            float heat = smoothstep(0.04, 0.4, h);
            vec3 hue = k.gba / max(maxChannel(k.gba), 1e-3);
            vec3 glow = mix(vec3(0.6, 0.1, 0.02), hue, heat) * mix(0.5, 2.0, heat);
            if (X > 0.0) {
                // Texture: a dark crust skins the still parts; it glows on only in the cracks.
                float crust = X * still;
                float crack = pow(1.0 - clamp(tarSkin(pp, 1.0) * 0.8, 0.0, 1.0), 4.0);
                glow *= mix(1.0, 0.04 + 0.96 * crack, crust);
                glow += dust * vec3(0.04, 0.03, 0.025);
            }
            vec3 skin = glow + seen * fres * mirror * 0.25 + 0.5 * spec * vec3(1.0, 0.95, 0.85) + oil * 0.3;
            full = mix(base, skin, cov);
            full = limitBrightness(full, max(1.0, maxChannel(base)));
        }
        if (S <= 0.0) return fadeIn(base, full, fa);
    }
    // ---- Clay ----
    {
        // Hand-shaped: a lumpy outline (but a falling drop and its thread keep their own round shape,
        // or a thin thread would break into dashes).
        float he = falling ? h + 0.05 : h + 0.05 * (softNoise(pp * 13.0, 0x7a5bu) - 0.5);
        float w = max(1.5 * fwidth(he), 0.004);
        float covC = smoothstep(0.075 - w, 0.075 + w, he);
        // Where there is no clay the clay's look is thrown away, so it is only worked out where there
        // is some (covC is found above, outside this, so its edge softness still sees its neighbours).
        vec3 lit = vec3(0.0);
        if (covC > 0.0) {
            // Its shape: the tar's swells, rounder and stronger, a pillowy fall-off to every edge (a
            // pressed piece of clay, not a flat sheet), plus the marks.
            vec2 bx = vec2(10.0 * kt.x, 0.0), by = vec2(0.0, 10.0 * kt.y);
            vec2 broad = vec2(tarH(uv + bx) - tarH(uv - bx), tarH(uv + by) - tarH(uv - by));
            vec2 sC = slope * 1.3 + broad * 0.9;
            // The hand's work: two surfaces, as light goes a little way into clay before it comes back:
            // the broad light sees under half of the marks, the sheen sees every ridge.
            float work = 0.3 + 0.9 * X;  // sponge-smoothed clay still shows the hand a little
            const float em = 0.0015;
            float m0 = tarClay(pp, X);
            float gloss = tarClayGloss;
            vec2 gm = vec2(tarClay(pp + vec2(em, 0.0), X) - m0, tarClay(pp + vec2(0.0, em), X) - m0) / em * 0.011 * work;
            m0 *= work;
            vec3 n = normalize(vec3(-(sC + 0.45 * gm), 1.0));
            vec3 nsp = normalize(vec3(-(sC + gm), 1.0));
            // Lit like a set at night: a warm key from the upper left, a cool fill, a soft waxy sheen.
            vec3 Lc = normalize(vec3(-0.5, 0.6, 0.62));
            float wrap = max((dot(n, Lc) + 0.3) / 1.3, 0.0);
            float fill = 0.55 + 0.45 * n.z;
            float cav = clamp(1.0 + 0.5 * min(m0, 0.0), 0.5, 1.0);
            // Near-black clay shows its marks in the sheen: dull on the presses, brighter and tighter
            // where a finger rubbed it smooth. Most of what a flat face would catch is taken off, so
            // dark clay stays dark instead of turning a grey wash. Tar's clay is stiffer and duller
            // than Gunge's.
            vec3 Hc = normalize(Lc + vec3(0.0, 0.0, 1.0));
            float rub = clamp(0.25 + 0.75 * gloss, 0.0, 1.0);
            float sp = mix(10.0, 30.0, rub);
            float sheen = max(pow(max(dot(nsp, Hc), 0.0), sp) - 0.8 * pow(Hc.z, sp), 0.0) * mix(0.1, 0.28, uKnob.w) * (0.35 + 0.65 * rub);
            sheen += 0.04 * pow(max(1.0 - nsp.z, 0.0), 3.0) * (0.5 + 0.5 * dot(nsp.xy, Lc.xy));  // a glancing sheen on the lit side
            vec3 alb;
            if (uChoice2.x == 0) {
                // Near-black brown plasticine (Athron's pick, darker still), a hint of what fed it in it.
                alb = mix(vec3(0.016, 0.010, 0.0075), k.gba * 0.03, 0.12);
            } else {
                // Molten: hot-coloured clay in the colour of what seeped, darker red where thin.
                float heat = smoothstep(0.04, 0.4, h);
                vec3 hue = k.gba / max(maxChannel(k.gba), 1e-3);
                alb = mix(vec3(0.45, 0.07, 0.02), hue * 0.75, heat);
            }
            // No lump of clay is one flat colour: kneading leaves a slow drift from warmer to cooler
            // brown, about a fifth of a stop, drawn out along the run.
            float marble = softNoise(vec2(pp.x * 5.0 + 1.6 * softNoise(pp * 1.7, 0x7a74u), pp.y * 1.4), 0x7a75u) - 0.5;
            alb = mix(alb, alb.bgr * vec3(1.0, 1.1, 1.3), 0.25 * clamp(-marble * 2.0, 0.0, 1.0)) * exp2(0.2 * marble);
            // Dust: black clay always carries a few crumbs and bits of lint, small, sharp and pale.
            vec2 sq = pp / 0.02;
            ivec2 sc = ivec2(floor(sq));
            float sr = cellRandom(sc, 0x7a76u);
            float crumb = 0.0;
            if (sr < 0.012 + 0.03 * X) {
                vec2 so = fract(sq) - 0.2 - 0.6 * vec2(cellRandom(sc, 0x7a77u), cellRandom(sc, 0x7a78u));
                crumb = smoothstep(0.16, 0.06, length(so * vec2(1.0, 0.6 + 30.0 * sr)));
            }
            lit = alb * (vec3(1.0, 0.9, 0.78) * 1.6 * wrap + vec3(0.45, 0.55, 0.85) * 0.45 * fill) * cav;
            lit += sheen * vec3(1.0, 0.93, 0.85) * cav;
            if (uChoice2.x != 0) lit += 0.15 * alb * smoothstep(0.04, 0.4, h);
            lit = mix(lit, vec3(0.13, 0.12, 0.11) * (0.5 + 0.6 * wrap), 0.5 * crumb);
        }
        // A soft shadow on the picture behind, down and to the right, as clay standing on a set.
        float sh = smoothstep(0.05, 0.12, tarH(uv + vec2(-0.008 / uAspect, 0.012)));
        vec3 behind = base * (1.0 - 0.45 * sh);
        clay = limitBrightness(mix(behind, lit, covC), max(1.0, maxChannel(base)));
    }
    if (S >= 1.0) return fadeIn(base, clay, fa);
    return fadeIn(base, mix(full, clay, S), fa);
}
