// Toll: the picture is cut into tiles and each tile is judged. With the start setting the judge
// is colour: tiles close to the chosen colour stay put, the rest drop into a dark pit, shrinking
// and turning as they fall, then climb back one by one. Or the judge is movement near the tile, or
// a ring from a point on the bar. Tiles can also fly up off the ground instead, leaving bare dark
// patches with their shadows on them.
// The inputs are listed at the top of shaders/effects/common.glsl.
// Knob A colour: uKnob.x, the spared colour, round nine tenths of the wheel from red to rose.
// Knob B mercy: uKnob.y, only near matches stay, to nearly every tile spared (with the movement
// judge: the slightest change startles, to only big movement).
// Knob C tile: uChoice.z, a twelfth of the height to slabs a third of the height.
// Knob D fall: uKnob.w, a slight dip to far into the pit (a small hop to two tiles high, up).
// The fifth control, Spin: uDetail, no turn to about one full turn.
// Knob 6 judge: uChoice2.x, colour, movement, or a ring from a point on the bar.
// Knob 7 way: uChoice2.y, down into the pit or up off the ground.
// A round is two bars (four while a bar is under 1 s), each tile staggered; a tile never goes
// below a quarter of its light. About 11 reads a pixel down, more up. Follows the bar.
// The movement judge remembers (15 Nov 2026, Athron's test notes: "spastic"): it used to judge each
// tile afresh every frame, so tiles snapped in and out with every flicker. Now each tile keeps its
// own fright in the kept picture (docs/design/effect-keep.md): movement over the last quarter
// second startles it, it falls in about a third of a second, stays down while the fright lasts
// (about a second after the movement stops) and climbs back over about a second, each tile at its
// own pace so they come back one by one. The leak: with no movement the fright runs out and the
// tile climbs home; with another judge the keep holds nothing.
// Thauma's own maths.

float gTollTs, gTollRound, gTollPhase;

float tollH(ivec2 c, uint k) { return cellRandom(c, 0x544F4Cu + k); }

// The judge's verdict on tile c: 0 spared, 1 condemned. taps: 4 for the tile's own, 1 for a neighbour.
float tollJudge(ivec2 c, int judge, float since, int taps) {
    vec2 ctr = (vec2(c) + 0.5) * gTollTs;
    float mercy = uKnob.y;
    if (judge == 2) return 1.0;  // the ring judges by timing (tollProgress)
    vec3 nowC = vec3(0.0), thenC = vec3(0.0), oldC = vec3(0.0);
    for (int k = 0; k < 4; ++k) {
        if (k >= taps) break;
        vec2 off = taps == 1 ? vec2(0.0) : (vec2(k & 1, k >> 1) - 0.5) * 0.5 * gTollTs;
        vec2 tuv = clamp(toUV(ctr + off), 0.0, 1.0);
        if (judge == 0) {
            nowC += pastAny(tuv, since); thenC += pastAny(tuv, since + 0.5);
        } else {
            nowC += pastAny(tuv, 0.0); thenC += pastAny(tuv, 0.5); oldC += pastAny(tuv, 2.5);
        }
    }
    float n = float(min(taps, 4));
    if (judge == 0) {
        vec3 lab = linearToLab(max(0.5 * (nowC + thenC) / n, vec3(0.0)));
        float hue = 0.9 * kTurn * uKnob.x;  // nine tenths of the wheel, so the knob's two ends differ
        vec2 want = 0.12 * vec2(cos(hue), sin(hue));
        float chroma = length(lab.yz);
        float dist = length(vec3(0.5 * (lab.x - 0.65), lab.yz - want)) / 0.25;
        return smoothstep(mercy - 0.08, mercy + 0.08, dist) * mix(0.4, 1.0, clamp(chroma / 0.1, 0.0, 1.0));
    }
    vec3 a = linearToLab(max(0.5 * (nowC + thenC) / n, vec3(0.0))), b = linearToLab(max(oldC / n, vec3(0.0)));
    float t0 = mix(0.25, 0.04, mercy);
    return smoothstep(t0, 1.5 * t0, length(a - b));
}

