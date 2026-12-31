// Rampart: every so often a shimmering C-shaped crescent of zigzag teeth, like the walls of a
// star-shaped fort seen from above, is born near the middle and spreads slowly outward until it
// has crossed the whole frame. The band bends the picture like heat haze, splits its colours and
// drifts through a slow rainbow tint; inside the C the picture is blanked and filled with long
// streaks of whatever the rim is passing over. Then it fades, and the next one is born.
// The inputs are listed at the top of shaders/effects/common.glsl.
// Knob A pace: uKnob.x, runs the clock uPhase: one aura every 53 s at the start, every 10 s at
// the top (on the bar: 16, 8 or 4 bars a life).
// Knob B width: uKnob.y, a thin shimmer to a wide ribbon of light.
// Knob C teeth: uKnob.z, 8 big teeth to 56 fine serrations.
// Knob D fill: uKnob.w, a shallow dimmed strip behind the band to 85% of the inside in streaks.
// The fifth control, Side: uDetail, which way the C opens, all the way round a circle.
// Knob 6 sync: uChoice2.x, free, or born on the first beat of the phrase.
// Knob 7 born: uKnob2.y, born dead centre (a near-ring) to far to one side (a sweeping wave).
// Knob 8 arc, knob 9 hue (set B, 15 Nov 2026): below.
// The rim's colour for the streaks is read soft (six reads over 0.08 screen heights), so a
// striped picture under the rim cannot flash the patch. 11 reads a pixel at most.
// Thauma's own maths.

