// Damask: the picture is woven into silk of one colour. Its light and dark are shown not as light
// and dark but as which way the threads lie: two, three or four directions, one per lightness
// level. A light slowly swings round the cloth: across the light parts' floats the picture reads
// positive, across both sets equally it melts into blank cloth, then it returns as its own
// negative, then positive again. Like a damask tablecloth turned under a lamp.
// The inputs are listed at the top of shaders/effects/common.glsl.
// Knob A threads: uKnob.x, fine 3.5 px silk to 28 px coarse cloth.
// Knob B swing: uKnob.y, runs the clock uPhase that swings the light (on the bar: 16, 4 or 1
// bars a full turn); zero rests showing the picture positive.
// Knob C flatten: uKnob.z, the picture with a woven sheen, to pure cloth in one dye.
// Knob D classes: uChoice.w, 2, 3 or 4 thread directions.
// The fifth control, Shot: uDetail, plain silk at the middle; either side warp and weft dyed
// apart one way or the other round the colour wheel.
// Knob 6 sync: uChoice2.x, free, or the light's turn locked to the bars.
// Knob 7 float: uKnob2.y, tight two-thread twill to long glossy eight-thread floats.
// Knob 8 dye: uKnob2.z, the cloth's dye most of the way round the colour wheel (gold at the
// start); below half flatten the threads carry a little of it.
// 5 reads a pixel: the cell's lightness is the live picture and the picture 0.08 s back.
// Thauma's own maths.

const float kDamaskMid = 0.60;

// How much the light favours class k's floats, -1/(N-1) .. 1, for the light at phi.
float damaskD(int k, int N, float phi) {
    float sum = 0.0, qk = 0.0;
    for (int j = 0; j < 4; ++j) {
        if (j >= N) break;
        float thj = float(j) * kHalfTurn / float(N);
        float s = cos(phi - thj);
        float q = pow(s * s, float(N));
        sum += q;
        if (j == k) qk = q;
    }
    float w = qk / max(sum, 1e-4);
    return (w - 1.0 / float(N)) * float(N) / float(N - 1);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float a = uAmount;
    if (a <= 0.0) return base;
    vec3 lab = linearToLab(base);
    // (2) Thread cells.
    vec2 p = toPlane(uv);
    float wpx = 3.5 * pow(8.0, uKnob.x);
    float w = wpx / 1080.0;
    vec2 pc = (floor(p / w) + 0.5) * w;
    // (3) The cell's lightness, steadied in time.
    vec2 o1 = 0.25 * w * vec2(1.0, 1.0), o2 = 0.25 * w * vec2(1.0, -1.0);
    float l = lum(texture(uPicture, toUV(pc + o1)).rgb) + lum(texture(uPicture, toUV(pc - o1)).rgb);
    if (uFastFilled >= 2) {
        int ago = clamp(int(round(0.08 * uFastRate)), 1, max(uFastFilled - 1, 1));
        l += lum(historySlice(uFast, uFastSlices, uFastHead, clamp(toUV(pc + o2), 0.0, 1.0), ago))
           + lum(historySlice(uFast, uFastSlices, uFastHead, clamp(toUV(pc - o2), 0.0, 1.0), ago));
    } else {
        l += lum(texture(uPicture, toUV(pc + o2)).rgb) + lum(texture(uPicture, toUV(pc - o2)).rgb);
    }
    float Lc = pow(max(l / 4.0, 0.0), 1.0 / 3.0);
    // (4) Soft classes.
    int N = 2 + clamp(uChoice.w, 0, 2);
    float x = clamp((Lc - 0.2) / 0.7, 0.0, 1.0) * float(N);
    float bw = mix(0.15, 0.35, uKnob.x);
    float xs = 0.0;
    for (int j = 1; j < 4; ++j) if (j < N) xs += smoothstep(float(j) - bw, float(j) + bw, x);
    int k0 = int(floor(xs));
    int k1 = min(k0 + 1, N - 1);
    float t = xs - float(k0);
    // (6) The light.
    float thTop = float(N - 1) * kHalfTurn / float(N);
    float phi = thTop + kHalfTurn * uPhase;
    float swing = uKnob.y;
    if (uChoice2.x == 1) {
        float K = swing <= 1.0 / 3.0 ? 16.0 : swing <= 2.0 / 3.0 ? 4.0 : 1.0;
        phi = thTop + kHalfTurn * fract((uBarCount + uBarPhase) / K + 0.5);  // the picture positive mid-cycle, so the downbeat lands on the turn
    }
    float rest = smoothstep(0.0, 0.06, swing);
    // (5, 7, 8) Each of the two classes the cell sits between.
    float f = uKnob.z;
    // Flatten pulls the lightness toward the cloth's middle; low on the knob the darks stay dark
    // (no grey wash), the cloth's own sheen shows on them instead.
    float Lb = lab.x + f * f * (kDamaskMid - lab.x);
    float dh = kTurn * 0.85 * uKnob2.z;  // most of the way round the wheel, so the knob's ends differ
    vec2 kDye = 0.08 * vec2(cos(dh), sin(dh));
    vec2 ab = mix(1.5 * lab.yz, kDye, smoothstep(0.5, 1.0, f));  // the silk's own colours richer
    float sh = 2.0 * (uDetail - 0.5);
    vec2 dir = length(ab) > 0.02 ? normalize(ab) : vec2(0.30, 0.95);
    float Lf = 2.0 * pow(4.0, uKnob2.y);
    float Ew = 0.1 * 4.0 / Lf;
    float texMean = (2.0 / kHalfTurn) * (1.0 - Ew);
    float gain = 0.8 + 0.2 * f, rib = 0.10 + 0.15 * f;
    vec2 g = p / w;
    vec3 labs[2];
    for (int side = 0; side < 2; ++side) {
        int k = side == 0 ? k0 : k1;
        float thk = float(k) * kHalfTurn / float(N);
        vec2 dd = vec2(cos(thk), sin(thk)), nn = vec2(-sin(thk), cos(thk));
        float al = dot(g, dd), cc = dot(g, nn);
        float r = floor(cc), u = cc - r;
        float R = mix(2.0 / kHalfTurn, sin(kHalfTurn * u), smoothstep(2.5, 5.0, wpx));
        float s = fract(al / Lf + 0.4 * r);
        float E = smoothstep(0.0, Ew, s) * (1.0 - smoothstep(1.0 - Ew, 1.0, s));
        float tex = R * E;
        float D = mix(damaskD(k, N, thTop), damaskD(k, N, phi), rest);
        float v = sin(thk) * sin(thk);
        float h = sh * 0.6 * kHalfTurn * (2.0 * v - 1.0);
        vec2 abS = ab + 0.05 * abs(sh) * dir;
        vec2 abK = mix(turn(abS, -h), turn(abS, h), clamp(0.5 + 0.5 * D, 0.0, 1.0));
        // The floats the light favours shine like silk.
        float Fk = max(0.0, 1.0 + gain * D * tex + rib * (tex - texMean)) + 0.5 * max(D, 0.0) * tex * tex;
        abK += kDye * 1.4 * clamp(tex, 0.0, 1.0) * (1.0 - smoothstep(0.5, 1.0, f));  // the threads carry the dye where the picture still shows
        // Dark cloth still catches the lamp on the floats it favours, so the weave shows on black.
        labs[side] = vec3(max(Lb, 0.2 * max(D, 0.0) * tex), abK) * pow(Fk, 1.0 / 3.0);
    }
    vec3 full = min(max(labToLinear(mix(labs[0], labs[1], t)), vec3(0.0)), vec3(7.5));
    return fadeIn(base, full, a);
}
