// Rival: two versions of the picture share the frame, the picture itself and a second eye's view
// of it (upside down, slid half a frame across, turned a quarter, or some seconds late, or both).
// Hidden territories each hold one or the other, with sharp curved borders between them, and every
// few seconds a front sweeps out from a hidden point across a territory and hands it to the other
// picture, stopping where it meets its neighbours. Nothing is ever blended: every pixel is one
// picture or the other.
// The inputs are listed at the top of shaders/effects/common.glsl.
// Knob A size: uKnob.x, a busy jigsaw of territories to a few huge regions.
// Knob B pace: uKnob.y, runs the clock uPhase: how often territories change hands.
// Knob C lag: uKnob.z, the second picture live, to 8 seconds late.
// Knob D other: uChoice.w, the second picture late only, upside down, slid half a frame, or
// turned a quarter.
// The fifth control, Front: uDetail, silent fronts to a wide pale band riding each front with the
// losing picture's outlines showing through.
// Knobs 6 to 9 (15 Nov 2026, docs/design/new-effects.md), each resting at 0 where the picture is
// the one drawn before them:
// rivals: uKnob2.x, more sides join the war: up to the middle a growing share of territories is
// fought over three ways (the mirrored-sideways picture joins), past it four ways (a close-up of
// the picture, slowly turning, joins too). Each territory hands itself on round its own sides.
// colours: uKnob2.y, each side washed in its own team colour, keeping its light; at the top every
// side is one colour.
// team hue: uKnob2.z, turns the twins' own colours round the whole wheel (the picture keeps its
// true colours), and the team colours with them (two sides sit opposite, four a quarter apart).
// The clash glow wears them too.
// clash: uKnob2.w, the battle lines burn: a glowing seam in both teams' colours wherever two sides
// meet, sparks running along it, and fronts that push in ragged fingers instead of smooth arcs.
// 4 reads a pixel, 8 inside a passing front's sheen, more when late (each late read is two), one
// more for each new side showing at the pixel.
// Thauma's own maths.

float gRivalLag;
float gRivalQm;    // how much a twin is matched to the picture's light (low Amount only)
vec3 gRivalC;      // the picture at this pixel, for that match
float gRivalTeam;  // the colours knob

vec2 rivalFold(vec2 u) { return 1.0 - abs(1.0 - mod(u, 2.0)); }

// Where the second picture is read for the point q, in picture coordinates.
vec2 rivalPlace(vec2 q) {
    int other = clamp(uChoice.w, 0, 3);
    if (other == 1) return vec2(q.x, 1.0 - q.y);
    if (other == 2) return rivalFold(q + vec2(0.5, 0.0));
    if (other == 3) { vec2 pp = toPlane(q); return rivalFold(toUV(vec2(pp.y, -pp.x))); }
    return q;
}
vec3 rivalPartner(vec2 q) {
    vec2 at = clamp(rivalPlace(q), 0.0, 1.0);
    if (gRivalLag <= 0.0) return texture(uPicture, at).rgb;
    return pastAny(at, gRivalLag);
}

