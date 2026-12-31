// Fray: the picture becomes woven cloth coming undone. Above a ragged front it is whole, with a
// faint weave; past the front it hangs in separate threads of its own colours, each its own
// length, kinked like pulled wool and swinging slowly, near-dark between them. It unravels from
// the bottom, the sides, all four edges, or from every outline, so each shape drips a curtain of
// its own coloured threads into what lies below.
// The inputs are listed at the top of shaders/effects/common.glsl.
// Knob A threads: uKnob.x, 400 hairline threads a screen height to 40 thick cords.
// Knob B reach: uKnob.y, how far it frays: a 4 px fringe to 70% of the screen in threads.
// Knob C edge: uChoice.z, bottom, sides, all four edges, or every outline.
// Knob D sway: uKnob.w, runs the clock uPhase that swings the threads; also sets the swing size.
// The fifth control, Ragged: uDetail, a neat cut fringe to a torn front.
// Knob 6 crimp: uKnob2.x, straight combed silk to crinkled wool.
// Knob 7 wind: uKnob2.y, threads hanging straight to streaming to one side.
// Edge modes 5 reads a pixel (9 on a corner diagonal); outlines 24 to 27.
// Thauma's own maths.

uint frayHash(uint x) {
    x ^= x >> 16; x *= 0x7feb352du; x ^= x >> 15; x *= 0x846ca68bu; x ^= x >> 16;
    return x;
}
// Fixed per thread, never reseeded. Slots: 0 length, 1 sway phase, 2 sway harmonic, 3 crimp
// phase, 4 depth, 5 sway size, 6 weft stub. Edges: 0 bottom, 1 top, 2 left, 3 right, 4 outlines.
float frayH(int j, int k, int edge) {
    return float(frayHash(uint((j + 8192) * 64 + edge * 8 + k))) / 4294967296.0;
}

// Edge frame (c along the edge, e in from it) to picture coordinates.
vec2 frayUV(vec2 ce, int edge) {
    if (edge == 0) return vec2(ce.x / uAspect, ce.y);
    if (edge == 1) return vec2(ce.x / uAspect, 1.0 - ce.y);
    if (edge == 2) return vec2(ce.y / uAspect, ce.x);
    if (edge == 3) return vec2((uAspect - ce.y) / uAspect, ce.x);
    return vec2(ce.x / uAspect, ce.y);  // outlines: screen heights from the lower left
}
vec3 frayPic(vec2 ce, int edge) {
    return texture(uPicture, clamp(frayUV(ce, edge), vec2(0.0), vec2(1.0))).rgb;
}
float frayKey(vec2 P) { return pow(lum(texture(uPicture, clamp(frayUV(P, 4), vec2(0.0), vec2(1.0))).rgb), 1.0 / 3.0); }

