// Billow: every level border between light and dark (a horizon, a shoulder, a table edge) rolls
// up into a row of curls like a breaking wave or a cloud bank, and the row travels along the
// border. Light over dark rolls one way, dark over light the other. Upright edges, flat areas
// and texture are left exactly alone. It only moves pixels: no colour or light of its own.
// The inputs are listed at the top of shaders/effects/common.glsl.
// Knob A curl: uKnob.x, a gentle travelling scallop to spirals of two and a half turns.
// Knob B size: uKnob.y, small frills 6% of the height apart to big breakers 80% apart (40% until
// 15 Nov 2026; an older look opens on the same size, look format 19).
// Knob C reach: uKnob.z, only hard light/dark steps curl, to every soft level edge.
// Knob D pace: uKnob.w, runs the clock uPhase that walks the curls along the border.
// The fifth control, Lean: uDetail, upright rolls to crests tipping well over; its last quarter
// reaches three times as far (15 Nov 2026), to crests overhanging a whole curl (extendedReach: every
// place up to 0.75 as before; an older look opens on the same lean, look format 19).
// Knob 6 angle: uKnob2.x, which borders curl: level, diagonal, up to upright.
// Knob 7 side: uChoice2.y, light over dark only, dark over light only, or both.
// The borders are read from the slow ring (quarter size, so soft: fine texture never tears the
// curls), as the picture averaged over about the last half second: the slices are weighed by a
// tent over their age that slides on with the time since the newest was taken, so the average
// moves on every frame, not in eighth-of-a-second hops (15 Nov 2026, Athron's test notes: curls
// flicked on and off with every flicker of the footage). Before the ring has slices, the fast ring
// or the picture itself. The curls are whirls around cores set on a grid a curl apart
// that marches along the borders: each core finds the border in its own cell (how strong, which
// way, how high) and every pixel near it turns by an amount that falls off smoothly with distance
// from the core, so neighbouring pixels never turn far apart and the picture rolls, never tears.
// 10 reads a pixel at quarter size: the edges of the cells round the pixel, shared by the four
// nearest cores.
// Thauma's own maths.

const float kBillowSpan = 0.5;  // seconds the borders are averaged over
float gBillowW[4];               // each of the newest four slow slices' share of the average
int gBillowN;                    // how many of them are read

void billowWeights() {
    gBillowN = clamp(uSlowFilled, 0, 4);
    float rate = max(uSlowRate, 1.0), sum = 0.0;
    for (int i = 0; i < 4; ++i) {
        // A tent over [0, span] seconds of age, peaking at a quarter of a second.
        float age = uSlowSince + float(i) / rate;
        float w = i < gBillowN ? max(1.0 - abs(age - 0.5 * kBillowSpan) / (0.5 * kBillowSpan), 0.0) : 0.0;
        gBillowW[i] = w;
        sum += w;
    }
    if (sum < 1e-3) {  // a single slice just taken: it alone
        gBillowW[0] = 1.0;
        sum = 1.0;
    }
    for (int i = 0; i < 4; ++i) gBillowW[i] /= max(sum, 1e-4);
}

