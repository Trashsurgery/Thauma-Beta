// Planets: the picture is sorted into overlapping sheets by brightness, from the shadows to the
// highlights. Each sheet swings round the middle on its own little orbit, at its own pace in a
// whole-number ratio to the others: highlights race, shadows crawl. The bright shapes travel,
// passing over darker sheets and uncovering them, with gaps where no sheet has arrived. On the
// downbeat of the cycle they all glide back into line and the true picture returns exactly.
// The inputs are listed at the top of shaders/effects/common.glsl.
// Knob A layers: uChoice.x, 2 to 6 sheets.
// Knob B swing: uKnob.y, a few degrees of slip to wide swings (held to 0.75 turns a second).
// Knob C ratios: uChoice.z, steps 1:2:3, golden 2:3:5, or rock (neighbours swing opposite ways).
// Knob D bars: uChoice.w, 1, 2, 4, 8 or 16 bars between line-ups (never under 1.6 s).
// The fifth control, Fill: uDetail, black space in the gaps to the unturned picture.
// Knob 6 orbit: uKnob2.x, sheets turn in place to orbits a fifth of the screen.
// Knob 7 parallax: uKnob2.y, flat to strong parallax (lights small and far, darks large and near).
// 2 reads a sheet, at most 13 a pixel. Follows the bar.
// Thauma's own maths.

float planetsRatio(int set, int K, int k) {
    if (set == 1) {
        // golden: 2,3 / 2,3,5 / 2,3,5,8 / 1,2,3,5,8 / 1,1,2,3,5,8
        if (K == 2) return k == 0 ? 2.0 : 3.0;
        if (K == 3) return k == 0 ? 2.0 : k == 1 ? 3.0 : 5.0;
        if (K == 4) return k == 0 ? 2.0 : k == 1 ? 3.0 : k == 2 ? 5.0 : 8.0;
        if (K == 5) return k == 0 ? 1.0 : k == 1 ? 2.0 : k == 2 ? 3.0 : k == 3 ? 5.0 : 8.0;
        return k <= 1 ? 1.0 : k == 2 ? 2.0 : k == 3 ? 3.0 : k == 4 ? 5.0 : 8.0;
    }
    return float(k + 1);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float a = uAmount;
    if (a <= 0.0) return base;
    // Amount is a straight mix of the full effect, so it fades in evenly (the self-check's fades-in).
    float fa = a;
    a = 1.0;
    vec2 p = toPlane(uv);
    vec2 size = vec2(textureSize(uPicture, 0));
    vec2 texel = 1.0 / size;
    // (1) Cycle.
    int ci = clamp(uChoice.w, 0, 4);
    float C = exp2(float(ci));
    float bar = max(uBarSeconds, 0.05);
    for (int i = 0; i < 4; ++i) if (C * bar < 1.6 && C < 16.0) C *= 2.0;
    float phi = (mod(uBarCount, C) + uBarPhase) / C;
    float Ts = C * bar;
    // (2) Kepler timing: lingers near the line-up, races half way.
    float T = phi - (0.3 / kHalfTurn) * sin(kTurn * phi);
    float env = sin(kHalfTurn * T) * sin(kHalfTurn * T);
    // (3) Sheets and ratios.
    int K = 2 + clamp(uChoice.x, 0, 4);
    int set = clamp(uChoice.z, 0, 2);
    bool rock = set == 2;
    float nTop = planetsRatio(set, K, K - 1);
    float n0 = planetsRatio(set, K, 0);
    // (4) Swing.
    float sw = uKnob.y * uKnob.y;
    float Art = min(mix(0.004, 0.35, sw), 0.75 * Ts / (1.6 * kHalfTurn * nTop));
    float Ark = min(mix(0.004, 0.3, sw), 0.75 * Ts / (kTurn * nTop * nTop));
    // (5) One sheet set; the amount drives the motion (its change grows faster than the motion).
    float g = a * a;
    float cov = 0.0, den = 0.0;
    vec3 num = vec3(0.0);
    for (int k = 0; k < 6; ++k) {
        if (k >= K) break;
        float nk = planetsRatio(set, K, k);
        float th = rock ? kTurn * Ark * nk * sin(kTurn * nk * phi) * ((k & 1) == 1 ? -1.0 : 1.0) * g
                        : kTurn * Art * nk * env * g;
        float rho = 0.2 * uKnob2.x * pow(n0 / nk, 2.0 / 3.0) * min(1.0, Ts / 4.0) * g;
        float psi = th + kTurn * float(k) / float(K);
        vec2 c = rho * env * vec2(cos(psi), 0.6 * sin(psi));
        float S = 1.0 + 0.3 * uKnob2.y * g * env * (2.0 * float(k) / float(K - 1) - 1.0);
        vec2 q = c + S * turn(p - c, -th);
        vec2 uvk = uv + (q - p) / vec2(uAspect, 1.0);
        vec2 ed = min(uvk, 1.0 - uvk) * size;
        float vis = clamp(min(ed.x, ed.y) + 0.5, 0.0, 1.0);
        if (vis <= 0.0) continue;
        vec3 col = texture(uPicture, uvk).rgb;
        vec3 aux = texture(uPicture, uvk + 1.5 * texel).rgb;
        float l = 0.5 * (pow(min(lum(col), 1.0), 1.0 / 3.0) + pow(min(lum(aux), 1.0), 1.0 / 3.0));
        float m = 1.0 - smoothstep(0.2, 0.8, abs(l * float(K - 1) - float(k)));
        float w = m * vis;
        float Pk = exp2(2.5 * float(k) / float(K - 1));
        cov += w;
        num += Pk * w * col;
        den += Pk * w;
    }
    vec3 fillCol = fadeIn(vec3(0.0), base, uDetail);
    vec3 outC = (den > 0.0 ? num / den : vec3(0.0)) * min(cov, 1.0) + fillCol * max(0.0, 1.0 - cov);
    return fadeIn(base, outC, fa);
}