// The two new sides, always live: 2 the picture mirrored sideways, 3 a close-up of it at twice the
// size, turning once each turn of the map's clock (whole turns, so the clock's wrap is unseen).
vec3 rivalNewSide(int side, vec2 q) {
    if (side == 2) return texture(uPicture, vec2(1.0 - q.x, q.y)).rgb;
    vec2 at = rivalFold(toUV(turn(0.5 * toPlane(q), kTurn * uPhase)));
    return texture(uPicture, at).rgb;
}
// A side's own picture at q, unmatched (0 the picture, 1 the twin, 2 and 3 the new sides).
vec3 rivalSideRaw(int side, vec2 q) {
    if (side == 0) return texture(uPicture, q).rgb;
    if (side == 1) return rivalPartner(q);
    return rivalNewSide(side, q);
}
// A twin's light pulled towards the picture's at low Amount, as the second picture always was.
vec3 rivalMatch(vec3 R) {
    if (gRivalQm <= 0.0) return R;
    float k = clamp((dot(gRivalC, kLuma) + 0.02) / (dot(R, kLuma) + 0.02), 0.25, 4.0);
    return mix(R, min(R * k, vec3(max(maxChannel(gRivalC), maxChannel(R)))), gRivalQm);
}
// A side's team colour on the wheel: side 0 at the team hue, 1 opposite, 2 and 3 a quarter off.
float rivalTeamAngle(int side) {
    return kTurn * (uKnob2.z + 0.08 + 0.5 * float(side & 1) + 0.25 * float(side >> 1));
}
vec3 rivalTeamLight(int side) {
    float h = rivalTeamAngle(side);
    return labToLinear(vec3(0.78, 0.17 * cos(h), 0.17 * sin(h)));
}
// The team hue knob turns each twin's own colours (the picture's side keeps its true colours: side
// 1 one way, 2 the other, 3 three times as far as 1), then the colours knob washes the side in its
// team colour, its lightness kept. One trip into and out of OkLab for both.
vec3 rivalTeam(vec3 col, int side) {
    float hue = uKnob2.z;
    float turnBy = (hue > 0.0 && side != 0) ? kTurn * hue * (side == 2 ? -1.0 : float(side)) : 0.0;
    if (gRivalTeam <= 0.0) return turnHue(col, turnBy);
    vec3 lab = linearToLab(col);
    if (turnBy != 0.0) lab.yz = turn(lab.yz, turnBy);
    float h = rivalTeamAngle(side);
    float ch = mix(0.12, 0.2, gRivalTeam) * smoothstep(0.02, 0.35, lab.x);
    lab.yz = mix(lab.yz, ch * vec2(cos(h), sin(h)), smoothstep(0.0, 1.0, gRivalTeam));
    return labToLinear(lab);
}
vec4 rivalOneHot(int side) { return vec4(equal(ivec4(side), ivec4(0, 1, 2, 3))); }
// Which of n sides holds a territory after its switch k, in a cycle of M switches a clock turn (M is
// even). Two sides: k's parity, as always. More: counted inside the cycle, so the clock's wrap (k
// jumps by M) hands nothing over; k may be below 0 (the pace knob runs the map back).
int rivalSideOf(int k, int M, int n) {
    if (n == 2) return k & 1;
    int kk = k - M * int(floor(float(k) / float(M)));
    return kk - n * (kk / n);
}

// One seed's schedule: the count of its latest switch, how long ago (in turns) it started, and
// the switches in one turn of the clock.
void rivalSchedule(ivec2 n, float t, out int kNow, out float e, out int switches) {
    float hm = cellRandom(n, 0x7204u), hp = cellRandom(n, 0x7205u);
    int M = 12 + 2 * int(floor(hm * 4.999));
    float sg = 1.0 / float(M);
    float x = t / sg - hp;
    int k0 = int(floor(x));
    int kStar = k0 - 1;
    float jStar = 0.0;
    for (int dk = 1; dk >= -1; --dk) {
        int k = k0 + dk;
        int kk = ((k % M) + M) % M;
        float J = 0.15 * (2.0 * cellRandom(ivec2(n.x * 31 + kk, n.y), 0x7209u) - 1.0);
        if (x >= float(k) + J) { kStar = k; jStar = J; break; }
    }
    e = (x - float(kStar) - jStar) * sg;
    kNow = kStar;
    switches = M;
}
// How many sides fight over a seed's territory: two, or three or four as the rivals knob rises.
int rivalSides(ivec2 n) {
    float v = uKnob2.x;
    if (v <= 0.0) return 2;
    float hz = cellRandom(n, 0x720Au);
    return 2 + (hz < min(2.0 * v, 1.0) ? 1 : 0) + (hz < max(2.0 * v - 1.0, 0.0) ? 1 : 0);
}

