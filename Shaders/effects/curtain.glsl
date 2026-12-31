// Curtain: the picture hangs like a curtain of light folded into pleats. A little and it sways
// like printed silk; turned up, the pleats fold right over, so in places the same part of the
// picture shows two, three or five times side by side, and every fold line shines as a bright
// seam, as the folds of the northern lights do. A wavy hem can rise from the bottom, with fine
// upright rays streaming off the bright parts.
// The inputs are listed at the top of shaders/effects/common.glsl.
// Knob A folds: uKnob.x, silk sway with no overlap to three to five deep with bright seams.
// Knob B open (saved as "hem"; 15 Nov 2026, Athron's test notes: it was a wavy hem rising from the
// bottom): the curtain draws apart from the middle like a stage curtain, each half sliding to its
// side and bunching up there, folds gathering deeper, the plain picture behind; at the top each half
// is gathered into an eighth of its width. An older look's hem opens nothing (look format 19).
// Knob C rays: uKnob.z, none to rays a seventh of the screen long.
// Knob D pace: uKnob.w, runs the clock uPhase that moves the folds.
// The fifth control, Aurora: uDetail, flat folds, to bright seams, to seams with a green-to-red
// sky tint.
// Knob 6 pleat: uKnob2.x, fine ripples to two or three huge drapes.
// Knob 7 way: uKnob2.y, the curtain turned a whole turn round (15 Nov 2026; it picked hanging or
// lying): 0 hangs, a quarter lies in rows with its foot at the left, as "lying" did (an older look's
// choice opens there, look format 19), and the curtain opens along the same turn.
// Knob 8 aurora hue: uKnob2.z (15 Nov 2026, Athron's test notes), turns the cloth's colours round
// nine tenths of the wheel (so the knob's two ends differ): with Aurora up, its green-to-red sky
// tint becomes blues and violets or golds; below, the picture's own colours in the folds. 0 = as
// it always was.
// Each pixel scans the fold map for every piece of cloth that lands on it (at most 5), lights
// the overlaps like a caustic, and reads each piece once (three times with rays).
// Thauma's own maths.

const vec3 kCurtainShare = vec3(0.65, 0.20, 0.15);
vec3 gCurtainK, gCurtainG, gCurtainPh;
float gCuTurn, gCuExtX, gCuExtY;  // the way's turn, and the screen's width and height in the turned frame

// A point of the cloth (across sx, up y 0..1 in the turned frame) back to the picture.
vec2 curtainUV(float sx, float y) {
    return toUV(turn(vec2(sx - 0.5 * gCuExtX, (y - 0.5) * gCuExtY), -gCuTurn));
}

float curtainX(float s) {
    vec3 a = gCurtainK * s + gCurtainPh;
    return s + dot(gCurtainG / gCurtainK, sin(a));
}
float curtainSlope(float s) {
    return 1.0 + dot(gCurtainG, cos(gCurtainK * s + gCurtainPh));
}
// One Newton step from s, kept inside [lo, hi].
float curtainRefine(float s, float X, float lo, float hi) {
    float d1 = curtainSlope(s);
    if (abs(d1) > 0.15) s = clamp(s - (curtainX(s) - X) / d1, lo, hi);
    return s;
}

