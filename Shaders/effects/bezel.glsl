// Bezel (a bank of mismatched monitors): the picture spread across a grid of 16:9 screens set
// edge to edge, one continuous picture split between them, not copies. A dark matte bezel frames
// every screen, with a faint thin highlight on its inner lip and a hairline gap where two screens
// meet. Each screen is set up a little differently: its own small colour tint, brightness and
// gamma, and an uneven backlight (a soft brighter middle, light bleeding in at the corners, a pale
// haze along one edge), and these drift slowly on the effect's own clock. A few screens run a
// moment behind the rest (up to 0.45 s), out of line and a touch larger (their picture took another
// road) and showing fewer new frames a second (a slight judder), and now and then one screen sticks
// on a past moment for up to half a second, then catches up over about 0.3 seconds, never a cut.
// Knob A screens (2 to 6 rows, as many columns as keep them 16:9), knob B frame (bezel width), knob C
// drift (the pace of the calibration drift), knob D lag (how many screens run behind, how far and
// how far out of line, and how often one sticks). The fifth control: at 0 the bezels hide the
// picture behind them (it runs on as if seen through the frames), at 1 each screen squeezes its
// whole share inside its frame, so lines kink at the seams; past 0.7 (1.1) the seams close to faint
// lines and the bank reads as one picture.
// The drift is whole-turn sines of uPhase, so its wrap never jumps. The sticking runs on seconds
// counted by the slow history ring alone, whatever the tempo or the drift knob: which second of
// its sixteen this is, which screen sticks in it and whether one does are all read from that one
// count, and a stick lives well inside its second, so a frame's wobble at a second's edge decides
// nothing. Only every other second may hold one, so two sticks start at least two seconds apart.
// What a screen shows is a whole slice of the fast ring (one a sixtieth), counted back from its
// newest: the lag and the judder step on the fast ring's own count, and a stuck screen holds the
// slice it was showing when the stick began.
// A screen that is behind reads the half-size fast ring; the live picture's own fine detail (the
// live picture less the same picture as the ring would hold it) is put back wherever that past
// moment still matches the present, so behind, stuck and live screens look equally sharp and
// sliding into or out of a stick never changes the sharpness. One history read a pixel, and none
// on a screen showing the present. Thauma's own maths.
const float kBezelEase = 0.3;    // seconds a stuck screen takes to catch up
const float kBezelStart = 0.1;   // seconds into its second a stick starts (six sixtieths)

// a mod n for whole numbers, never negative.
int bezelMod(int a, int n) { return a - n * int(floor(float(a) / float(n))); }

// Sixteen numbers 0..1 for a screen, from four rounds of mixing.
void bezelScreenNumbers(ivec2 cell, out vec4 a, out vec4 b, out vec4 c, out vec4 d) {
    uint h0 = mixBits(uint(cell.x) * 0x9E3779B1u + uint(cell.y) * 0x85EBCA77u + 0x5B1Du);
    uint h1 = mixBits(h0 + 0x68E31DA4u);
    uint h2 = mixBits(h1 + 0xB5297A4Du);
    uint h3 = mixBits(h2 + 0x1B56C4E9u);
    a = vec4(uvec4(h0, h0 >> 8, h0 >> 16, h0 >> 24) & 255u) / 255.0;
    b = vec4(uvec4(h1, h1 >> 8, h1 >> 16, h1 >> 24) & 255u) / 255.0;
    c = vec4(uvec4(h2, h2 >> 8, h2 >> 16, h2 >> 24) & 255u) / 255.0;
    d = vec4(uvec4(h3, h3 >> 8, h3 >> 16, h3 >> 24) & 255u) / 255.0;
}

// A slow swing, -1..1, n whole times round per turn of the clock.
float bezelSwing(float n, float at) { return sin(kTurn * (n * uPhase + at)); }