vec3 rampartRead(vec2 p) { return mirrored(toUV(p)); }

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float a = uAmount;
    if (a <= 0.0) return base;
    vec2 p = toPlane(uv);
    float pace = uKnob.x, width = uKnob.y, teeth = uKnob.z, fill = uKnob.w;
    // (1) Side and birth point.
    // A whole circle (1.1, set B ranges; most of one before, look format 19 moves an older look's place).
    float phis = kTurn * uDetail;
    vec2 e = vec2(cos(phis), sin(phis));
    vec2 F = mix(0.0, 0.35, uKnob2.y) * e;
    vec2 d = p - F;
    float r = max(length(d), 1e-4);
    vec2 ur = d / r, ut = vec2(-ur.y, ur.x);
    float th = atan(dot(d, vec2(-e.y, e.x)), dot(d, e));
    // (2) Life.
    float s, Tl;
    if (uChoice2.x == 1) {
        float P = pace < 0.34 ? 16.0 : pace < 0.67 ? 8.0 : 4.0;
        for (int i = 0; i < 2; ++i) if (P * uBarSeconds < 10.0 && P < 16.0) P *= 2.0;
        s = fract((mod(uBarCount, P) + uBarPhase + floor(0.55 * P)) / P);  // part-grown at the start, born on a bar
        Tl = P * max(uBarSeconds, 0.05);
        if (pace <= 0.0) s = 0.55;  // pace at nothing holds the aura still, on the bar as well
    } else {
        s = fract(uPhase + 0.55);
        Tl = 1.0 / max(0.075 * extendedReach(pace, 4.0 / 3.0), 1e-4);
    }
    float env = smoothstep(0.0, 0.05, s) * (1.0 - smoothstep(0.9, 1.0, s));
    if (env <= 0.0) return base;
    // (3) Radius.
    float beta = 0.25, Lg = 1.7112;
    float R0 = 0.28 * exp(Lg * s) - 0.25;
    float kr = 1.0 + (length(F) - 0.12) / 1.18;
    float R = kr * R0;
    // (4) Band width, capped so a band takes at least half a second to pass a point.
    float gmin = max(0.025, 0.855 / Tl);
    float gw = mix(gmin, 0.17, width);
    float w = gw * kr * (beta + R0);
    // (5) The C.
    float Hc = radians(100.0 + 60.0 * s);
    // Knob 8 arc (set B, 15 Nov 2026): to the right the C closes round to a whole ring (its ends meet
    // past the back, beyond the soft fade), to the left it shortens to a short arc of about 50
    // degrees. As before in the middle.
    float arc = (uKnob2.z - 0.5) * 2.0;
    if (arc > 0.0) Hc = mix(Hc, kHalfTurn + 0.65, arc);
    else if (arc < 0.0) Hc = mix(Hc, radians(25.0), -arc);
    float am = 1.0 - smoothstep(Hc - 0.6, Hc, abs(th));
    float wl = w * mix(0.35, 1.0, am);
    float Ew = am * env;
    // (6) Teeth.
    float N = mix(8.0, 56.0, teeth);
    float t = th * N / kTurn;
    float ct = cos(kTurn * t);
    float z = asin(0.96 * ct) / 1.2870;
    float hh = kHalfTurn * R / N;
    float A = max(mix(0.6, 0.9, teeth) * wl, 0.35 * hh);
    float rc = R + A * z;
    // (7) Band frame.
    float q = (r - rc) / (0.5 * wl);
    float bw = abs(q) < 1.0 ? (1.0 - q * q) * (1.0 - q * q) : 0.0;
    float cov = 1.0 - smoothstep(0.7, 1.0, abs(q));
    vec3 bandCol = base;
    if (cov > 0.0 && Ew > 0.0) {
        // (8) Refraction and fringe.
        float dzdt = -kTurn * 0.96 * sin(kTurn * t) / (1.2870 * sqrt(max(1.0 - 0.9216 * ct * ct, 1e-4)));
        float drc = A * dzdt * N / kTurn;
        vec2 nn = normalize(ur - (drc / r) * ut);
        float o = 0.5 * wl * cos(kHalfTurn * q / 2.0) * bw * Ew;
        float f = 0.3 * wl * bw * Ew;
        vec3 refr = vec3(rampartRead(p + (o + f) * nn).r, rampartRead(p + o * nn).g, rampartRead(p + (o - f) * nn).b);
        // (9) Light, dark and tint in OkLab.
        float ws = mix(0.4, 1.0, width);
        vec3 lab = linearToLab(refr);
        lab.x = max(lab.x + 0.25 * ws * sin(kHalfTurn * q / 2.0) * bw * Ew, 0.0);
        float hue = fract(1.5 * th / kTurn + 0.2 * q + 0.4 * s);
        float cc = 0.09 * mix(0.3, 1.0, width) * bw * Ew;
        vec2 tint = cc * vec2(cos(kTurn * hue), sin(kTurn * hue));
        // Knob 9 hue (set B): the slow rainbow gives way to one colour, a little stronger, coming in
        // over a fifth of the knob either way: the warm half of the wheel to the left (cyan, green,
        // yellow to red at the end), the cool half to the right (cyan, blue, violet to red). As
        // before in the middle.
        float one = (uKnob2.w - 0.5) * 2.0;
        if (one != 0.0) {
            float h = 0.5 + 0.5 * one;
            tint = mix(tint, 1.4 * cc * vec2(cos(kTurn * h), sin(kTurn * h)), smoothstep(0.0, 0.4, abs(one)));
        }
        lab.yz += tint;
        bandCol = max(labToLinear(lab), vec3(0.0));
    }
    // (10) The blind patch inside the C, filled with soft streaks of the rim.
    vec3 under = base;
    float rin = rc - 0.5 * wl;
    float Dp = R * mix(0.15, 0.85, fill);
    float pw = Ew * smoothstep(rin - Dp, rin - 0.5 * Dp, r) * (1.0 - smoothstep(rc - 0.1 * wl, rc + 0.1 * wl, r));
    if (pw > 0.0) {
        vec3 streak = vec3(0.0);
        if (fill > 0.0) {
            float dth = 0.01 + 0.05 * clamp((rin - r) / max(R, 0.05), 0.0, 1.0);
            float rr = max(rin, 0.0);
            for (int k = -1; k <= 1; k += 2) {
                float ang = th + float(k) * dth;
                vec2 dir = cos(ang) * e + sin(ang) * vec2(-e.y, e.x);
                for (int m = 0; m < 3; ++m) streak += rampartRead(F + max(rr - 0.04 * float(m), 0.0) * dir) / 6.0;
            }
        }
        vec3 patchCol = mix(base * 0.75, streak, fill);
        under = mix(base, patchCol, pw);
    }
    // (11) Compose.
    vec3 full = mix(under, bandCol, Ew > 0.0 ? cov : 0.0);
    return fadeIn(base, full, a);
}
