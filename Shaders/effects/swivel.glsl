// Swivel: the picture is a puzzle board of square tiles. On the beat some 2 by 2 blocks make a
// rigid quarter turn, clockwise or anticlockwise; the next move uses a grid shifted by one tile,
// so pieces travel across block borders and the scramble builds up. After a set number of moves
// the moves play back in reverse, and on the downbeat the picture lands whole. The live picture
// keeps playing inside every piece.
// The inputs are listed at the top of shaders/effects/common.glsl.
// Knob A tiles: uChoice.x, 3, 4, 6, 8, 12, 16 or 24 rows of tiles.
// Knob B busy: uKnob.y, a rare single block to every block on the board (blocks fade in and out).
// Knob C length: uChoice.z, 2, 4, 8, 16 or 32 moves before the solve (16 at every 2 beats), or a
// phrase: 8 bars of scramble and 8 of solve, landing on bar 0.
// Knob D steps: uChoice.w, a move every 2 beats or every beat.
// The fifth control, Tint: uDetail, lost pieces coloured by how lost they are.
// Knob 6 rim: uKnob2.x, no rim to a bold dark rim (9 px) on pieces away from home, a faint seam on the rest.
// 2 reads a pixel; the pull-back is up to 31 block lookups. Follows the bar.
// Thauma's own maths.

const float kSwSpread = 0.3, kSwDim = 0.15;
int gSwNx, gSwNy;

float swEase(float x) { return x * x * (3.0 - 2.0 * x); }
float swTq(int q) { int m = ((q % 4) + 4) % 4; return m == 0 ? 0.0 : (m == 2 ? 1.0 : 0.5); }
vec2 swDir(int q) {
    int m = ((q % 4) + 4) % 4;
    return m == 0 ? vec2(-0.7, 0.7) : m == 1 ? vec2(0.38, 0.92) : m == 2 ? vec2(0.9, -0.44) : vec2(-0.24, -0.97);
}