// The sheets found so far, as plain values (an array written at a changing place is slow).
float gCuS0, gCuS1, gCuS2, gCuS3, gCuS4, gCuS5, gCuW0, gCuW1, gCuW2, gCuW3, gCuW4, gCuW5;
int gCuN;
void curtainPush(float s, float w) {
    if (gCuN == 0) { gCuS0 = s; gCuW0 = w; }
    else if (gCuN == 1) { gCuS1 = s; gCuW1 = w; }
    else if (gCuN == 2) { gCuS2 = s; gCuW2 = w; }
    else if (gCuN == 3) { gCuS3 = s; gCuW3 = w; }
    else if (gCuN == 4) { gCuS4 = s; gCuW4 = w; }
    else if (gCuN == 5) { gCuS5 = s; gCuW5 = w; }
    else return;
    ++gCuN;
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float a = uAmount;
    if (a <= 0.0) return base;
    gCuTurn = uKnob2.y * kTurn;
    float cT = abs(cos(gCuTurn)), sT = abs(sin(gCuTurn));
    gCuExtX = cT * uAspect + sT;
    gCuExtY = cT + sT * uAspect;
    vec2 pt = turn(toPlane(uv), gCuTurn);
    float X = pt.x + 0.5 * gCuExtX;
    float Y = pt.y / gCuExtY + 0.5;
    float W = gCuExtX;
    float t = uPhase;
    float F = uKnob.x, Hk = 0.0, Rk = uKnob.z;  // the old hem is gone (Hk 0: no hem)
    // Open: each half gathered into `gather` of its width at its own side; a point of the screen in
    // a half is read from the cloth at Xc, the gap between shows the plain picture.
    float open = uKnob.y;
    float gather = 1.0 - 0.875 * open;
    float mid = 0.5 * W;
    float inCloth = 1.0, Xc = X;
    if (open > 0.0) {
        float edgeL = mid * gather - X, edgeR = X - (W - mid * gather);
        float ehx = 1.5 / 1080.0;
        // Shifted by its own softness, so the cloth is whole at the first touch of Open and the gap
        // grows from nothing (no dark line popping in at the middle).
        inCloth = smoothstep(-ehx, ehx, max(edgeL, edgeR) + ehx);
        Xc = X < mid ? X / gather : W - (W - X) / gather;
        if (inCloth <= 0.0) {
            // The plain picture, a soft shadow beside each half.
            float dGap = min(-edgeL, -edgeR);
            return fadeIn(base, base * (1.0 - 0.45 * exp(-max(dGap - 2.0 * ehx, 0.0) / 0.03)), a);  // from the soft edge on
        }
    }
    X = Xc;
    // (1) Strengths.
    float q = mix(0.6, 1.0, a);
    float fade = a;  // faint at 10%: the folds deepen with the amount and the cloth fades in with it
    // Gathered cloth folds deeper, but never past the old top (8.02): the 28-step scan below is
    // built for that, so more would miss crossings and shimmer.
    float G = min((0.12 + 7.9 * pow(F, 1.6)) * q * (1.0 + 1.5 * open), 8.02);
    float e = 0.3 - 0.25 * F;
    float gam = 0.3 * min(2.0 * uDetail, 1.0);
    float Tn = clamp(2.0 * uDetail - 1.0, 0.0, 1.0) * q;
    float y0 = mix(-0.04, 0.24, Hk);
    float Hs = Hk * q;
    float Rr = 0.14 * Rk * q;
    // (2) Fold map.
    float kap = exp2(mix(1.14, -1.15, uKnob2.x));
    gCurtainK = kap * vec3(kTurn / 0.36, kTurn / 0.17, kTurn / 0.27);
    gCurtainG = vec3(0.65 * G, 0.20 * G, 0.15 * G * (0.4 + 0.6 * (1.0 - Y)));
    gCurtainPh = kTurn * vec3(1.0, -2.0, 3.0) * t + vec3(0.0, 1.7, 4.1) + kap * vec3(2.2, -3.1, 4.6) * (Y - 0.5);
    float Ad = 0.0491 * G / kap;
    // (3) Scan.
    float Aw = 1.05 * Ad + 0.004;
    float hs = 2.0 * Aw / 28.0;
    float s0 = X - Aw;
    // One pass: d is worked out by turning the sines along, kept as the last three values (no
    // arrays, so it stays in registers), and each crossing and near miss is found as it passes.
    vec3 c = cos(gCurtainK * s0 + gCurtainPh), sn = sin(gCurtainK * s0 + gCurtainPh);
    vec3 Cs = cos(gCurtainK * hs), Ss = sin(gCurtainK * hs);
    vec3 amp = gCurtainG / gCurtainK;
    float eps = 3.0 / 1080.0;
    float dA = 0.0, dB = 0.0;  // d[m - 2], d[m - 1]
    gCuN = 0;
    for (int m = 0; m <= 28; ++m) {
        float dC = s0 + float(m) * hs + dot(amp, sn) - X;
        vec3 c2 = c * Cs - sn * Ss;
        sn = sn * Cs + c * Ss;
        c = c2;
        // (3) A crossing between m - 1 and m.
        if (m >= 1 && (dB < 0.0) != (dC < 0.0)) {
            float lo = s0 + float(m - 1) * hs;
            float sx = curtainRefine(lo + hs * dB / (dB - dC), X, lo, lo + hs);
            float sl = curtainSlope(sx);
            curtainPush(sx, 1.0 / sqrt(sl * sl + e));
        }
        // (4) Near misses at m - 1: folds growing in.
        if (m >= 2 && m <= 28 && (dA < 0.0) == (dB < 0.0) && (dC < 0.0) == (dB < 0.0)
            && abs(dB) <= abs(dA) && abs(dB) <= abs(dC)) {
            float cc2 = (dA - 2.0 * dB + dC) / 2.0;
            float c1 = (dC - dA) / 2.0;
            if (cc2 * sign(dB) > 0.0) {
                float uu = clamp(-c1 / (2.0 * cc2), -1.0, 1.0);
                float sm = s0 + float(m - 1) * hs;
                float st = sm + uu * hs;
                float dt = dB - c1 * c1 / (4.0 * cc2);
                if ((dt < 0.0) != (dB < 0.0)) {
                    float r = sqrt(max(-dt / cc2, 0.0)) * hs;
                    float sa = curtainRefine(st - r, X, sm - hs, sm + hs), sb = curtainRefine(st + r, X, sm - hs, sm + hs);
                    float la = curtainSlope(sa), lb = curtainSlope(sb);
                    curtainPush(sa, 1.0 / sqrt(la * la + e));
                    curtainPush(sb, 1.0 / sqrt(lb * lb + e));
                } else if (abs(dt) < eps) {
                    float sl = curtainSlope(st);
                    curtainPush(st, 2.0 * (1.0 - smoothstep(0.0, eps, abs(dt))) / sqrt(sl * sl + e));
                }
            }
        }
        dA = dB; dB = dC;
    }
    int n = gCuN;
    // At most 5 sheets: a sixth drops the lightest.
    if (n == 6) {
        float wl = min(min(min(gCuW0, gCuW1), min(gCuW2, gCuW3)), gCuW4);
        if (gCuW5 > wl) {
            if (gCuW0 == wl) { gCuS0 = gCuS5; gCuW0 = gCuW5; }
            else if (gCuW1 == wl) { gCuS1 = gCuS5; gCuW1 = gCuW5; }
            else if (gCuW2 == wl) { gCuS2 = gCuS5; gCuW2 = gCuW5; }
            else if (gCuW3 == wl) { gCuS3 = gCuS5; gCuW3 = gCuW5; }
            else { gCuS4 = gCuS5; gCuW4 = gCuW5; }
        }
        n = 5;
    }
    if (n == 0) return inCloth < 1.0 ? fadeIn(base, mix(base * 0.55, base, inCloth), a) : base;  // still the soft leading edge
    // (5) Each sheet's colour, (6) added up like a caustic.
    float Wall = 0.0, Wcov = 0.0;
    vec3 acc = vec3(0.0);
    float eh = 2.5 / 1080.0;
    float Bw = 0.028 * (0.3 + 0.7 * Hk);
    for (int j = 0; j < 5; ++j) {
        if (j >= n) break;
        float s = j == 0 ? gCuS0 : j == 1 ? gCuS1 : j == 2 ? gCuS2 : j == 3 ? gCuS3 : gCuS4;
        float wjj = j == 0 ? gCuW0 : j == 1 ? gCuW1 : j == 2 ? gCuW2 : j == 3 ? gCuW3 : gCuW4;
        vec2 f = curtainUV(s, Y);
        vec3 c0 = mirrored(f);
        vec3 C = c0;
        if (Rk > 0.0) {
            float o = softNoise(vec2(s * 150.0, 2.7), 31u);
            float Rj = Rr * (0.4 + 0.6 * o);
            vec3 ray = vec3(0.0);
            // Two reads up the ray at a distance that changes from pixel to pixel, so the ray is one
            // fine streak fading with its length, never a few stepped copies.
            float jt = cellRandom(ivec2(gl_FragCoord.xy), 0x43555254u);
            for (int k = 1; k <= 2; ++k) {
                float x = (float(k) - jt) / 2.0;
                float yk = max(Y - Rj * x, 0.002);
                vec3 ck = mirrored(curtainUV(s, yk));
                ray = max(ray, ck * (0.95 - 0.6 * x));
            }
            C = mix(c0, max(c0, ray), Rk);
        }
        float hj = y0 + Bw * (sin(kTurn / 0.29 * s + kTurn * 2.0 * t + 0.6) + 0.45 * sin(kTurn / 0.093 * s - kTurn * 3.0 * t + 2.1));
        float z = Y - hj;
        float cov = smoothstep(-eh, eh, z);
        float prof = (1.0 + 0.6 * Hs * exp(-max(z, 0.0) / 0.035)) * (1.0 - 0.45 * Hs * smoothstep(0.03, 0.85, z));
        float zz = clamp(z / 0.75, 0.0, 1.0);
        vec3 col = mix(vec3(0.10, 1.00, 0.55), vec3(0.85, 0.20, 0.75), smoothstep(0.0, 0.55, zz));
        col = mix(col, vec3(1.00, 0.15, 0.22), smoothstep(0.45, 1.0, zz));
        vec3 tinted = col * lum(C) / max(lum(col), 0.3);
        vec3 D = turnHue(mix(C, tinted, Tn), 0.9 * kTurn * uKnob2.z) * prof;
        Wall += wjj;
        Wcov += wjj * cov;
        acc += wjj * cov * D;
    }
    float W0 = 1.0 / sqrt(1.0 + e);
    float gain = min(pow(Wall / W0, gam), 2.0);
    vec3 sheet = gain * acc / max(Wall, 1e-6);
    vec3 under = base * (1.0 - 0.55 * Hs);
    vec3 full = sheet + (1.0 - Wcov / max(Wall, 1e-6)) * under;
    full = limitBrightness(full, 4.0);
    if (inCloth < 1.0) full = mix(base * 0.55, full, inCloth);  // the leading edge of a half, soft
    return fadeIn(base, full, fade);
}