// A screen's colour tint: warm amber, rose, a cool violet-blue, round and round with `t`; never
// green or cyan, so pale warm colours stay warm. Kept at the same lightness.
vec3 bezelCast(float t) {
    const vec3 warm = vec3(1.1, 1.0, 0.82), rose = vec3(1.07, 0.92, 1.04), cool = vec3(0.95, 0.95, 1.15);
    float k = fract(t) * 3.0;
    vec3 c = k < 1.0 ? mix(warm, rose, k) : (k < 2.0 ? mix(rose, cool, k - 1.0) : mix(cool, warm, k - 2.0));
    return c / dot(c, kLuma);
}

// A screen's response: its gain and gamma over its own range; light past white carries on at one
// for one above the screen's white, so it never grows past what came in by more than the gain.
vec3 bezelScreen(vec3 c, vec3 gain, float g) {
    c = max(c, vec3(0.0));
    return mix(gain * pow(min(c, vec3(1.0)), vec3(g)), gain + c - 1.0, step(vec3(1.0), c));
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec2 res = vec2(textureSize(uPicture, 0));

    // The grid: rows from the knob, columns to keep each screen near 16:9.
    float rows = float(2 + clamp(uChoice.x, 0, 4));
    float cols = max(1.0, floor(rows * uAspect / (16.0 / 9.0) + 0.5));
    vec2 grid = vec2(cols, rows);
    vec2 w = uv * grid;
    vec2 cellF = clamp(floor(w), vec2(0.0), grid - 1.0);
    ivec2 cell = ivec2(cellF);
    vec2 f = w - cellF;                // 0..1 across this screen
    vec2 cellPx = res / grid;          // this screen in pixels

    // The bezel, in pixels and as a share of the screen each way.
    float bz = uKnob.y;
    float bezPx = max(cellPx.y * (0.006 + 0.07 * bz * sqrt(bz)), 1.2);
    // Hide Seams past 0.7 (1.1, set B ranges): the seams close, each bezel thinning to a faint line
    // and the screens' pictures reaching over it, so the bank reads as one picture. The old travel is
    // the knob's first 0.7: as before up to the middle (where every effect's fifth control starts), its
    // old upper half squeezed into 0.5 to 0.7 (look format 19 moves an older look's place the same way).
    float hideSeams = uDetail <= 0.5 ? max(uDetail, 0.0) : min(0.5 + (uDetail - 0.5) * 2.5, 1.0);
    float seamsShut = uDetail > 0.7 ? clamp((uDetail - 0.7) / 0.3, 0.0, 1.0) : 0.0;
    if (seamsShut > 0.0) bezPx = mix(bezPx, 0.8, seamsShut);
    vec2 bezF = min(vec2(bezPx) / cellPx, vec2(0.3));

    vec4 ra, rb, rc, rd;
    bezelScreenNumbers(cell, ra, rb, rc, rd);

    // The lag. Everything here counts in slices of the fast ring (sixtieths of a second), so a
    // screen shows one whole slice, never a blend of two, and a stuck screen holds one slice.
    float lag = uKnob.w;
    float lagAmt = smoothstep(0.0, 0.6, uAmount);              // a gentle amount, a smaller time slip
    float lagOn = smoothstep(0.0, 0.06, 0.95 * lag - rc.x);     // slides screens in as the knob passes
    float rateF = max(uFastRate, 1.0);
    int fh = uFastHead;
    int behind = int(floor(lagOn * lagAmt * (0.1 + 0.35 * rc.y) * (0.4 + 0.6 * lag) * rateF + 0.5));  // up to 0.45 s
    // A screen that is behind shows fewer new frames: it keeps each one 3 to 6 slices (20 down
    // to 10 a second, fewer as the knob turns up), stepping on the fast ring's own count.
    int held = lagOn > 0.5 ? int(floor(mix(3.0, 6.0, lag * rd.z) + 0.5)) : 1;
    int step0 = min(int(rd.w * float(held)), held - 1);
    int judder = bezelMod(fh - behind + step0, held);

    // Sticking. Which second this is, and where in it, come from the slow ring alone (sixteen
    // seconds round). A stick starts a tenth of a second into its second and is over by 0.9 s,
    // well clear of either end, so the second's own edge (a frame either way) never decides
    // anything. Only even seconds may hold one, so two sticks start at least two seconds apart.
    float rateS = max(uSlowRate, 1.0);
    float sNow = mod(float(uSlowHead) + uSlowSince * rateS, float(max(uSlowSlices, 1))) / rateS;
    float slot = floor(sNow);
    float t = sNow - slot - kBezelStart;                       // seconds into this second's stick
    int si = int(slot) & 15;
    // How many of the eight even seconds hold a stick: none at the bottom of the knob, all eight
    // at the top. They join in an order that spreads them through the sixteen, each easing in
    // (its stick growing from nothing) as the knob passes it.
    const float kRank[8] = float[8](0.0, 4.0, 2.0, 6.0, 1.0, 5.0, 3.0, 7.0);
    float rank = kRank[(si >> 1) & 7];
    float sticks = (si & 1) == 0 ? clamp(3.0 * (8.0 * smoothstep(0.0, 0.85, lag) * lagAmt - rank), 0.0, 1.0) : 0.0;
    // Which screen: a golden-ratio walk through the screens in that same order, so the sticks
    // spread over the whole bank and the same screen seldom sticks twice running.
    float count = cols * rows;
    float pick = floor(fract(rank * 0.618034 + 0.13) * count * 0.9999);
    int extra = 0;   // slices further back than the screen's own lag, while it sticks and catches up
    if (sticks > 0.0 && t > 0.0 && pick == cellF.y * cols + cellF.x) {
        uint e = mixBits(uint(si) * 0x27D4EB2Fu + 0xF1E5u);
        // It holds 0.2 to 0.5 s, longer as the knob turns up (and never past what the ring keeps).
        float hold = sticks * min(0.2 + 0.1 * float((e >> 8) & 255u) / 255.0 + 0.2 * lag, (56.0 - float(behind + held)) / rateF);
        if (t < hold + kBezelEase) {
            // The slices since the stick began, counted from the slow ring's seconds: the screen
            // holds the slice it was due to show then (it shows the older of that and its own
            // steps, so it slides in without a jump), then catches up over kBezelEase.
            int since = int(floor(t * rateF + 0.5));
            float left = hold * (1.0 - smoothstep(0.0, kBezelEase, t - hold));
            extra = min(since, int(floor(left * rateF + 0.5)));
        }
    }
    int agoSlices = behind + max(extra, judder);

    // A screen that is behind also sits out of line with its neighbours and a touch larger (its
    // picture took another road), more so as the knob turns up: what lag shows on a still picture.
    // At a small amount these shrink too, so the faded-in picture never doubles its edges.
    vec2 nudge = lagOn * lagAmt * (0.005 + 0.022 * lag) * (rd.xy * 2.0 - 1.0) / vec2(uAspect, 1.0);
    float zoom = 1.0 + lagOn * lagAmt * (0.01 + 0.05 * lag) * (0.5 + 0.5 * rb.w);
    // Where the screen's picture comes from: behind the bezels (the picture as it lies) or the
    // screen's whole share squeezed into its glass. Bezel pixels read the nearest glass edge,
    // which their inner lip reflects.
    vec2 glassF = clamp(f, bezF, 1.0 - bezF);
    vec2 squeezed = (glassF - bezF) / (1.0 - 2.0 * bezF);
    vec2 local = (mix(glassF, squeezed, hideSeams) - 0.5) / zoom + 0.5;
    // Knob 7 Crooked (effect upgrades train F, 13 Nov 2026): the screens turned a little in their
    // frames, up to 8 degrees: the whole bank leaning together at the left, each screen its own way
    // at the right, straight in the middle.
    if (abs(uKnob2.y - 0.5) > 1e-4) {
        float lean = uKnob2.y < 0.5 ? (0.5 - uKnob2.y) * 2.0 * 0.14 : (uKnob2.y - 0.5) * 2.0 * 0.14 * (rd.x * 2.0 - 1.0);
        vec2 shape = vec2(cellPx.x / cellPx.y, 1.0);
        local = turn((local - 0.5) * shape, lean) / shape + 0.5;
    }
    // Knob 9 Curve (set B, 15 Nov 2026): each screen's glass bulges like its own old tube to the right
    // (its picture pulled in toward the edges and rounded corners, no glare), or bows in to the
    // left (the picture stretched out at the edges). Flat in the middle, as before.
    float curve = (uKnob2.w - 0.5) * 2.0;
    if (curve != 0.0) {
        vec2 d = (local - 0.5) * 2.0;
        local = 0.5 + 0.5 * d * (1.0 + 0.28 * curve * dot(d, d) * vec2(0.8, 1.0));
    }
    vec2 src = (cellF + local) / grid + nudge;

    vec3 c = texture(uPicture, src).rgb;
    if (agoSlices > 0) {
        // The ring is half size: read it between its texels with a blend a little steeper than
        // a plain linear one, and build this frame as the ring holds it (each ring texel the
        // mean of four pixels) read the same way; the live picture less that is the fine detail
        // the ring lost.
        vec2 rs = vec2(textureSize(uFast, 0).xy);
        vec2 rp = src * rs - 0.5;
        vec2 j = floor(rp);
        vec2 fr = clamp((rp - j - 0.5) * 1.15 + 0.5, 0.0, 1.0);
        vec3 then = pastFast((j + fr + 0.5) / rs, float(agoSlices) / rateF);
        vec2 j0 = (clamp(j, vec2(0.0), rs - 1.0) + 0.5) / rs, j1 = (clamp(j + 1.0, vec2(0.0), rs - 1.0) + 0.5) / rs;
        vec3 low = mix(mix(texture(uPicture, j0).rgb, texture(uPicture, vec2(j1.x, j0.y)).rgb, fr.x),
                       mix(texture(uPicture, vec2(j0.x, j1.y)).rgb, texture(uPicture, j1).rgb, fr.x), fr.y);
        // Put the detail back where the past still matches the present (still parts); where things
        // moved the picture is soft as moving things are.
        vec3 lost = c - low;
        float moved = length(then - low);
        float keep = (1.0 - smoothstep(0.03, 0.12, moved / (0.04 + lum(low) + lum(then))))
                   * (1.0 - smoothstep(0.2, 0.6, moved / (length(lost) + 0.002)));
        c = then + keep * lost;
    }

    // The screen's own setup, drifting slowly. Knob 6 Mismatch (effect upgrades train F, 13 Nov
    // 2026) scales how far each screen's brightness, gamma and tint sit from the bank's mean:
    // nothing at the left (every screen alike), the old spread in the middle, nearly three times
    // at the right.
    float mm = uKnob2.x < 0.5 ? uKnob2.x * 2.0 : exp2((uKnob2.x - 0.5) * 3.0);
    if (seamsShut > 0.0) mm *= 1.0 - 0.7 * seamsShut;  // the screens closer alike as the seams shut
    float bright = 0.97 + mm * (0.26 * (ra.x - 0.5) + 0.1 * bezelSwing(1.0, ra.y));
    float gam = 1.01 + mm * (0.26 * (ra.z - 0.5) + 0.08 * bezelSwing(2.0, ra.w));
    float castAmt = min(mm * (0.35 + 0.65 * rb.y) * (0.65 + 0.35 * bezelSwing(1.0, rb.z)), 1.5);
    vec3 tint = mix(vec3(1.0), bezelCast(rb.x + 0.08 * bezelSwing(1.0, rb.w)), castAmt);

    // The backlight: a soft brighter middle, corner bleed and a pale haze along one edge.
    vec2 lp = (f - 0.5) * vec2(cellPx.x / cellPx.y, 1.0);   // screen heights from its middle
    vec2 halfSize = 0.5 * vec2(cellPx.x / cellPx.y, 1.0);
    float middle = (0.25 + 0.75 * rc.z) * (0.75 + 0.25 * bezelSwing(2.0, rc.w));
    float spread = 1.0 + middle * (0.16 * exp(-2.2 * dot(lp, lp)) - 0.1);
    c = bezelScreen(c, tint * bright * spread, gam);
    vec2 toCorner = halfSize - abs(lp);
    float corner = exp(-length(toCorner) * 9.0);
    vec4 cw = vec4(ra.y, rb.z, rc.y, ra.w);                      // each corner's share
    vec2 sideW = mix(cw.xz, cw.yw, step(0.0, lp.x));             // left or right column
    float cornerW = mix(sideW.x, sideW.y, step(0.0, lp.y));      // bottom or top
    float bleed = (0.01 + 0.035 * rb.y) * (0.7 + 0.3 * bezelSwing(3.0, rc.z));
    float haze = exp(-(lp.y * (rc.w < 0.5 ? 1.0 : -1.0) + 0.5) * 14.0) * (0.3 + 0.7 * rb.w);
    vec3 leak = bleed * (cornerW * cornerW * corner * 1.6 + 0.35 * haze) * vec3(0.86, 0.9, 1.0);
    vec3 floorLight = (0.002 + 0.004 * ra.x) * tint;          // the black is never quite black
    c += leak * bright + floorLight;

    // Knob 8 Blackout (effect upgrades train I, 13 Nov 2026): screens die and return. None in the
    // middle; toward either end more of them drop out (up to half the bank at a time), each for a
    // spell of 1.2 to 2.4 seconds on its own four-second cycle, counted by the slow ring's seconds
    // as the sticks are: to black at the left (the set switched off, its glass dark), to snow at the
    // right (no signal). Each death fades in and out over 0.3 s, never a cut.
    if (abs(uKnob2.z - 0.5) > 1e-4) {
        float share = abs(uKnob2.z - 0.5);
        float cyc = sNow * 0.25 + rb.x;
        float n = floor(cyc), u = cyc - n;
        uint dh = mixBits(uint(cell.x) * 0x9E3779B1u + uint(cell.y) * 0x85EBCA77u + uint(n) * 0x27D4EB2Fu + 0xB1A2u);
        float draw = float(dh & 1023u) / 1023.0;
        if (draw < share) {
            float len = 0.3 + 0.3 * float((dh >> 10) & 255u) / 255.0;
            float dead = smoothstep(0.1, 0.175, u) * (1.0 - smoothstep(0.1 + len, 0.175 + len, u));
            if (uKnob2.z < 0.5) {
                c = mix(c, floorLight, dead);
            } else {
                float grain = cellRandom(ivec2(uv * res), uint(uFastHead) * 0x9E37u + 7u);
                c = mix(c, vec3(0.2 + 0.7 * grain), dead);
            }
        }
    }

    // The bezel: distance outside this screen's glass, in pixels (positive on the bezel).
    vec2 p = (f - 0.5) * cellPx;
    vec2 q = abs(p) - (0.5 * cellPx - bezPx);
    float out_ = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0);
    if (curve > 0.0) {  // a bulging tube's rounded corners (set B)
        float round_ = curve * 0.12 * cellPx.y;
        q += round_;
        out_ = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - round_;
        // No glint on the glass (Athron, 16 Nov 2026: "bezel curve should not have glare to it").
    } else if (curve < 0.0) {
        // Bowed in, the glass shades toward its middle.
        c *= 1.0 + 0.15 * curve * exp(-6.0 * dot(lp, lp));
    }
    float glass = clamp(0.5 - out_ / 1.25, 0.0, 1.0);
    float edgePx = min(0.5 * cellPx.x - abs(p.x), 0.5 * cellPx.y - abs(p.y));  // to the seam
    vec3 frame = vec3(0.0024, 0.0024, 0.0027);                 // unlit matte, below a lit screen's black
    float lipD = (out_ - 0.9) / 0.65, chamD = (edgePx - 1.5) / 0.5;
    frame += exp(-lipD * lipD) * (0.008 + 0.08 * min(c, vec3(1.0)));  // the inner lip catches a little light
    frame += 0.003 * exp(-chamD * chamD);                      // the outer chamfer
    frame *= smoothstep(0.0, 1.1, edgePx);                     // the hairline gap
    vec3 result = mix(frame, c, seamsShut > 0.0 ? max(glass, 0.75 * seamsShut) : glass);
    return fadeIn(base, result, uAmount);
}
