// Crumple: the picture is printed on a sheet of paper that was balled up and spread out again: a
// network of flat facets with sharp creases at odd angles, each tilted so the lamp lights some
// and leaves others in shade, the print slid a little on each but never torn. Dark valleys, pale
// ridges. With spring up the sheet is crushed again on the downbeat and opens out through the bar.
// The inputs are listed at the top of shaders/effects/common.glsl.
// Knob A crush: uKnob.x, a faintly creased print to a balled-up sheet.
// Knob B facets: uKnob.y, 4 big folds across a height to a fine mesh of 40.
// Knob C lamp: uKnob.z, where the lamp stands, most of the way round a circle (so its ends differ).
// Knob D spring: uKnob.w, a still crumple to crushed fresh each cycle and opening almost flat.
// The fifth control, Paper: uDetail, ink lit as a surface to a real paper print worn on ridges.
// Knob 6 slide: uKnob2.x, print flat (only the light shows the crumple) to each facet shoving
// its piece of print.
// Knob 7 crawl: uKnob2.y, still creases to every corner of the mesh wandering on its own slow
// loop, so the creases slither across the picture.
// Knob 8 rustle: uKnob2.z, still facets to every facet tilting to a new slant every half bar (each
// corner on its own beat), so the light ripples over the sheet and the print shifts.
// Knob 9 roam: uKnob2.w, crushed all over to balled-up patches drifting across a sheet that lies
// flat between them.
// All three run on the bar clock (16 bars round), rest at 0 on the old picture, and change slowly
// enough that nothing flashes: a corner takes half a bar (0.4 s at 300 bpm) to reach a new slant.
// Two jittered triangle meshes, 32 corners worked, 3 reads a pixel. Follows the bar.
// Thauma's own maths.

struct CrumpleLayer { float Ht, St, Hf, dist, ridge; vec2 g, gf; };

float crumpleByte(uint h, int n) { return float((h >> uint(8 * n)) & 255u) / 255.0; }

// The moving knobs' clock, worked out once a pixel: the rustle's beats (keyAt, and keyMask, the
// count of beats in 16 bars less one, a power of two) and the two turns the crawling corners share
// as cosine and sine (a corner picks one and a way round, so no corner needs a sine of its own,
// and the pick is a choice, never a table read by a worked-out number).
struct CrumpleMove { float crawl, rustle, keyAt; uint keyMask; vec2 turn4, turn7; };

// A corner's own heights and shoves, at rest (xy) and on this bar (zw), re-hashed from its cell.
// With rustle the resting pair glides from one beat's slant to the next, on the corner's own beat.
vec4 crumpleCorner(ivec2 b, int n, uint salt, uint barSalt, CrumpleMove mv) {
    int i = b.x - 1 + (n & 3), j = b.y - 1 + (n >> 2);
    uint hc = mixBits(uint(i) * 0x9e3779b1u + uint(j) * 0x85ebca77u + salt);
    uint hh = mixBits(hc ^ barSalt);
    vec2 rest = vec2(2.0 * crumpleByte(hc, 2) - 1.0, 2.0 * crumpleByte(hc, 3) - 1.0);
    if (mv.rustle > 0.0) {
        float u = mv.keyAt + float((hc * 0x9e3779b9u) >> 24) / 256.0;
        uint k = uint(floor(u));
        uint ka = mixBits(hc ^ ((k & mv.keyMask) * 0x632be5abu + 0x1b873593u));
        uint kb = mixBits(hc ^ (((k + 1u) & mv.keyMask) * 0x632be5abu + 0x1b873593u));
        float f = fract(u);
        f = f * f * (3.0 - 2.0 * f);
        vec2 ra = vec2(crumpleByte(ka, 0), crumpleByte(ka, 1)), rb = vec2(crumpleByte(kb, 0), crumpleByte(kb, 1));
        rest = mix(rest, 2.0 * mix(ra, rb, f) - 1.0, mv.rustle);
    }
    return vec4(rest, 2.0 * crumpleByte(hh, 0) - 1.0, 2.0 * crumpleByte(hh, 1) - 1.0);
}

