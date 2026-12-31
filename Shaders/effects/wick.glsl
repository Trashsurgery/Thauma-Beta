// Wick: the picture is ink on filter paper with its bottom edge standing in water. A damp line
// creeps up the frame, fast at first and slowing as it climbs. Below it every colour comes apart
// into the inks it is made of, each carried its own share of the way, so the longer a place has
// been wet the further its inks have run: dark edges grow coloured fringes, a black shape fans
// into a ladder of bands, a bright spot leaves comet tails. Above the line the picture is dry and
// untouched. The wet paper takes the colour of the first ink. When the climb is done the paper dries back from the top and the next climb starts.
// The inputs are listed at the top of shaders/effects/common.glsl.
// Knob A climb: uChoice.x, 1, 2, 4 or 8 bars a climb (never under 1.5 s), or held all wet.
// Knob B spread: uKnob.y, a fine fringe on dark edges to a full ladder of colour bands.
// Knob C tailing: uKnob.z, crisp bands to streaks reaching back to where each ink began.
// Knob D order: uChoice.w, Yellow first, Cyan first, Magenta first, or Black splits.
// The fifth control, Ragged: uDetail, a smooth line of water to tongues running ahead.
// Knob 6 from: uChoice2.x, climbs from the bottom, runs in from the left, or a ring from the middle.
// Inks add in density and the light through is exp of minus the total, so nothing is brighter
// than the paper. 16 reads a pixel below the front (21 in Black splits), 1 above it. Follows the bar.
// Thauma's own maths.

