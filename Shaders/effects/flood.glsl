// Flood: the picture becomes a landscape, dark places low and bright places high, and water
// rises and falls through it like a tide. Under the water the picture is seen through moving
// ripples, bending more the deeper it is, losing its reds and then its greens until the deepest
// parts sink into the water's colour. Foam lace rides every shoreline; when the tide goes out the
// ground is left darker and glossy, drying back. The surge sea sends one wave in from the side on
// the bar.
// The inputs are listed at the top of shaders/effects/common.glsl.
// Knob A height: uKnob.x, the water level: only the blackest shadows drown, up to all but the highlights.
// Knob B swell: uKnob.y, still water to big tides.
// Knob C murk: uKnob.z, clear gently tinted water to deep parts lost in the water's colour.
// Knob D pace: uKnob.w, runs the clock uPhase (the tide); in surge, 4, 2 or 1 bars a surge.
// The fifth control, Foam: uDetail, hairline foam at the middle, wide lace either side; near its
// low end the land is tipped so the bright parts flood first.
// Knob 6 sea: uChoice2.x, tide or one surge from the side on the bar.
// Knob 7 chop: uKnob2.y, glassy pond to rough sea.
// Knob 8 water: uKnob2.z, the water's colour round the wheel; blue-green at the middle.
// 9 reads a pixel under water, 7 on land.
// Thauma's own maths.

float floodHt(vec3 c) { return (sqrt(min(lum(c), 1.0) + 0.01) - 0.1) / 0.905; }