// The tile size (knob C), in screen heights.
float tollTileSize() {
    int ti = clamp(uChoice.z, 0, 4);
    return ti == 0 ? 0.083 : ti == 1 ? 0.11 : ti == 2 ? 0.15 : ti == 3 ? 0.21 : 0.3;
}

// The movement judge's kept picture: r the tile's fright (1 just startled, running out to 0), g how
// far it has fallen (0 at rest, 1 fully down). Every texel of a tile holds the same two numbers.
vec4 keepStart(vec2 uv) { return vec4(0.0); }

vec4 keepStep(vec2 uv) {
    if (uChoice2.x != 1) return vec4(0.0);  // only the movement judge keeps anything
    float Ts = tollTileSize();
    ivec2 c = ivec2(floor(toPlane(uv) / Ts));
    vec2 ctr = (vec2(c) + 0.5) * Ts;
    // Movement: the tile's four quarters now against a quarter of a second ago, both from the fast
    // ring so a still picture reads as still, fine detail or not.
    float back = 0.25 * uFastRate;
    float at = clamp(back, 0.0, float(max(uFastFilled - 1, 0)));
    int i = int(floor(at));
    float f = at - float(i);
    float move = 0.0;
    for (int k = 0; k < 4; ++k) {
        vec2 off = (vec2(k & 1, k >> 1) - 0.5) * 0.5 * Ts;
        vec2 tuv = clamp(toUV(ctr + off), 0.0, 1.0);
        vec3 nowC = historySlice(uFast, uFastSlices, uFastHead, tuv, 0);
        vec3 thenC = mix(historySlice(uFast, uFastSlices, uFastHead, tuv, i), historySlice(uFast, uFastSlices, uFastHead, tuv, i + 1), f);
        move = max(move, length(linearToLab(max(nowC, vec3(0.0))) - linearToLab(max(thenC, vec3(0.0)))));
    }
    float t0 = 0.6 * mix(0.25, 0.04, uKnob.y);
    float startle = smoothstep(t0, 1.5 * t0, move);
    vec2 k = texture(uKeep, uv).rg;
    float h = tollH(c, 5u);
    float dt = uKeepDt;
    // The fright: topped up by movement, running out over a second or so (each tile its own).
    float fright = max(k.r - dt / mix(0.9, 1.6, h), startle);
    // The fall follows the fright: down quickly while frightened, back up slowly once it is spent.
    float want = smoothstep(0.0, 0.35, fright);
    float rate = want > k.g ? mix(5.0, 8.0, h) : mix(1.6, 2.6, tollH(c, 6u));
    float fall = k.g + (want - k.g) * (1.0 - exp(-rate * dt));
    return vec4(clamp(fright, 0.0, 1.0), clamp(fall, 0.0, 1.0), 0.0, 0.0);
}

// How far down the movement judge has frightened tile c (its kept fall, at the tile's middle).
float tollFright(ivec2 c) {
    return texture(uKeep, clamp(toUV((vec2(c) + 0.5) * gTollTs), 0.0, 1.0)).g;
}

