// Tally: the frame becomes a sheet of a few dozen big charts. Each square cell takes a census of its
// own colours, nine voters, sorts them by lightness or by colour family, and draws itself as a pie
// chart of the result in the picture's own colours (or a stacked bar, or a waffle of squares). The
// census is taken on the downbeat and swept in like a clock hand; between the charts the picture
// stays live.
// The inputs are listed at the top of shaders/effects/common.glsl.
// Knob A cell: uKnob.x, about 230 small charts to about 7 big ones.
// Knob B chart: uChoice.y, pie, stacked bars, or a waffle of 100 squares.
// Knob C order: uKnob.z, sorted by lightness, darkest first, to by colour family, greys last.
// Knob D rule: uKnob.w, no keylines to bold dark ink round and between.
// The fifth control, Ground: uDetail, the live picture between the charts, to nearly black.
// Knob 6 every: uChoice2.x, a new census every 1, 2 or 4 bars (1.5 s to 12 s apart).
// Knob 7 sweep: uKnob2.y, a hard cut on the downbeat, to a hand sweeping it in over the census.
// The census reads the slow-ring slice held at its first beat, so the charts hold still between
// downbeats; while the hand sweeps the new one in, the old one ahead of it drains to grey.
// 10 reads a pixel, 19 along the sweeping hand. Follows the bar.
// Thauma's own maths.

// Which slow-ring slice holds each beat (Engine::noteBeatSlices), as in Daub.
uniform int uBeatSlice[64];

const int kTallyN = 9;
vec3 gTc[9], gTlab[9];
float gTlo[9], gThi[9];

vec3 tallyColAt(float v, float f) {
    vec3 s = vec3(0.0);
    float w = 0.0;
    for (int i = 0; i < kTallyN; ++i) {
        float wl = gTlo[i] < 1e-3 ? 1.0 : smoothstep(gTlo[i] - f, gTlo[i] + f, v);
        float wh = gTlo[i] > -1.0 && gThi[i] > float(kTallyN) - 1e-3 ? 1.0 : 1.0 - smoothstep(gThi[i] - f, gThi[i] + f, v);
        s += wl * wh * gTc[i]; w += wl * wh;
    }
    return s / max(w, 1e-4);
}

// The same blend as tallyColAt, of the voters' OkLab values (worked out once in the census).
vec3 tallyLabAt(float v, float f) {
    vec3 s = vec3(0.0);
    float w = 0.0;
    for (int i = 0; i < kTallyN; ++i) {
        float wl = gTlo[i] < 1e-3 ? 1.0 : smoothstep(gTlo[i] - f, gTlo[i] + f, v);
        float wh = gTlo[i] > -1.0 && gThi[i] > float(kTallyN) - 1e-3 ? 1.0 : 1.0 - smoothstep(gThi[i] - f, gThi[i] + f, v);
        s += wl * wh * gTlab[i]; w += wl * wh;
    }
    return s / max(w, 1e-4);
}

float tallyDiff(float v0, float v1, float f, bool wrap) {
    float N = float(kTallyN);
    if (wrap) { v0 = mod(v0, N); v1 = mod(v1, N); }
    return length(tallyLabAt(v0, f) - tallyLabAt(v1, f));
}

// Where a pixel sits along its cell's chart (0 to 1), from the geometry alone: the sweep uses it
// to take only the census the pixel shows.
float tallyAlong(ivec2 cell, vec2 cc, float Cs, vec2 p) {
    int chart = clamp(uChoice.y, 0, 2);
    const float fr = 0.12;
    if (chart == 0) { vec2 d = p - cc; return fract(atan(d.x, d.y) / kTurn); }
    vec2 q = (p - cc) / Cs + 0.5;
    if (chart == 1) {
        bool up = ((cell.x + cell.y) & 1) == 0;
        return clamp(((up ? q.y : q.x) - fr) / (1.0 - 2.0 * fr), 0.0, 1.0);
    }
    float m = 10.0;
    vec2 g2 = floor((q - fr) / (1.0 - 2.0 * fr) * m);
    float col = (int(g2.y) & 1) == 0 ? g2.x : m - 1.0 - g2.x;
    return clamp((g2.y * m + col + 0.5) / (m * m), 0.0, 1.0);
}

