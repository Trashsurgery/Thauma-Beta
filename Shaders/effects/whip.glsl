// Whip: movement whips air into the picture. Wherever things have kept moving over the last few
// seconds it swells and turns pale and matte, with a grain of bubbles and lit ridges like stiff
// meringue. Where movement stops, the foam slumps and weeps down in wet runs, then fades back to
// the picture. Stirring is measured on the slow history, so the foam is soft and slow.
// The inputs are listed at the top of shaders/effects/common.glsl.
// Knob A stir: uKnob.x, anything that moves foams, to only the fastest movement.
// Knob B overrun: uKnob.y, a light creamy bloom to near-white stiff foam, swollen 22 px.
// Knob C bubbles: uKnob.z, 12 px bubbles to 60 px soapsuds.
// Knob D peaks: uKnob.w, soft mousse to stiff curling piped ridges.
// The fifth control, Weep: uDetail, foam holds its shape, to heavy dark runs and 50 px of slump.
// About 20 reads a pixel where foam stands, 11 where nothing moved.
// Thauma's own maths.

float whipYl(vec3 c) { return sqrt(max(lum(c), 0.0)); }
vec3 whipAt(vec2 q, float s) {
    return pastExact(uSlow, uSlowSlices, uSlowHead, uSlowFilled, uSlowRate, uSlowSince, clamp(q, 0.0, 1.0), s);
}
float whipPi(vec2 q) { return max(abs(whipYl(whipAt(q, 0.125)) - whipYl(whipAt(q, 3.125))) - 0.03, 0.0); }

// Voronoi bubbles of size s: distance to the nearest rim and the dome's slope.
vec3 whipCells(vec2 q, float s) {
    vec2 g = q / s;
    ivec2 id = ivec2(floor(g));
    float d1 = 9.0, d2 = 9.0;
    vec2 v1 = vec2(0.0);
    for (int j = -1; j <= 1; ++j) for (int i = -1; i <= 1; ++i) {
        ivec2 n = id + ivec2(i, j);
        vec2 c = vec2(n) + vec2(cellRandom(n, 0x5701u), cellRandom(n, 0x5702u));
        vec2 dv = g - c;
        float d = dot(dv, dv);
        if (d < d1) { d2 = d1; d1 = d; v1 = dv; } else if (d < d2) d2 = d;
    }
    return vec3(sqrt(d2) - sqrt(d1), v1);
}
float whipRidge(vec2 q) { return sin(kTurn * (3.0 * softNoise(q * 9.0, 0x5703u) + 0.8 * softNoise(q * 23.0, 0x5704u))); }

vec3 runEffect(vec2 uv) {
    vec3 live = texture(uPicture, uv).rgb;
    float a = uAmount;
    if (a <= 0.0 || uSlowFilled < 2) return live;
    vec2 p = toPlane(uv);
    // (1) The window: five moments over four seconds.
    float Y[5];
    vec3 c0 = vec3(0.0);
    for (int j = 0; j < 5; ++j) {
        vec3 c = whipAt(uv, 0.125 + float(j));
        if (j == 0) c0 = c;
        Y[j] = whipYl(c);
    }
    // (2) Recent energy.
    float d[4];
    for (int k = 0; k < 4; ++k) d[k] = max(abs(Y[k] - Y[k + 1]) - 0.03, 0.0);
    float E = (0.85 * d[0] + 1.0 * d[1] + 0.9 * d[2] + 0.7 * d[3]) / 3.45;
    float Er = 0.5 * (d[0] + d[1]), El = 0.5 * (d[2] + d[3]);
    // (3) Stir.
    float e0 = mix(0.004, 0.08, uKnob.x * uKnob.x);
    float gE = smoothstep(e0, 2.0 * e0, E);
    if (gE <= 0.0) return live;
    float g = mix(3.0, 24.0, uKnob.y);
    float phi0 = (1.0 - exp(-g * (E - e0))) * gE;
    // (4) Collapse and sag.
    float W = uDetail;
    float cl = smoothstep(0.0, 0.06, El - Er);
    float phi = phi0 * (1.0 - 0.6 * W * cl);
    float ag = El / (Er + El + 0.002);
    float run = smoothstep(0.45, 0.8, softNoise(vec2(80.0 * p.x, 2.5 * p.y), 0x5705u));
    vec2 dw = vec2(0.0, 0.05 * W * phi0 * (0.4 + 0.6 * run) * (0.3 + 0.7 * cl));
    // (5) Foam slope.
    float P0 = max(abs(Y[0] - Y[4]) - 0.03, 0.0);
    vec2 grad = vec2(whipPi(toUV(p + vec2(0.012, 0.0))) - P0, whipPi(toUV(p + vec2(0.0, 0.012))) - P0);
    vec2 sf = length(grad) > 1e-5 ? normalize(grad) : vec2(0.0);
    // (6) Swell.
    vec2 ds = (0.004 + 0.016 * uKnob.y) * phi * sf;
    vec3 Cs = mirrored(toUV(p + ds + dw));
    // (7) Pale and matte, toward the soft local mean.
    vec3 lab = linearToLab(max(Cs, vec3(0.0)));
    vec3 mean = linearToLab(max(c0, vec3(0.0)));
    lab.x = mix(lab.x, mean.x, 0.5 * phi);
    lab.yz = mix(lab.yz, mean.yz, 0.3 * phi);
    lab.x += 0.45 * phi * (1.0 - lab.x);
    lab.yz *= 1.0 - 0.7 * phi;
    // (8) Bubbles, older foam with bigger ones.
    float s1 = mix(0.011, 0.056, pow(uKnob.z, 1.3));
    vec3 b1 = whipCells(p, s1), b2 = whipCells(p, 2.2 * s1);
    float rim = mix(1.0 - smoothstep(0.0, 0.08, b1.x), 1.0 - smoothstep(0.0, 0.08, b2.x), ag);
    vec2 dome = mix(b1.yz, b2.yz, ag);
    lab.x += 0.06 * phi * rim + 0.075 * phi * clamp(dot(dome, normalize(vec2(-1.0, 1.0))) * 2.0, -1.0, 1.0);
    // (9) Peaks: curling ridges lit from the upper left.
    const float eR = 0.002;
    float r0 = whipRidge(p + 0.3 * phi * sf);
    vec2 rg = vec2(whipRidge(p + vec2(eR, 0.0) + 0.3 * phi * sf) - r0, whipRidge(p + vec2(0.0, eR) + 0.3 * phi * sf) - r0) / eR;
    float shade = clamp(dot(rg, normalize(vec2(-1.0, 1.0))) * 0.02, -1.0, 1.0);
    lab.x += mix(0.05, 0.35, uKnob.w) * phi * shade;
    // (10) Weep runs: darker and richer.
    float wet = W * phi0 * run * (0.3 + 0.7 * cl);
    lab.x *= 1.0 - 0.4 * wet;
    lab.yz *= 1.0 + 0.6 * wet;
    // (11) Out.
    return fadeIn(live, labToLinear(lab), a);
}