// How far through its fall tile c is (0 rest, 1 fully gone), and the seconds since its fall began.
float tollProgress(ivec2 c, int judge, out float since) {
    float d = 0.25 * tollH(c, 3u);
    if (judge == 2) {
        vec2 o = (vec2(tollH(ivec2(int(uBarCount / gTollRound), 0), 1u), tollH(ivec2(int(uBarCount / gTollRound), 0), 2u)) - 0.5) * vec2(uAspect, 1.0) * 0.8;
        float reach = length(vec2(0.5 * uAspect, 0.5)) + length(o);
        d = 0.3 * length((vec2(c) + 0.5) * gTollTs - o) / reach;
    }
    float len = 0.2;
    since = max(gTollPhase - d, 0.0) * gTollRound * max(uBarSeconds, 0.05);
    float down = smoothstep(d, d + len, gTollPhase), up = smoothstep(0.5 + d, 0.5 + d + len, gTollPhase);
    return down * (1.0 - up);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float a = uAmount;
    if (a <= 0.0) return base;
    vec2 p = toPlane(uv);
    gTollTs = tollTileSize();
    float Ts = gTollTs;
    float bs = max(uBarSeconds, 0.05);
    gTollRound = bs < 1.0 ? 4.0 : 2.0;
    gTollPhase = mod(uBarCount + uBarPhase, gTollRound) / gTollRound;
    int judge = clamp(uChoice2.x, 0, 2);
    float fall = uKnob.w, spin = uDetail;
    ivec2 c = ivec2(floor(p / Ts));
    vec2 ctr = (vec2(c) + 0.5) * Ts;
    vec2 loc = p - ctr;
    float gap = 1.0 - 0.3 * (1.0 - smoothstep(0.0, 1.5 / 1080.0, 0.5 * Ts - max(abs(loc.x), abs(loc.y))));
    vec3 full;
    if (uChoice2.y == 0) {
        // Down into the pit.
        float since;
        float pr = tollProgress(c, judge, since);
        float fail = judge == 1 ? 0.0 : pr > 0.0 ? (judge == 2 ? 1.0 : tollJudge(c, judge, since, 4)) : 0.0;
        if (judge == 1) { fail = tollFright(c); pr = 1.0; }
        float g = pr * fail;
        if (g <= 1e-3) return fadeIn(base, base * gap, a);
        float k = 1.0 - 0.9 * g * fall;
        float slide = g * g * fall * 0.5 * Ts;
        vec2 src = turn(loc + vec2(0.0, slide), -g * spin * kTurn) / max(k, 0.05);
        vec3 pit = 0.2 * texture(uPicture, clamp(toUV(ctr + loc * 2.0), 0.0, 1.0)).rgb * 0.5 + vec3(0.004, 0.004, 0.006);
        if (max(abs(src.x), abs(src.y)) < 0.5 * Ts) {
            vec3 tile = texture(uPicture, clamp(toUV(ctr + src), 0.0, 1.0)).rgb;
            float lit = max((1.0 - g) * (1.0 - g), 0.25);
            full = tile * lit;
        } else {
            full = pit;
        }
        full *= gap;
    } else {
        // Up off the ground: this cell and the two below may cover this pixel.
        float F = mix(0.25, 2.0, fall);
        full = base * gap;
        float best = -1.0;
        for (int j = 0; j < 3; ++j) {
            ivec2 cj = c - ivec2(0, j);
            float since;
            float pr = tollProgress(cj, judge, since);
            float fail = judge == 2 ? 1.0 : (pr > 0.0 && judge == 0 ? tollJudge(cj, judge, since, 1) : 0.0);
            if (judge == 1) { fail = tollFright(cj); pr = 1.0; }
            float g = pr * fail;
            if (g <= 1e-3) continue;
            float lift = F * pow(g, 1.5) * Ts;
            vec2 cc = (vec2(cj) + 0.5) * Ts;
            if (j == 0) {
                // The bare patch and the tile's soft shadow on it.
                float sh = 1.0 - smoothstep(0.3 * Ts, 0.55 * Ts, max(abs(loc.x - 0.1 * lift), abs(loc.y + 0.1 * lift)));
                full = base * gap * (1.0 - 0.5 * g * mix(0.6, 1.0, sh));
            }
            vec2 src = turn(p - (cc + vec2(0.0, lift)), -radians(3.0) * spin * g) / (1.0 - 0.12 * g);
            float edge = max(abs(src.x), abs(src.y));
            if (edge < 0.5 * Ts && lift > best) {
                best = lift;
                vec3 tile = texture(uPicture, clamp(toUV(cc + src), 0.0, 1.0)).rgb;
                full = tile * (1.0 - 0.35 * smoothstep(0.42 * Ts, 0.5 * Ts, edge));
            }
        }
    }
    return fadeIn(base, full, a);
}