float billowL(vec2 q) {
    vec2 uv = clamp(toUV(q), vec2(0.0), vec2(1.0));
    vec3 c;
    if (gBillowN > 0) {
        c = vec3(0.0);
        for (int i = 0; i < 4; ++i)
            if (i < gBillowN && gBillowW[i] > 0.0) c += gBillowW[i] * historySlice(uSlow, uSlowSlices, uSlowHead, uv, i);
    } else {
        c = uFastFilled > 0 ? historySlice(uFast, uFastSlices, uFastHead, uv, 0) : texture(uPicture, uv).rgb;
    }
    return sqrt(lum(c));
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float a = uAmount;
    if (a <= 0.0) return base;
    vec2 p = toPlane(uv);
    // (1) Sizes.
    float lam = mix(0.06, 0.80, pow(uKnob.y, 1.3));
    float r0 = 0.28 * lam;
    float T = 0.04 + 2.46 * pow(uKnob.x, 1.6);
    float kL = extendedReach(uDetail, 3.0);
    // The core moves along at most as far as before (0.2 of a curl), so a whirl never reaches past
    // the cells round the pixel; past 1 the lean tips the curl over instead: its top is sheared
    // forward inside the whirl's own reach, up to a whole overhang at the top.
    float kCore = min(kL, 1.0), kOver = max(kL - 1.0, 0.0);
    int side = clamp(uChoice2.y, 0, 2);
    // A soft way in from lo to hi (lo was 0.4 of hi), so a border near the line fades its curl in
    // and out instead of flicking.
    float hi = 0.04 + 0.51 * pow(1.0 - uKnob.z, 1.6), lo = 0.2 * hi;
    billowWeights();
    // (2) Frame, turned by angle; the grid of cores, a curl apart, marches along it with the clock.
    float an = uKnob2.x * kHalfTurn * 0.5;
    vec2 ax = vec2(cos(an), sin(an));
    vec2 ay = vec2(-ax.y, ax.x);
    float march = 2.0 * uPhase;
    vec2 g = vec2(dot(p, ax) / lam - march, dot(p, ay) / lam);
    vec2 gb = floor(g - 0.5);  // the two nearest columns and rows of cells round the pixel
    // (3) The light at the top and bottom edges of those cells, one row further up and down so
    // each core can see the borders next to its own.
    float Le[10];
    for (int j = 0; j < 5; ++j)
        for (int i = 0; i < 2; ++i) {
            vec2 cc = gb + vec2(float(i) + 0.5, float(j - 1));
            Le[j * 2 + i] = billowL(((cc.x + march) * ax + cc.y * ay) * lam);
        }
    // (4) The four nearest cores, each on the border in its own cell; the pixel turns round each by
    // an amount that is full at the core and gone at 0.45 of a cell, so a core can sit 0.35 of a
    // cell off its middle and still never reach a pixel outside its own two rows and columns. The
    // turns are added, not chained, so where two whirls overlap they blend the same way whichever
    // is counted first: no seam where the cells change.
    vec2 q = p;
    for (int j = 0; j < 2; ++j)
        for (int i = 0; i < 2; ++i) {
            vec2 cellC = gb + vec2(float(i), float(j)) + 0.5;
            float Lu = Le[(j + 2) * 2 + i], Ld = Le[(j + 1) * 2 + i];
            float G = Lu - Ld;
            float m = smoothstep(lo, hi, abs(G));
            // One whirl per border: a core gives way to a stronger border in the cell above or
            // below, so two whirls never stack and fold the picture where they meet.
            float Gup = abs(Le[(j + 3) * 2 + i] - Lu), Gdn = abs(Ld - Le[j * 2 + i]);
            float aG = abs(G) + 1e-4;
            m *= smoothstep(0.8, 1.25, aG / (Gup + 1e-4)) * smoothstep(0.8, 1.25, aG / (Gdn + 1e-4));
            float sg = G >= 0.0 ? 1.0 : -1.0;
            m *= side == 0 ? (sg > 0.0 ? 1.0 : 0.0) : side == 1 ? (sg < 0.0 ? 1.0 : 0.0) : 1.0;
            if (m <= 0.0) continue;
            // How high the border sits in the cell: the peak of a curve through the border's
            // strength here and in the cells above and below. Lean tips the core along.
            float eta = lam * clamp(0.5 * (Gup - Gdn) / max(2.0 * aG - Gup - Gdn, 1e-3), -0.35, 0.35);
            vec2 c = ((cellC.x + march) * ax + cellC.y * ay) * lam + eta * ay + sg * 0.2 * kCore * lam * ax;
            float d = length(p - c) / r0;
            if (d >= 1.6) continue;
            float alt = mod(cellC.x, 2.0) < 1.0 ? 1.0 : 0.8;
            float wgt = m * alt * exp(-d * d) * (1.0 - smoothstep(1.2, 1.6, d));
            float th = sg * kTurn * T * wgt;
            q += turn(p - c, th) - (p - c);
            if (kOver > 0.0) q -= sg * ax * (0.6 * kOver * dot(p - c, ay) * wgt);
        }
    vec3 full = mirrored(toUV(q));
    return fadeIn(base, full, a);  // a straight mix, so it fades in evenly
}