const float kFloodLam[5] = float[5](0.12, 0.09, 0.045, 0.038, 0.031);
const float kFloodDir[5] = float[5](15.0, 70.0, 100.0, 220.0, 340.0);
const float kFloodTurns[5] = float[5](4.0, 5.0, 9.0, 11.0, 13.0);
const float kFloodW[5] = float[5](0.45, 0.35, 0.30, 0.25, 0.22);
const float kFloodOff[5] = float[5](0.0, 1.7, 0.4, 2.9, 4.1);

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float a = uAmount;
    if (a <= 0.0) return base;
    vec2 p = toPlane(uv);
    float Lv = uKnob.x, Sw = uKnob.y, Mk = uKnob.z, Pc = uKnob.w;
    float Ch = uKnob2.y, Wa = uKnob2.z;
    // (1) Height, steadied by two slices of the last moment.
    vec2 o = max(2.5 * uPixelScale, 1.0) / vec2(textureSize(uPicture, 0));
    float Hnow = (2.0 * floodHt(base) + floodHt(texture(uPicture, uv + vec2(o.x, 0.0)).rgb)
                 + floodHt(texture(uPicture, uv - vec2(o.x, 0.0)).rgb) + floodHt(texture(uPicture, uv + vec2(0.0, o.y)).rgb)
                 + floodHt(texture(uPicture, uv - vec2(0.0, o.y)).rgb)) / 6.0;
    float H = Hnow;
    if (uFastFilled >= 3)
        H = 0.6 * Hnow + 0.2 * floodHt(historySlice(uFast, uFastSlices, uFastHead, uv, 1))
                       + 0.2 * floodHt(historySlice(uFast, uFastSlices, uFastHead, uv, 2));
    float tip = smoothstep(0.25, 0.12, uDetail);  // only the knob's low end tips the land
    H = mix(H, 1.0 - H, tip);
    // (2) Water level.
    // Tipped land floods from the bright parts, the few; the water rises to match, so it never vanishes.
    float W0 = min(0.02 + 0.88 * Lv + 0.3 * tip, 0.95);
    float s = 0.2 * Sw;
    bool surge = uChoice2.x == 1;
    float W, wet = 0.0;
    float Wlow = 0.0, sB = 0.0, cyc = 0.0, cc = 0.0;
    if (!surge) {
        W = W0 + s * sin(kTurn * uPhase);
    } else {
        float nb = Pc < 0.34 ? 4.0 : Pc < 0.67 ? 2.0 : 1.0;
        for (int k = 0; k < 4; ++k) if (nb * uBarSeconds < 1.2 && nb < 16.0) nb *= 2.0;
        cyc = fract((uBarCount + uBarPhase) / nb);
        bool left = mod(floor(uBarCount / 4.0), 2.0) < 0.5;
        float s01 = left ? uv.x : 1.0 - uv.x;
        cc = fract(cyc - 0.2 * s01);
        float g = cc < 0.3 ? pow(sin(0.5 * kHalfTurn * cc / 0.3), 2.0)
                : cc < 0.75 ? 0.5 + 0.5 * cos(kHalfTurn * (cc - 0.3) / 0.45) : 0.0;
        sB = max(s, 0.06);
        Wlow = W0 + 0.12 * (0.5 - s01) - sB;
        W = Wlow + 2.0 * sB * g;
        if (Pc < 0.02) W = Wlow;
    }
    float d = W - H;
    float m = smoothstep(-0.02, 0.02, d);
    float dd = clamp(d, 0.0, 0.5);
    // (3) Wet margin where the water has just left.
    if (!surge) {
        if (s > 1e-4) {
            float u = (H - W0) / s;
            if (u > -1.0 && u < 1.0 && W < H) {
                float fallPh = fract(0.5 - asin(u) / kTurn);
                float since = fract(uPhase - fallPh);
                wet = exp(-since / 0.2);
            }
        }
    } else {
        float u = (H - Wlow) / (2.0 * sB);
        if (u > 0.0 && u < 1.0 && W < H) {
            float cUnc = 0.3 + 0.45 * acos(2.0 * u - 1.0) / kHalfTurn;
            if (cc > cUnc) wet = exp(-(cc - cUnc) / 0.12) * (1.0 - smoothstep(0.72, 0.8, cc));
        }
    }
    float damp = 0.5 * (1.0 - smoothstep(0.0, 0.03, -d));
    wet = max(wet, damp) * (1.0 - m);
    // (4) Surface waves.
    float tb = (uBarCount + uBarPhase) / 16.0;
    float kc = mix(0.25, 2.5, Ch);
    vec2 gS = vec2(0.0);
    float sn[5];
    for (int i = 0; i < 5; ++i) {
        float dir = radians(kFloodDir[i]);
        vec2 k = vec2(cos(dir), sin(dir)) / kFloodLam[i];
        float th = kTurn * (dot(p, k) - kFloodTurns[i] * tb) + kFloodOff[i];
        gS += kFloodW[i] * vec2(cos(dir), sin(dir)) * cos(th);
        sn[i] = sin(th);
    }
    gS *= kc;
    float Sn = (kFloodW[0] * sn[0] + kFloodW[1] * sn[1]) / (kFloodW[0] + kFloodW[1]);
    float nN = 0.0, nD = 0.0;
    for (int i = 2; i < 5; ++i) { nN += kFloodW[i] / kFloodLam[i] * sn[i]; nD += kFloodW[i] / kFloodLam[i]; }
    float nets = smoothstep(0.45, 0.95, nN / nD);
    // (5) Water colour.
    float thw = radians(200.0 + 360.0 * (Wa - 0.5));
    vec3 Wc = max(labToLinear(vec3(0.75, 0.12 * cos(thw), 0.12 * sin(thw))), vec3(0.0));
    vec3 Wn = Wc / max(maxChannel(Wc), 1e-3);
    vec3 al = 0.2 + 0.7 * (1.0 - Wn);
    vec3 deepC = 0.045 * Wn;
    vec3 skyC = vec3(0.50, 0.64, 0.80);
    // (6) Under the water.
    vec3 uw = vec3(0.0);
    if (m > 0.001) {
        vec2 off = gS * dd * 0.08;
        vec3 refr = 0.6 * mirrored(toUV(p + off)) + 0.4 * mirrored(toUV(p + 0.5 * off + 0.3 * vec2(-off.y, off.x)));
        float K = 0.8 + 13.2 * pow(Mk, 1.3);
        vec3 T = exp(-dd * K * al);
        uw = refr * T + deepC * (1.0 - T);
        float shallow = 1.0 - smoothstep(0.02, 0.15, d);
        uw *= 1.0 + 0.6 * sqrt(kc) * nets * shallow;
        vec3 refl = mirrored(toUV(p + vec2(0.0, 0.02 + 0.5 * dd) + 0.015 * gS));
        float fr = 0.04 + 0.12 * (1.0 - exp(-6.0 * dd));
        uw = mix(uw, refl * vec3(0.85, 0.92, 1.0), fr);
        uw += skyC * (0.010 + 0.022 * (0.5 + 0.5 * Sn));
        vec3 nrm = normalize(vec3(-0.35 * gS, 1.0));
        vec3 hv = normalize(vec3(-0.35, 0.45, 0.82) + vec3(0.0, 0.0, 1.0));
        uw += skyC * 0.12 * pow(max(dot(nrm, hv), 0.0), 200.0);
    }
    // (7) Foam.
    float Fo = uDetail - 0.5;
    float fw = 0.008 + 0.09 * pow(abs(2.0 * Fo), 1.3);
    vec2 qn = p + 0.01 * gS;
    float nz = 0.65 * softNoise(qn * 80.0, 11u) + 0.35 * softNoise(qn * 190.0, 12u);
    float r = clamp(d / fw, 0.0, 1.0);
    float thr = mix(0.38, 0.72, r);
    float lace = smoothstep(thr, thr + 0.08, nz) * smoothstep(0.0, 0.004, d) * (1.0 - smoothstep(0.85, 1.0, d / fw));
    float hw = 0.003 + 0.08 * fw;
    float edge = 1.0 - smoothstep(0.0, hw, abs(d - hw));
    float foamM = max(lace, 0.7 * edge);
    vec3 foamC = vec3(0.88, 0.92, 0.94) * mix(0.18, 0.9, smoothstep(0.0, 0.5, W));
    // (8) Wet land.
    vec3 lab = linearToLab(base);
    lab.x *= 1.0 - 0.28 * wet;
    lab.yz *= 1.0 + 0.4 * wet;
    vec3 land = max(labToLinear(lab), vec3(0.0)) + skyC * 0.012 * wet;
    // (9) Out.
    vec3 full = mix(land, uw, m);
    full = mix(full, foamC, 0.85 * foamM);
    return fadeIn(base, full, a);
}