// Move j's block holding y: its centre, and whether it lies wholly on the board.
bool swBlock(int j, vec2 y, out vec2 c, out ivec2 B) {
    vec2 o = (j & 1) == 0 ? vec2(0.0) : vec2(1.0, 1.0);
    B = ivec2(floor((y - o) / 2.0));
    vec2 c0 = o + 2.0 * vec2(B);
    c = c0 + 1.0;
    return c0.x >= 0.0 && c0.y >= 0.0 && c0.x + 2.0 <= float(gSwNx) && c0.y + 2.0 <= float(gSwNy);
}
float swSel(int j, ivec2 B, float busy2) {
    float hb = cellRandom(ivec2(B.x + 97 * j, B.y), 0x5301u);
    return smoothstep(hb - 0.04, hb + 0.04, busy2);
}
float swWay(int j, ivec2 B) { return cellRandom(ivec2(B.x + 97 * j, B.y), 0x5302u) < 0.5 ? 1.0 : -1.0; }

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float a = uAmount;
    if (a <= 0.0) return base;
    vec2 p = toPlane(uv);
    float busy2 = uKnob.y * uKnob.y;
    // (1) The board, sized from the height.
    int rowsList[7] = int[7](3, 4, 6, 8, 12, 16, 24);
    gSwNy = rowsList[clamp(uChoice.x, 0, 6)];
    float Ny = float(gSwNy);
    gSwNx = 2 * int(ceil(uAspect * Ny / 2.0));
    float Nx = float(gSwNx);
    // (3) Timing, never re-dealt by tempo.
    float stepB = uChoice.w == 1 ? 1.0 : 2.0;
    int lc = clamp(uChoice.z, 0, 5);
    bool phrase = lc == 5;
    int L = phrase ? (stepB == 1.0 ? 32 : 16) : (1 << (lc + 1));
    if (stepB == 2.0) L = min(L, 16);
    float beats = 4.0 * (uBarCount + uBarPhase);
    float mv = beats / stepB;
    int k = int(floor(mv)) % (2 * L);
    float f = fract(mv);
    // The phrase's click-in settle as the picture lands on bar 0.
    vec2 settle = vec2(0.0);
    if (phrase) {
        float ts = beats * 0.25 * uBarSeconds;
        float s = clamp(ts / 0.2, 0.0, 1.0);
        settle = vec2(0.0, 2.0 / 1080.0 * sin(kHalfTurn * s) * (1.0 - s));
    }
    vec2 t = vec2((p.x + settle.x) * Ny + Nx / 2.0, (p.y + settle.y) * Ny + Ny / 2.0);
    // (4) The move in progress.
    bool solving = k >= L;
    int j = solving ? 2 * L - 1 - k : k;
    vec2 y = t;
    bool gap = false;
    float sig = 1.0, g = 0.0, dCur = 0.0, selCur = 0.0;
    vec2 c; ivec2 B;
    if (swBlock(j, y, c, B)) {
        selCur = swSel(j, B, busy2);
        if (selCur > 0.0) {
            float sb = kSwSpread * cellRandom(ivec2(B.x + 97 * j, B.y), 0x5303u);
            float fb = clamp((f - sb) / (1.0 - kSwSpread), 0.0, 1.0);
            g = solving ? 1.0 - swEase(fb) : swEase(fb);
            dCur = swWay(j, B);
            float al = dCur * g * selCur * 0.5 * kHalfTurn;
            sig = 1.0 / (abs(cos(al)) + abs(sin(al)));
            y = c + turn(t - c, -al) / sig;
            vec2 v = abs(y - c);
            gap = max(v.x, v.y) > 1.0;
        }
    }
    // (5) Pull back through the standing moves.
    int q = 0;
    for (int jj = 30; jj >= 0; --jj) {
        if (gap) break;
        if (jj >= j) continue;
        vec2 cc; ivec2 BB;
        if (!swBlock(jj, y, cc, BB)) continue;
        float sel = swSel(jj, BB, busy2);
        if (sel <= 0.0) continue;
        float d = swWay(jj, BB);
        vec2 v = y - cc;
        if (sel >= 1.0) {
            y = cc + (d > 0.0 ? vec2(v.y, -v.x) : vec2(-v.y, v.x));
            q += int(d);
        } else {
            float al = d * sel * 0.5 * kHalfTurn;
            float sg = 1.0 / (abs(cos(al)) + abs(sin(al)));
            y = cc + turn(v, -al) / sg;
            vec2 w = abs(y - cc);
            gap = max(w.x, w.y) > 1.0;
        }
    }
    // (6) The picture, or the bare corner a turning square leaves.
    if (gap) return fadeIn(base, base * (1.0 - kSwDim * (1.0 - 0.7 * busy2)), a);
    vec3 col = mirrored(toUV(vec2((y.x - Nx / 2.0) / Ny, (y.y - Ny / 2.0) / Ny)));
    // (7) How lost.
    int qa = q + int(dCur * step(0.999, selCur));
    float turnFar = mix(swTq(q), swTq(qa), g);
    float far_ = clamp(0.4 * turnFar + 0.3 * length(y - t), 0.0, 1.0);
    // (8) Rim on pieces away from home.
    if (uKnob2.x > 0.0) {
        vec2 fy = fract(y);
        float eT = min(min(fy.x, 1.0 - fy.x), min(fy.y, 1.0 - fy.y));
        float tilePx = float(textureSize(uPicture, 0).y) / Ny;
        float ePx = eT * sig * tilePx;
        float wr = (1.0 + 8.0 * uKnob2.x) * uPixelScale;
        float line = 1.0 - smoothstep(0.6 * wr, 1.6 * wr, ePx);
        // Every piece shows a faint seam; pieces away from home get the full rim.
        col *= 1.0 - 0.8 * uKnob2.x * line * clamp(0.3 + 4.0 * far_, 0.0, 1.0);
    }
    // (9) Tint by how lost.
    float s = uDetail * uDetail;
    if (s > 0.0 && far_ > 0.0) {
        vec3 lab = linearToLab(max(col, vec3(0.0)));
        vec2 dir = normalize(mix(swDir(q), swDir(qa), g) + 1e-4);
        lab.yz += s * far_ * 0.20 * dir;
        lab.x *= 1.0 - 0.12 * s * far_;
        col = labToLinear(lab);
    }
    return fadeIn(base, col, a);
}