// The whole cloth or loose threads for one edge (or the outlines, edge 4), at c, e.
vec3 frayEdge(float c, float e, int edge, float p, float F, float capMode, float capSpeed, vec3 base) {
    float pr = 1.0 / (1080.0 * max(uPixelScale, 1e-3));
    float R = uDetail, D = uKnob.w;
    float Kc = uKnob2.x, Kw = uKnob2.y;
    bool outlines = edge == 4;
    bool sides = edge == 2 || edge == 3;
    int K = outlines ? 1 : 2;
    int i = int(floor(c / p));
    float cs = outlines ? min(2.0 * Kc, 1.0) : 2.0 * Kc;

    float cov1 = 0.0, cov2 = 0.0, z1 = -1.0, z2 = -1.0, sh1 = 1.0, sh2 = 1.0;
    vec3 col1 = vec3(0.0), col2 = vec3(0.0);
    float dmin = 1e9;
    float sOwn = -1.0, wOwn = 0.0, LOwn = 0.0, xOwn = 0.0;
    for (int dj = -2; dj <= 2; ++dj) {
        if (dj < -K || dj > K) continue;
        int j = i + dj;
        float g = mix(1.0, 0.2 + 0.8 * pow(frayH(j, 0, edge), 0.7), R);
        float s, L, wE = 1.0, root = 0.0;
        bool found = true;
        if (!outlines) {
            L = F * g;
            s = L - e;
        } else {
            // (3c) Find the outline above this pixel along the thread's own column.
            float xs = (float(j) + 0.5) * p;
            L = F * g;
            float dl = max(F / 3.0, 2.0 * pr);
            float y0 = floor(e / dl) * dl;
            float kq[6];
            for (int n = 0; n < 6; ++n) kq[n] = frayKey(vec2(xs, y0 + float(n) * dl));
            found = false;
            int tries = 0;
            for (int n = 0; n < 4; ++n) {
                float str = min(abs(kq[n + 1] - kq[n]), abs(kq[n + 2] - kq[n]));
                float w = smoothstep(0.07, 0.17, str);
                if (w <= 0.01) continue;
                float ya = y0 + float(n) * dl, yb = ya + dl;
                float ym = 0.5 * (ya + yb);
                float km = frayKey(vec2(xs, ym));
                float target = 0.5 * (kq[n] + kq[n + 1]);
                float r;
                if ((target - kq[n]) * (target - km) <= 0.0)
                    r = ya + (ym - ya) * clamp((target - kq[n]) / (km - kq[n] + 1e-5), 0.0, 1.0);
                else
                    r = ym + (yb - ym) * clamp((target - km) / (kq[n + 1] - km + 1e-5), 0.0, 1.0);
                ++tries;
                if (r < e) { if (tries >= 2) break; continue; }
                root = r; wE = w; found = true;
                break;
            }
            s = found ? root - e : -1.0;
        }
        if (dj == 0) { sOwn = s; wOwn = found ? wE : 0.0; LOwn = L; }
        if (!found || s <= 0.0) continue;
        // (4) Centre line.
        float u = clamp(s / max(L, 1e-5), 0.0, 1.0);
        float r = smoothstep(0.0, p, s);
        float eAlong = outlines ? e : e;
        float cr = p * (0.06 + 0.14 * u) * r * cs * sin(kHalfTurn * eAlong / p + kHalfTurn * float(j & 1) + 0.6 * frayH(j, 3, edge));
        float Aw = (0.3 + 0.7 * D) * (0.5 + 0.5 * frayH(j, 5, edge)) * clamp(L / (6.0 * p), 0.3, 1.5);
        Aw = min(Aw, min(capMode * (1.0 - Kw), capSpeed));
        float sw = Aw * p * u * u * (sin(kTurn * (uPhase + frayH(j, 1, edge))) + 0.3 * sin(kTurn * (2.0 * uPhase + frayH(j, 2, edge)))) / 1.3;
        float wd = Kw * capMode * p * u * u;
        float dr = sides ? -0.3 * p * u * u : 0.0;
        float off = cr + sw + wd + dr;
        float xj = (float(j) + 0.5) * p + off;
        if (dj == 0) xOwn = xj;
        // (5) Coverage and shading.
        float w = mix(1.0, 0.8, r) * (1.0 - 0.375 * u);
        float hw = 0.5 * p * w;
        float d = abs(c - xj);
        dmin = min(dmin, d - hw);
        float freeJ = smoothstep(0.0, pr, s);
        if (outlines) freeJ *= 1.0 - smoothstep(L - pr, L, s);
        float cov = clamp((hw - d) / pr + 0.5, 0.0, 1.0) * wE * freeJ;
        if (cov <= 0.0) continue;
        float sh = mix(1.0, 0.62 + 0.38 * sqrt(max(0.0, 1.0 - (d / hw) * (d / hw))), r);
        float cu = c - off;
        vec3 colj = outlines ? frayPic(vec2(cu, mix(root + 2.0 * pr, e, 0.6 * u)), 4)
                             : mix(frayPic(vec2(cu, e), edge), frayPic(vec2(cu, L), edge), 0.3);
        // (6) Depth: keep the two in front.
        float z = frayH(j, 4, edge);
        if (z > z1) { z2 = z1; cov2 = cov1; col2 = col1; sh2 = sh1; z1 = z; cov1 = cov; col1 = colj; sh1 = sh; }
        else if (z > z2) { z2 = z; cov2 = cov; col2 = colj; sh2 = sh; }
    }

    // (7) Behind: the woven cloth, or the dark gap with contact shadows and weft stubs.
    int rw = int(floor(e / p));
    float fx = fract(c / p), fy = fract(e / p);
    float pw = ((i + rw) & 1) == 0 ? sin(kHalfTurn * fx) : sin(kHalfTurn * fy);
    float nf = 1.0 - smoothstep(0.0, 3.0 * p, -sOwn);
    vec3 cloth = base * (1.0 - (0.05 + 0.11 * nf) * (1.0 - pw));
    vec3 behind = cloth;
    if (sOwn > 0.0) {
        float zone = wOwn * smoothstep(0.0, pr, sOwn);
        vec3 back = 0.12 * base * (0.55 + 0.45 * smoothstep(0.0, 0.5 * p, dmin));
        if (sOwn < 1.5 * p && frayH(i * 4096 + rw, 6, edge) > 0.55) {
            float ls = p * (0.2 + 0.5 * frayH(i, 6, edge));
            float along = c - xOwn;
            if (along > 0.0 && along < ls && abs(fy - 0.5) < 0.15) back = 0.85 * base;
        }
        behind = mix(cloth, back, zone);
    }
    // (8) Front to back.
    return cov1 * sh1 * col1 + (1.0 - cov1) * (cov2 * sh2 * col2 + (1.0 - cov2) * behind);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float a = uAmount;
    if (a <= 0.0) return base;
    vec2 P = uv * vec2(uAspect, 1.0);
    float pr = 1.0 / (1080.0 * max(uPixelScale, 1e-3));
    // (1) Pitch, (2) reach.
    float Nth = 400.0 * pow(0.1, uKnob.x);
    float p = max(1.0 / Nth, 2.5 * pr);
    float F = 0.004 + 0.696 * pow(uKnob.y, 1.5);
    float D = uKnob.w;
    float t4 = max(4.0 * (D - 0.75), 0.0);
    float f = 0.3 * (D + 0.8 * t4 * t4);
    float capSpeed = 3.0 / (kTurn * max(f, 1e-4) * 1.23);
    int mode = clamp(uChoice.z, 0, 3);
    vec3 col;
    if (mode == 0) {
        col = frayEdge(P.x, P.y, 0, p, F, 1.5, capSpeed, base);
    } else if (mode == 1) {
        float Fs = min(F, 0.45 * uAspect);
        bool left = P.x < 0.5 * uAspect;
        col = left ? frayEdge(P.y, P.x, 2, p, Fs, 1.2, capSpeed, base)
                   : frayEdge(P.y, uAspect - P.x, 3, p, Fs, 1.2, capSpeed, base);
    } else if (mode == 2) {
        float F4 = min(F, 0.4);
        bool bottom = P.y < 0.5, left = P.x < 0.5 * uAspect;
        float dh = bottom ? P.y : 1.0 - P.y;
        float dv = left ? P.x : uAspect - P.x;
        float w = smoothstep(-1.5 * pr, 1.5 * pr, dh - dv);  // 0: the level edge is nearer
        vec3 ch = vec3(0.0), cv = vec3(0.0);
        if (w < 1.0) ch = bottom ? frayEdge(P.x, P.y, 0, p, F4, 1.5, capSpeed, base)
                                 : frayEdge(P.x, 1.0 - P.y, 1, p, F4, 1.5, capSpeed, base);
        if (w > 0.0) cv = left ? frayEdge(P.y, P.x, 2, p, F4, 1.2, capSpeed, base)
                               : frayEdge(P.y, uAspect - P.x, 3, p, F4, 1.2, capSpeed, base);
        col = mix(ch, cv, w);
    } else {
        float Fo = min(0.5 * F, 0.35);
        col = frayEdge(P.x, P.y, 4, p, Fo, 0.9, capSpeed, base);
    }
    return fadeIn(base, col, a);
}