CrumpleLayer crumpleMesh(vec2 pq, float S, float theta, vec2 o, uint salt, uint barSalt, float spring, float Ehat, float Hpx, CrumpleMove mv) {
    vec2 q = turn(pq - vec2(0.5 * uAspect, 0.5), theta) * S + o;
    vec2 sk = vec2(q.x - 0.5773503 * q.y, 1.1547005 * q.y);
    ivec2 b = ivec2(floor(sk));
    // Only the corners' places are kept per pixel; the three corners of the facet found are
    // re-hashed after (a per-pixel table read by a worked-out number sits in slow memory on a GPU).
    vec2 pos[16];
    for (int jj = 0; jj < 4; ++jj) for (int ii = 0; ii < 4; ++ii) {
        int i = b.x - 1 + ii, j = b.y - 1 + jj;
        uint hc = mixBits(uint(i) * 0x9e3779b1u + uint(j) * 0x85ebca77u + salt);
        float b0 = crumpleByte(hc, 0), b1 = crumpleByte(hc, 1);
        float r0 = 0.3 * sqrt(b0);
        vec2 d = vec2(cos(kTurn * b1), sin(kTurn * b1));
        vec2 p = vec2(float(i) + 0.5 * float(j), 0.8660254 * float(j)) + r0 * d;
        // Crawl: the corner circles its resting place on one of the four shared turns; a corner
        // near its lattice point swings wider, and none strays past 0.42 of a cell, so two corners
        // never cross and no facet turns inside out.
        if (mv.crawl > 0.0) {
            uint pick = (hc * 0x9e3779b9u) >> 30;
            vec2 cs = (pick & 2u) != 0u ? mv.turn7 : mv.turn4;
            float sn = (pick & 1u) != 0u ? -cs.y : cs.y;
            p += mv.crawl * (0.42 - r0) * vec2(cs.x * d.x - sn * d.y, sn * d.x + cs.x * d.y);
        }
        pos[jj * 4 + ii] = p;
    }
    float best = -1e9;
    ivec3 bi = ivec3(0);
    vec3 bl = vec3(0.0);
    vec2 bg0 = vec2(0.0), bg1 = vec2(0.0), bg2 = vec2(0.0);
    for (int cj = 0; cj < 3; ++cj) for (int ci = 0; ci < 3; ++ci) for (int t = 0; t < 2; ++t) {
        int n00 = cj * 4 + ci, n10 = n00 + 1, n01 = n00 + 4, n11 = n00 + 5;
        ivec3 id = t == 0 ? ivec3(n00, n10, n01) : ivec3(n10, n11, n01);
        vec2 c0 = pos[id.x], e1 = pos[id.y] - c0, e2 = pos[id.z] - c0;
        float det = e1.x * e2.y - e1.y * e2.x;
        if (abs(det) < 1e-6) continue;
        vec2 gl1 = vec2(e2.y, -e2.x) / det, gl2 = vec2(-e1.y, e1.x) / det;
        vec2 dq = q - c0;
        vec3 lam = vec3(1.0 - dot(dq, gl1) - dot(dq, gl2), dot(dq, gl1), dot(dq, gl2));
        float mn = min(lam.x, min(lam.y, lam.z));
        if (mn > best) { best = mn; bi = id; bl = lam; bg0 = -(gl1 + gl2); bg1 = gl1; bg2 = gl2; }
    }
    vec4 k0 = crumpleCorner(b, bi.x, salt, barSalt, mv), k1 = crumpleCorner(b, bi.y, salt, barSalt, mv), k2 = crumpleCorner(b, bi.z, salt, barSalt, mv);
    vec3 hF = vec3(k0.x, k1.x, k2.x), sF = vec3(k0.y, k1.y, k2.y);
    vec3 hB = vec3(k0.z, k1.z, k2.z), sB = vec3(k0.w, k1.w, k2.w);
    vec3 h = (1.0 - spring) * hF + spring * Ehat * hB;
    vec3 s = (1.0 - spring) * sF + spring * Ehat * sB;
    CrumpleLayer L;
    L.Ht = dot(bl, h); L.St = dot(bl, s); L.Hf = dot(bl, hF);
    L.g = turn(h.x * bg0 + h.y * bg1 + h.z * bg2, -theta);
    L.gf = turn(hF.x * bg0 + hF.y * bg1 + hF.z * bg2, -theta);
    // The crease: the nearest triangle edge, in picture pixels.
    int k = bl.x < bl.y ? (bl.x < bl.z ? 0 : 2) : (bl.y < bl.z ? 1 : 2);
    vec2 glk = k == 0 ? bg0 : k == 1 ? bg1 : bg2;
    L.dist = bl[k] / max(length(glk), 1e-6) * Hpx / S;
    float ee = 0.5 * (hF.x + hF.y + hF.z - hF[k]);
    L.ridge = smoothstep(-0.1, 0.5, ee);
    return L;
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float a = uAmount;
    if (a <= 0.0) return base;
    vec2 size = vec2(textureSize(uPicture, 0));
    float Hpx = size.y;
    vec2 pq = vec2(uv.x * uAspect, uv.y);
    float spring = uKnob.w;
    // (1) Strengths.
    float c = 0.08 + 0.92 * uKnob.x;
    float N = 4.0 * pow(10.0, uKnob.y);
    float mP = uDetail * uDetail;
    // (2) Bar breath: crushed on the downbeat, opening through the cycle.
    float bar = uBarSeconds > 0.05 ? uBarSeconds : 2.0;
    float P = 1.0;
    for (int i = 0; i < 3; ++i) if (P * bar < 1.6) P *= 2.0;
    float phi = (mod(uBarCount, P) + uBarPhase) / P;
    float seed = floor(uBarCount / P);
    float E = (1.0 - exp(-12.0 * phi)) * (exp(-3.0 * phi) - exp(-3.0)) / (1.0 - exp(-3.0));
    float Ehat = E / 0.5214;
    uint barSalt = mixBits(uint(seed) * 0x27d4eb2du);
    float swing = 2.0 * cellRandom(ivec2(int(seed), 7), 0x51u) - 1.0;
    // (2b) The moving knobs' clock: the bar count, 16 bars round, so every loop closes.
    CrumpleMove mv;
    mv.crawl = uKnob2.y;
    mv.rustle = uKnob2.z;
    float roam = uKnob2.w;
    float t16 = mod(uBarCount, 16.0) + uBarPhase;
    // A rustle beat is half a bar, whatever the tempo: one picked from the tempo would hop between
    // two lengths when a wobbling clock sits on the line, and every corner would jump. At 300 bpm a
    // corner still takes 0.8 s to slant one way and back, well under the flash limit.
    const float beatBars = 0.5;
    mv.keyMask = 31u;
    mv.keyAt = t16 / beatBars;
    // The crawl's turns: 4 and 7 times round in 16 bars (each corner also picks its way round).
    float w4 = kTurn * 4.0 * t16 / 16.0, w7 = kTurn * 7.0 * t16 / 16.0;
    mv.turn4 = vec2(cos(w4), sin(w4));
    mv.turn7 = vec2(cos(w7), sin(w7));
    // (3, 4) Two mesh layers.
    float S1 = N, S2 = 2.7 * N;
    CrumpleLayer L1 = crumpleMesh(pq, S1, radians(11.0), vec2(17.3, 5.1), 0xC1u, barSalt, spring, Ehat, Hpx, mv);
    CrumpleLayer L2 = crumpleMesh(pq, S2, radians(48.0), vec2(-3.7, 11.9), 0xC2u, barSalt ^ 0x2Bu, spring, Ehat, Hpx, mv);
    // (4b) Roam: how crushed the sheet is here, from flat to half again as crushed, in patches that
    // circle the picture once in 16 bars, reshaped by a finer swell that rolls the other way.
    float cl = 1.0;
    if (roam > 0.0) {
        float w = kTurn * t16 / 16.0;
        float m = 0.72 * softNoise(pq * 1.4 + 1.1 * vec2(cos(w), sin(w)), 0xC3u)
                + 0.28 * (0.5 + 0.5 * sin(4.3 * pq.x - 2.0 * w) * sin(3.7 * pq.y + 3.0 * w + 1.3));
        cl = mix(1.0, 1.5 * smoothstep(0.3, 0.7, m), roam);
    }
    float Hfix = cl * (L1.Hf + 0.35 * L2.Hf);
    vec2 G = cl * (L1.g + 0.35 * 2.7 * L2.g);
    vec2 Gfix = cl * (L1.gf + 0.35 * 2.7 * L2.gf) * (1.0 - spring);
    // (5) Slide.
    float As = a * c * cl * mix(0.0, 0.6, uKnob2.x);
    vec2 dsh = As * (vec2(L1.St, L1.Ht) / S1 + 0.35 * vec2(L2.St, L2.Ht) / S2);
    vec2 duv = dsh / vec2(uAspect, 1.0);
    vec3 col = mirrored(uv - duv);
    // (8) Creases, needed by the paper's wear.
    float w1 = clamp((1.0 + 1.5 * c) * uPixelScale, 0.8, max(0.1 * Hpx / S1, 0.8));
    float w2 = clamp(0.7 * w1, 0.6, max(0.1 * Hpx / S2, 0.6));
    float line1 = 1.0 - smoothstep(0.35 * w1, w1, L1.dist);
    float line2 = 0.55 * (1.0 - smoothstep(0.3 * w2, w2, L2.dist));
    float valley1 = 1.0 - L1.ridge, valley2 = 1.0 - L2.ridge;
    // (6) Paper.
    vec2 fp = (uv - duv) * size / max(uPixelScale, 1e-3);
    float f1 = softNoise(fp / 2.5, 0x5Au);
    float f2 = softNoise(turn(fp, radians(20.0)) * vec2(0.12, 0.6), 0x5Bu);
    vec3 paperTone = vec3(0.92, 0.89, 0.80) * (1.0 + 0.06 * (f1 - 0.5) + 0.04 * (f2 - 0.5));
    vec3 printed = paperTone * (0.035 + 0.965 * clamp(col, 0.0, 1.0)) + 0.2 * max(col - 1.0, vec3(0.0));
    float cL = c * cl;  // the crush here (roam), for the creases' ink and wear
    float wear = clamp(0.75 * cL * (L1.ridge * line1 + L2.ridge * line2) + 0.15 * c * smoothstep(0.4, 1.0, Hfix) * f1, 0.0, 1.0);
    printed = mix(printed, paperTone, wear);
    vec3 print_ = mix(col, printed, mP);
    // (7) Light, zero mean.
    float az = kTurn * 0.85 * uKnob.z + 0.14 * spring * Ehat * swing;
    vec2 Ld = vec2(cos(az), sin(az));
    float kk = 0.9 * c;  // steep enough that lit and shaded facets read as folds, not haze
    vec2 nf = -kk * Gfix / sqrt(1.0 + kk * kk * dot(Gfix, Gfix));
    vec2 nt = -kk * G / sqrt(1.0 + kk * kk * dot(G, G));
    float lf = 0.85 * dot(nf, Ld), lt = 0.85 * dot(nt, Ld);
    float shade = 1.0 + lf + clamp(lt - lf, -0.2, 0.2);
    float crease = 1.0 - min(0.4 * cL * (valley1 * line1 + valley2 * line2), 0.45) + 0.15 * cL * (L1.ridge * line1 + L2.ridge * line2) * (1.0 - mP);
    float occl = 1.0 - 0.22 * c * smoothstep(0.0, 1.0, -Hfix);
    // (9) Out.
    vec3 full = max(print_ * shade * crease * occl, vec3(0.0));
    return fadeIn(base, full, a);
}