vec3 runEffect(vec2 uv) {
    vec3 c = texture(uPicture, uv).rgb;
    float a = uAmount;
    if (a <= 0.0) return c;
    float t = uPhase;
    float px = 1.0 / float(textureSize(uPicture, 0).y);
    int other = clamp(uChoice.w, 0, 3);
    // (1) The second picture.
    float lag = 8.0 * uKnob.z * uKnob.z;
    gRivalLag = other == 0 ? max(lag, 0.2) : lag;
    vec3 R = rivalPartner(uv);
    vec3 Rp = R;
    gRivalC = c;
    gRivalQm = 0.6 * (1.0 - smoothstep(0.2, 0.6, a));
    gRivalTeam = uKnob2.y;
    if (other != 0) {
        float qm = gRivalQm;
        float k = clamp((dot(c, kLuma) + 0.02) / (dot(R, kLuma) + 0.02), 0.25, 4.0);
        Rp = mix(R, min(R * k, vec3(max(maxChannel(c), maxChannel(R)))), qm);
    }
    // (2) Seeds.
    float s = mix(0.06, 0.5, uKnob.x);
    vec2 pc = toPlane(uv) / s;
    vec2 pw = pc + 0.12 * vec2(sin(kTurn * (0.37 * pc.y + 0.21)), sin(kTurn * (0.41 * pc.x + 0.67)));
    ivec2 id = ivec2(floor(pw));
    float D1 = 1e9, D2 = 1e9;
    ivec2 n1 = id, n2 = id;
    uint saltH = mixBits(0x7201u + 0x6c8e9cf5u);
    for (int j = -1; j <= 1; ++j) for (int i = -1; i <= 1; ++i) {
        ivec2 n = id + ivec2(i, j);
        // One hash a seed, its bytes for the five numbers a seed needs (for speed).
        uint h1 = mixBits(uint(n.x) + mixBits(uint(n.y) + saltH)), h2 = mixBits(h1 ^ 0x9e3779b9u);
        vec4 hb = vec4(uvec4(h1, h1 >> 8, h1 >> 16, h1 >> 24) & 255u) / 255.0;
        float hx = hb.x, hy = hb.y, hw = hb.z, hd = hb.w, hr = float(h2 & 255u) / 255.0;
        float m = (hr < 0.5 ? -1.0 : 1.0) * (hd < 0.5 ? 1.0 : 2.0);
        vec2 dr = 0.1 * vec2(cos(kTurn * (m * t + hd)), sin(kTurn * (m * t + hd)));
        vec2 xn = vec2(n) + 0.5 + 0.2 * (vec2(hx, hy) * 2.0 - 1.0) + dr;
        // (3) Owner by plain distance.
        float d0 = length(pw - xn) / mix(0.9, 1.1, hw);
        if (d0 < D1) { D2 = D1; n2 = n1; D1 = d0; n1 = n; }
        else if (d0 < D2) { D2 = d0; n2 = n; }
    }
    // (4, 5) Each territory's schedule and its front.
    float hf = max(1.5 * px, 0.015 * s);
    float e1, e2;
    int k1, k2, M1, M2;
    rivalSchedule(n1, t, k1, e1, M1);
    rivalSchedule(n2, t, k2, e2, M2);
    int N1 = rivalSides(n1), N2 = rivalSides(n2);
    int sN1 = rivalSideOf(k1, M1, N1), sB1 = rivalSideOf(k1 - 1, M1, N1);
    int sN2 = rivalSideOf(k2, M2, N2), sB2 = rivalSideOf(k2 - 1, M2, N2);
    float pN1 = float(sN1), pB1 = float(sB1), pN2 = float(sN2), pB2 = float(sB2);
    float uf1 = e1 / 0.012, uf2 = e2 / 0.012;
    // Clash: fronts push in ragged fingers (nothing added at 0), grown out of the seed as the front
    // starts so no patch flips at once. The noise moves round a circle, once a clock turn, so the
    // clock's wrap is unseen.
    float clash = uKnob2.w, rag1 = 0.0, rag2 = 0.0;
    if (clash > 0.0) {
        float rag = clash * 0.6 * (softNoise(4.0 * pw + vec2(cos(kTurn * t), sin(kTurn * t)), 0x720Bu) - 0.5);
        rag1 = rag * smoothstep(0.0, 0.3, uf1);
        rag2 = rag * smoothstep(0.0, 0.3, uf2);
    }
    float g1 = (uf1 - min(D1, 2.0) + rag1) * s, g2 = (uf2 - min(D2, 2.0) + rag2) * s;
    float f1 = smoothstep(-hf, hf, g1), f2 = smoothstep(-hf, hf, g2);
    // (6) Borders.
    float gb = 0.5 * (D2 - D1) * s;
    float ow = 0.5 + 0.5 * smoothstep(0.0, 1.5 * px, gb);
    // Each side's share of the pixel. Two sides each (the rivals knob at 0): the old sums, exactly.
    vec4 wS;
    if (N1 == 2 && N2 == 2) {
        float wv1 = mix(pB1, pN1, f1);
        float wv2 = mix(pB2, pN2, f2);
        float W1 = mix(wv2, wv1, ow);
        wS = vec4(1.0 - W1, W1, 0.0, 0.0);
    } else {
        wS = ow * ((1.0 - f1) * rivalOneHot(sB1) + f1 * rivalOneHot(sN1)) +
             (1.0 - ow) * ((1.0 - f2) * rivalOneHot(sB2) + f2 * rivalOneHot(sN2));
    }
    vec3 o;
    if (gRivalTeam <= 0.0 && uKnob2.z <= 0.0 && wS.z <= 0.0 && wS.w <= 0.0) o = mix(c, Rp, wS.y);
    else {
        // Only the sides that show here are read and coloured.
        o = vec3(0.0);
        if (wS.x > 0.0) o += wS.x * rivalTeam(c, 0);
        if (wS.y > 0.0) o += wS.y * rivalTeam(Rp, 1);
        if (wS.z > 0.0) o += wS.z * rivalTeam(rivalMatch(rivalNewSide(2, uv)), 2);
        if (wS.w > 0.0) o += wS.w * rivalTeam(rivalMatch(rivalNewSide(3, uv)), 3);
    }
    // (7) Front sheen.
    float Fr = uDetail;
    float gc = uf1 - min(D1, 2.0) + rag1;
    float bl = mix(0.12, 0.4, Fr);
    if (Fr > 0.0 && gc >= 0.0 && gc < bl) {
        float sh = exp(-gc / (0.45 * bl)) * (1.0 - smoothstep(0.8 * bl, bl, gc)) * f1 * ow;
        vec3 loseRaw = sB1 == 0 ? c : sB1 == 1 ? Rp : rivalMatch(rivalNewSide(sB1, uv));
        vec3 lose = rivalTeam(loseRaw, sB1);
        vec2 ox = vec2(1.5 * px / uAspect, 0.0), oy = vec2(0.0, 1.5 * px);
        vec3 lx = rivalSideRaw(sB1, uv + ox);
        vec3 ly = rivalSideRaw(sB1, uv + oy);
        float L0 = dot(loseRaw, kLuma);
        float ed = clamp(5.0 * (abs(dot(lx, kLuma) - L0) + abs(dot(ly, kLuma) - L0)), 0.0, 1.0);
        o = mix(o, lose, 0.5 * Fr * sh * ed);
        o = o + 0.25 * Fr * sh * (1.0 - min(o, vec3(1.0)));
    }
    // (8) Clash: the battle lines burn. A seam glows where two territories of different sides meet,
    // and along each front still sweeping, each side in its own team's colour with a paler core;
    // sparks run along it. The glow only lifts towards white (a screen), never past it.
    if (clash > 0.0) {
        int sd1 = f1 > 0.5 ? sN1 : sB1, sd2 = f2 > 0.5 ? sN2 : sB2;
        float wl = mix(1.5, 5.0, clash) * px;
        float seam = sd1 != sd2 ? exp(-max(gb, 0.0) / wl) : 0.0;
        float fr = (sB1 != sN1 && uf1 - rag1 < 2.2) ? exp(-abs(g1) / wl) * ow : 0.0;
        float line = max(seam, fr);
        if (line > 0.004) {
            // Each side of the line burns in its own team's colour, so a seam is two-toned.
            vec3 glow = mix(rivalTeamLight(sd1), vec3(1.0), 0.2 * line * line);
            // Sparks: small glints carried round by the map's clock (eight whole circles a turn).
            float sp = softNoise(28.0 * pw + 2.0 * vec2(cos(8.0 * kTurn * t), sin(8.0 * kTurn * t)), 0x720Cu);
            float spark = smoothstep(0.72, 0.95, sp) * line;
            float k = clamp(clash * (0.75 * line + 1.2 * spark), 0.0, 1.0);
            o = o + k * glow * (1.0 - min(o, vec3(1.0)));
        }
    }
    return fadeIn(c, o, a);
}