float wickRatio(int order, int g) {
    if (order == 0) return g == 0 ? 0.3 : g == 1 ? 0.6 : 1.0;
    if (order == 1) return g == 0 ? 1.0 : g == 1 ? 0.55 : 0.25;
    if (order == 2) return g == 0 ? 0.3 : g == 1 ? 1.0 : 0.6;
    return g == 0 ? 0.18 : g == 1 ? 0.3 : g == 2 ? 0.6 : 1.0;
}
vec3 wickTake(int order, int g, vec3 D) {
    if (order < 3) return g == 0 ? vec3(D.r, 0.0, 0.0) : g == 1 ? vec3(0.0, D.g, 0.0) : vec3(0.0, 0.0, D.b);
    float k = min(D.r, min(D.g, D.b));
    if (g == 0) return D - vec3(k);
    if (g == 1) return k * vec3(0.8, 0.2, 0.0);
    if (g == 2) return k * vec3(0.2, 0.6, 0.1);
    return k * vec3(0.0, 0.2, 0.9);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float a = uAmount;
    if (a <= 0.0) return base;
    vec2 p = toPlane(uv);
    // (1) The cycle, or held.
    int climb = clamp(uChoice.x, 0, 4);
    float h, dl;
    if (climb == 4) {
        h = 1.1; dl = 1.15;
    } else {
        float nb = exp2(float(climb));
        for (int i = 0; i < 4; ++i) if (nb * uBarSeconds < 1.5 && nb < 16.0) nb *= 2.0;
        float s = mod(uBarCount + uBarPhase, nb) / nb;
        float T = nb * max(uBarSeconds, 0.05);
        float tau = s * T;
        float Td = clamp(0.2 * T, 0.6, 2.0), Tc = max(T - Td, 1e-3);
        float u = clamp(tau / Tc, 0.0, 1.0);
        h = 1.1 * (sqrt(u + 0.09) - 0.3) / (sqrt(1.09) - 0.3);
        dl = mix(1.15, -0.05, smoothstep(0.0, 1.0, clamp((tau - Tc) / Td, 0.0, 1.0)));
    }
    // (2) Where the water comes from.
    int from = clamp(uChoice2.x, 0, 2);
    float rMax = 0.5 * sqrt(uAspect * uAspect + 1.0);
    float y, xs;
    vec2 dir = vec2(0.0, 1.0), side = vec2(1.0, 0.0), nq;
    if (from == 0) { y = uv.y; xs = p.x; nq = vec2(xs, 0.0); }
    else if (from == 1) { y = uv.x; xs = p.y; side = vec2(0.0, 1.0); dir = vec2(1.0, 0.0); nq = vec2(xs, 0.0); }
    else {
        float rl = length(p);
        dir = rl > 1e-5 ? p / rl : vec2(1.0, 0.0);
        side = vec2(-dir.y, dir.x);
        y = rl / rMax; xs = dot(dir, vec2(5.0, 3.0)); nq = dir * 5.0;
    }
    // (3) Ragged front.
    float f = 0.65 * softNoise(14.0 * nq + vec2(0.0, 3.7), 0x5749u) + 0.35 * softNoise(4.0 * nq + vec2(0.0, 8.1), 0x574Au) - 0.5;
    float fa = 0.35 * uDetail * uDetail;
    float hx = h + fa * f * smoothstep(0.0, 0.08, h);
    float w = hx - y;
    if (w <= 0.0) return base;
    float dryS = smoothstep(dl - 0.03, dl + 0.03, y);
    if (dryS >= 1.0) return base;
    // (4) The inks.
    float spread = uKnob.y;
    float Rk = 0.85 * pow(spread, 1.2) * (0.4 + 0.6 * a);
    float Lcap = mix(0.06, 1.2, spread * spread);
    int order = clamp(uChoice.w, 0, 3);
    int groups = order == 3 ? 4 : 3;
    float tl = 0.9 * uKnob.z;
    vec3 A = vec3(0.0);
    for (int g = 0; g < 4; ++g) {
        if (g >= groups) break;
        float R = min(Rk * wickRatio(order, g), 0.85);
        // (5) Where this ink came from.
        float y0 = y >= hx - (1.0 - R) * Lcap ? (y - R * hx) / (1.0 - R) : y - R * Lcap;
        y0 = max(y0, 0.0);
        // (6) Tails.
        vec3 sum = vec3(0.0);
        for (int j = 0; j < 5; ++j) {
            float yj = y0 + (float(j) / 4.0) * tl * (y - y0);
            float wj = 1.0 - 0.1875 * float(j);
            float jit = (softNoise(vec2(xs * 40.0, yj * 10.0), 23u) - 0.5) * 0.12 * (y - yj);
            vec2 q = from == 0 ? vec2(p.x, yj - 0.5) : from == 1 ? vec2((yj - 0.5) * uAspect, p.y) : dir * yj * rMax;
            q += side * jit;
            vec3 c = texture(uPicture, clamp(toUV(q), 0.0, 1.0)).rgb;
            vec3 D = -log(clamp(c, vec3(0.018), vec3(1.0)));
            sum += wj * wickTake(order, g, D);
        }
        A += sum / 3.125;
    }
    // (7) Wet paper and tide line: they only darken. The wet paper takes the first ink's own colour
    // (yellow, cyan, magenta, or a blue-black), deeper the longer it has been wet.
    vec3 tintD = order == 0 ? vec3(0.05, 0.15, 0.7) : order == 1 ? vec3(0.7, 0.15, 0.05)
               : order == 2 ? vec3(0.1, 0.65, 0.1) : vec3(0.6, 0.45, 0.1);
    A += tintD * 0.6 * smoothstep(0.0, 0.25, w);
    vec3 wetC = exp(-A);
    wetC *= mix(1.0, 0.95, smoothstep(0.0, 0.02, w));
    float px = 1.0 / (1080.0 * max(uPixelScale, 1e-3));
    float tide = 0.02 * (1.0 - smoothstep(0.0, 0.03, w)) + 0.03 * exp(-(w / (1.5 * px)) * (w / (1.5 * px)));
    wetC *= 1.0 - tide * (0.5 + 0.5 * a);
    // Tint rather than lift: where the run inks would make a dark place paler, most of that paling
    // is taken back, and the inks' colour is made richer, so blacks stay deep and gain colour.
    // The wet paper keeps the picture's own light (a shade darker, never paler) and takes the run
    // inks' colour, made richer: coloured runs, never a grey-brown haze.
    vec3 wl = linearToLab(max(wetC, vec3(0.0)));
    float Lb = linearToLab(max(base, vec3(0.0))).x;
    wl.x = min(0.9 * Lb + 0.1 * wl.x, Lb);
    wl.yz *= 1.6;
    wetC = max(labToLinear(wl), vec3(0.0));
    vec3 full = mix(wetC, base, dryS);
    return fadeIn(base, full, a);
}