// One census of the cell from slice L: its chart colour over the ground, how much is chart, its spread.
vec3 tallyChart(int L, ivec2 cell, vec2 cc, float Cs, vec2 p, vec3 ground, out float ins, out float sp, out float af) {
    float N = float(kTallyN);
    float pr = 1.0 / (1080.0 * uPixelScale);
    vec2 sz = vec2(textureSize(uSlow, 0).xy);
    vec3 L9[9];
    vec3 mLab = vec3(0.0);
    for (int j = 0; j < 3; ++j)
        for (int i = 0; i < 3; ++i) {
            int s = i + 3 * j;
            vec2 b = vec2(cellRandom(cell * 3 + ivec2(i, j), 0x7A11u), cellRandom(cell * 3 + ivec2(i, j), 0x7A12u));
            vec2 o = (vec2(i, j) + 0.5 + 0.6 * (b - 0.5)) / 3.0;
            vec2 us = clamp(toUV(cc + (o - 0.5) * Cs), 0.0, 1.0);
            vec3 c;
            if (L >= 0) c = texture(uSlow, vec3(floor(us * sz + 0.5) / sz, float(L))).rgb;
            else c = texture(uPicture, us).rgb;
            gTc[s] = c;
            // A cheap lightness and two colour axes (the square root of the light, then
            // red against green and yellow against blue): enough to sort and to measure the
            // spread. The full OkLab values only for the bars, whose gaps compare colours.
            vec3 r = sqrt(max(c, vec3(0.0)));
            L9[s] = vec3(dot(r, kLuma), r.r - r.g, 0.5 * (r.r + r.g) - r.b);
            if (uChoice.y == 1) gTlab[s] = linearToLab(max(c, vec3(0.0)));
            mLab += L9[s] / N;
        }
    float var = 0.0;
    float k[9];
    for (int s = 0; s < 9; ++s) {
        vec3 d = L9[s] - mLab; var += dot(d, d) / N;
        float l = L9[s].x, ch = length(L9[s].yz);
        float ht = atan(L9[s].z, L9[s].y) / kTurn + 0.5;
        float ws = smoothstep(0.05, 0.15, ch);
        float kh = ws * (ht + 0.1 * l) + (1.0 - ws) * (1.25 + l);
        k[s] = mix(l, kh, uKnob.z);
    }
    sp = sqrt(var);
    const float e = 0.035;
    // Each pair once: how far s sorts above t, and t above s.
    for (int s = 0; s < 9; ++s) { gTlo[s] = 0.0; gThi[s] = N; }
    for (int s = 0; s < 8; ++s)
        for (int t = s + 1; t < 9; ++t) {
            float up = smoothstep(e, 2.0 * e, k[s] - k[t]), dn = smoothstep(e, 2.0 * e, k[t] - k[s]);
            gTlo[s] += up; gThi[t] -= up;
            gTlo[t] += dn; gThi[s] -= dn;
        }
    // Chart coordinate.
    int chart = clamp(uChoice.y, 0, 2);
    vec2 q = (p - cc) / Cs + 0.5;
    float fr = 0.12;
    float v, lam, dr;
    if (chart == 0) {
        vec2 d = p - cc;
        float rho = length(d), R = 0.46 * Cs;
        af = fract(atan(d.x, d.y) / kTurn);
        v = N * af;
        lam = N / (kTurn * max(rho, pr));
        ins = 1.0 - smoothstep(R - 0.5 * pr, R + 0.5 * pr, rho);
        dr = abs(rho - R);
    } else {
        bool up = ((cell.x + cell.y) & 1) == 0;
        float al = up ? q.y : q.x, ac = up ? q.x : q.y;
        vec4 box = vec4((al - fr) * Cs, (1.0 - fr - al) * Cs, (ac - 1.6 * fr) * Cs, (1.0 - 1.6 * fr - ac) * Cs);
        float inside = min(min(box.x, box.y), min(box.z, box.w));
        ins = smoothstep(-0.5 * pr, 0.5 * pr, inside);
        dr = abs(inside);
        af = clamp((al - fr) / (1.0 - 2.0 * fr), 0.0, 1.0);
        v = N * af;
        lam = N / ((1.0 - 2.0 * fr) * Cs);
        if (chart == 2) {
            float m = 10.0;
            vec2 qb = (q - fr) / (1.0 - 2.0 * fr);
            vec2 g2 = floor(qb * m), sl = fract(qb * m);
            float col = (int(g2.y) & 1) == 0 ? g2.x : m - 1.0 - g2.x;
            float idx = g2.y * m + col;
            af = clamp((idx + 0.5) / (m * m), 0.0, 1.0);
            v = N * af;
            lam = 0.0;
            float sq = Cs * (1.0 - 2.0 * fr) / m;
            vec2 ed = min(sl - 0.1, 0.9 - sl) * sq;
            float body = step(0.0, min(min(qb.x, qb.y), min(1.0 - qb.x, 1.0 - qb.y)));
            ins = body * smoothstep(-0.5 * pr, 0.5 * pr, min(ed.x, ed.y));
        }
    }
    float f = chart == 2 ? 0.005 : clamp(0.75 * lam * pr, 0.005, 0.5);
    vec3 col = tallyColAt(chart == 0 ? mod(v, N) : v, f);
    float Cpx = 1080.0 * Cs;
    if (chart == 1) {
        float hg = lam * 0.015 * Cpx / 1080.0;
        col = mix(col, ground, smoothstep(0.03, 0.12, tallyDiff(v - hg, v + hg, f, false)));
    }
    // Keylines.
    float D = uKnob.w;
    vec3 chartCol = mix(ground, col, ins);
    if (D > 0.0) {
        float wPx = D * (0.5 + 0.06 * Cpx);
        float wr = wPx * uPixelScale, ws2 = max(wr, 1.0) * pr, cov = min(wr, 1.0);
        float dk = mix(0.5, 0.92, D);
        float line = 0.0;
        if (chart != 2) {
            // A keyline on each border between shares: the nearest place a voter's share starts.
            float h = min(lam * 0.5 * ws2, 0.25 * N);
            float vb = chart == 0 ? mod(v, N) : v, db = chart == 0 ? min(vb, N - vb) : 1e3;
            for (int i = 0; i < kTallyN; ++i)
                if (gTlo[i] > 0.05 && gTlo[i] < N - 0.05) db = min(db, abs(vb - gTlo[i]));
            line = 1.0 - smoothstep(0.5 * h, h, db);
        }
        float rim = chart == 2 ? 0.0 : 1.0 - smoothstep(0.5 * ws2 - 0.5 * pr, 0.5 * ws2 + 0.5 * pr, dr);
        float inkA = chart == 2 ? cov * (1.0 - ins) * step(0.0, min(min(q.x - fr, q.y - fr), min(1.0 - fr - q.x, 1.0 - fr - q.y)))
                                : cov * max(line * ins, 0.8 * rim);
        chartCol *= 1.0 - dk * inkA;
    }
    return chartCol;
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float a = uAmount;
    if (a <= 0.0) return base;
    vec2 p = toPlane(uv);
    float bs = max(uBarSeconds, 0.05);
    // (1) Cells.
    float Cs = 0.06 * pow(0.5 / 0.06, uKnob.x);  // twice the old top since Athron's test notes (15 Nov 2026; look format 19 moves old looks)
    ivec2 cell = ivec2(floor(p / Cs + 0.5));
    vec2 cc = vec2(cell) * Cs;
    // (2) When the census is taken.
    float H = exp2(float(clamp(uChoice2.x, 0, 2)));
    while (H * bs < 1.5 && H < 16.0) H *= 2.0;
    while (H * bs > 12.0 && H > 1.0) H *= 0.5;
    float bc = H * floor(uBarCount / H);
    float bp = mod(bc - H, 16.0);
    int Lnew = uBeatSlice[(4 * int(bc)) & 63], Lold = uBeatSlice[(4 * int(bp)) & 63];
    if (Lnew >= uSlowSlices) Lnew = -1;
    if (Lold >= uSlowSlices) Lold = -1;
    float tc = (uBarCount - bc + uBarPhase) * bs;
    // (8) Ground.
    vec3 ground = base * (1.0 - 0.95 * uDetail);
    // (7) The sweep.
    float tsw = uKnob2.y * H * bs * 0.9;
    float pg = tsw > 0.0 ? clamp(tc / tsw, 0.0, 1.0) : 1.0;
    // Only the census this pixel shows: the new one where the hand has passed, the old one ahead
    // of it, both only along the hand itself.
    const float eps = 0.004;
    float nw = pg < 1.0 ? 1.0 - smoothstep(pg - eps, pg + eps, tallyAlong(cell, cc, Cs, p)) : 1.0;
    float showAll = smoothstep(0.55, 1.0, a);
    vec3 chartCol = vec3(0.0);
    float show = 0.0;
    float ins, sp, af;
    if (nw > 0.0) {
        chartCol += nw * tallyChart(Lnew, cell, cc, Cs, p, ground, ins, sp, af);
        show += nw * max(smoothstep(0.03, 0.10, sp), showAll);
    }
    if (nw < 1.0) {
        // The old census goes stale while the hand sweeps toward it: its colour drains (its
        // lightness stays, so the sweep never flashes).
        vec3 oldCol = tallyChart(Lold, cell, cc, Cs, p, ground, ins, sp, af);
        oldCol = mix(oldCol, vec3(lum(oldCol)), 0.7 * smoothstep(0.0, 0.25, pg));
        chartCol += (1.0 - nw) * oldCol;
        show += (1.0 - nw) * max(smoothstep(0.03, 0.10, sp), showAll);
    }
    // (9) Which cells show their chart.
    vec3 full = mix(base, chartCol, show);
    return fadeIn(base, full, a);
}
