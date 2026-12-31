// Vantage (reworked 15 Nov 2026, Athron's test note "try something else"): the picture is cut into
// strips that fold along their creases into a shape (a box, a three-sided prism, a zigzag folding
// screen, or a drum lying on its side), which turns in space and opens flat again on the downbeat,
// back to the plain picture. The picture stays printed on the strips the whole time, so the shape
// is always made of it; the backs of the strips show the picture faintly through, as paper does.
// Behind the shape is a soft, dim field of the picture's own colours.
// The inputs are listed at the top of shaders/effects/common.glsl.
// Knob A fold (saved as "stray"): uKnob.x, flat to fully closed at the far point of the cycle.
// Knob B open (saved as "return"): uKnob.y, how flat the downbeat opens it; at the top exactly flat.
// Knob C every: uChoice.z, opens every 1, 2 or 4 bars (never under 1.5 s, or 2 s a turn).
// Knob D shape (saved as "room"): uChoice.w, box (4 upright strips), prism (3), screen (6 strips
// folded back and forth), drum (6 strips across, folded into a drum that rolls toward you).
// The fifth control, Tilt: uDetail, the shape leans back (see its top) or forward (its bottom);
// the middle stands it upright with a gentle nod.
// Knob 6 shade: uKnob2.x, plain strips, to each side lit differently with dark creases.
// Knob 7 glide: uKnob2.y, snaps open for an instant on the downbeat, to staying open most of the
// cycle.
// Knob 8 turn: uChoice2.z, sways, one whole turn, or two whole turns each cycle. Whole turns, so
// it always faces you again when it opens; never faster than three quarters of a turn a second
// (the sway, at most about half a turn a second).
// Knob 9 apart: uKnob2.w, the strips drift apart and shrink into floating cards.
// Ray against each strip (at most 6), the nearest two kept so edges blend smoothly. 4 picture
// reads a strip where it is squeezed (at most 8), 9 for the background. Follows the bar.
// Thauma's own maths.

const float kVantF = 1.2;

// x turned about the x axis (y toward z) and about the y axis (z toward x).
vec3 vantTurnX(vec3 v, float a) { float c = cos(a), s = sin(a); return vec3(v.x, c * v.y - s * v.z, s * v.y + c * v.z); }
vec3 vantTurnY(vec3 v, float a) { float c = cos(a), s = sin(a); return vec3(c * v.x + s * v.z, v.y, -s * v.x + c * v.z); }

// The picture at p, read as 4 taps along `step` when one screen pixel covers `spread` texels.
vec3 vantRead(vec2 p, vec2 step, float spread) {
    if (spread < 1.5) return mirrored(p);
    vec3 c = vec3(0.0);
    for (int i = 0; i < 4; ++i) c += mirrored(p + step * spread * ((float(i) + 0.5) / 4.0 - 0.5)) / 4.0;
    return c;
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float a = uAmount;
    if (a <= 0.0) return base;
    float A = uAspect;
    int shape = clamp(uChoice.w, 0, 3);
    bool roll = shape == 3;
    bool zig = shape == 2;
    int N = shape == 0 ? 4 : (shape == 1 ? 3 : 6);
    float L = roll ? 1.0 : A;  // the length the creases cut across
    float V = roll ? A : 1.0;  // the length along a crease
    float w = L / float(N);
    int turns = clamp(uChoice2.z, 0, 2);

    // (1) The cycle: home on the downbeat, every 1, 2 or 4 bars, long enough for its turns.
    float tb = uBarCount + uBarPhase;
    float Nb = exp2(float(clamp(uChoice.z, 0, 2)));
    float least = max(1.5, 2.0 * float(turns));
    for (int i = 0; i < 4; ++i) if (Nb * uBarSeconds < least && Nb < 16.0) Nb *= 2.0;
    float T = Nb * max(uBarSeconds, 1e-3);
    float bp = mod(tb, Nb) / Nb;
    float kp = 1.5 * pow(4.0, 1.0 - 2.0 * uKnob2.y);
    float home = pow(max(0.5 + 0.5 * cos(kTurn * bp), 0.0), kp);  // 1 on the downbeat
    float away = 1.0 - home;
    float closeK = 1.0 - uKnob.y * home;                // 0 only when it lies exactly flat
    float fold = uKnob.x * closeK;
    float apart = uKnob2.w * closeK;
    // The turn happens while it is away from home: over the stretch where home is under a half,
    // widened so the turning never passes three quarters of a turn a second.
    float b0 = acos(clamp(2.0 * pow(0.5, 1.0 / kp) - 1.0, -1.0, 1.0)) / kTurn;
    float span = clamp(max(1.0 - 2.0 * b0, 2.0 * float(max(turns, 1)) / T), 0.05, 1.0);
    float e = smoothstep(0.5 - 0.5 * span, 0.5 + 0.5 * span, bp);
    float spin = turns == 0 ? 0.7 * sin(kTurn * e) : kTurn * float(turns) * e;
    float tilt = ((uDetail - 0.5) * 1.8 + 0.18 * sin(kTurn * e)) * min(1.0, 2.0 * away);

    // (2) The strips: each one's start (across, depth) and angle, chained from the first, then
    // moved so the shape turns about its middle.
    float phi = zig ? 1.6 * fold : fold * kTurn / float(N);
    float mid = 0.5 * float(N - 1);
    float closed = zig ? 0.0 : smoothstep(0.95, 1.0, fold);  // the first and last strips meet
    vec2 hs[6];
    float al[6];
    vec2 p = vec2(0.0), sum = vec2(0.0);
    for (int k = 0; k < 6; ++k) {
        if (k >= N) break;
        float ang = zig ? phi * ((k % 2 == 0) ? 0.5 : -0.5) : phi * (float(k) - mid);
        vec2 dir = vec2(cos(ang), sin(ang));
        al[k] = ang;
        hs[k] = p;
        sum += p + 0.5 * w * dir;
        p += w * dir;
    }
    vec2 pivot = sum / float(N);

    // (3) The eye: the flat picture sits exactly on the screen; folded, the shape moves back.
    float far = 1.0 + 0.35 * uKnob.x * closeK + 0.25 * apart;
    vec2 s = vec2((uv.x - 0.5) * A, uv.y - 0.5);
    vec3 dW = normalize(vec3(s, kVantF));
    vec3 oW = vec3(0.0, 0.0, -kVantF * far);
    vec3 lW = normalize(vec3(-0.75, 0.55, -0.7));
    if (roll) { dW = dW.yxz; oW = oW.yxz; lW = lW.yxz; }
    vec3 o = vantTurnY(vantTurnX(oW, -tilt), -spin);
    vec3 d = vantTurnY(vantTurnX(dW, -tilt), -spin);
    vec3 lt = vantTurnY(vantTurnX(lW, -tilt), -spin);
    float H = float(textureSize(uPicture, 0).y);
    float pixK = 1.0 / (kVantF * H);

    // (4) The nearest two strips the ray meets.
    float t1 = 1e9, t2 = 1e9;
    vec4 h1 = vec4(0.0), h2 = vec4(0.0);  // across, along, edge cover, strip (+10 seen from behind)
    vec2 g1 = vec2(0.0), g2 = vec2(0.0);  // the strip's squeeze, and its light
    float gap = 0.12 * w * apart;
    for (int k = 0; k < 6; ++k) {
        if (k >= N) break;
        vec2 c = hs[k] + 0.5 * w * vec2(cos(al[k]), sin(al[k])) - pivot;
        float cl = length(c);
        vec2 off = cl > 1e-3 ? c / cl * (0.3 * apart) : vec2(0.0);
        vec3 P0 = vec3(hs[k].x - pivot.x + off.x, 0.09 * apart * ((k % 2 == 0) ? 1.0 : -1.0), hs[k].y - pivot.y + off.y);
        vec3 Tn = vec3(cos(al[k]), 0.0, sin(al[k]));
        vec3 Nn = vec3(-Tn.z, 0.0, Tn.x);  // points away from the eye when the strip lies flat
        float dn = dot(d, Nn);
        if (abs(dn) < 1e-5) continue;
        float t = dot(P0 - o, Nn) / dn;
        if (t <= 0.0) continue;
        vec3 X = o + t * d - P0;
        float u = dot(X, Tn), v = X.y;
        // A crease joined to the next strip reaches a pixel past it, so the seam never shows; an
        // outer edge, or a crease pulled apart, is blended over a pixel.
        // One screen pixel on the strip: across it (slanted by the strip's turn) and along it. Lying
        // flat both are exactly one pixel of the picture. The box's last crease joins as it closes.
        float zt = t * pixK * dW.z;
        float pxl = zt * dW.z / max(abs(dn), 0.12 * dW.z);
        float join = max(pxl - gap, 0.0);
        float eu = min(u - gap + (k > 0 ? join : join * closed), w - gap - u + (k < N - 1 ? join : join * closed));
        float ev = min(v + 0.5 * V - gap, 0.5 * V - gap - v);
        float cov = clamp(min(eu / pxl, ev / zt) + 0.5, 0.0, 1.0);
        if (cov <= 0.0) continue;
        bool front = dn > 0.0;
        vec4 hit = vec4(float(k) * w + u, v + 0.5 * V, cov, float(k) + (front ? 0.0 : 10.0));
        vec2 gl = vec2(pxl * H, max(dot(front ? -Nn : Nn, lt), 0.0));
        if (t < t1) { t2 = t1; h2 = h1; g2 = g1; t1 = t; h1 = hit; g1 = gl; }
        else if (t < t2) { t2 = t; h2 = hit; g2 = gl; }
    }

    // (5) The background: a soft, dim field of the picture's own colours.
    vec2 cell = clamp(uv * 3.0 - 0.5, 0.0, 2.0);
    ivec2 ci = ivec2(min(floor(cell), vec2(1.0)));
    vec2 cf = cell - vec2(ci);
    vec3 q00 = texture(uPicture, (vec2(ci) + 0.5) / 3.0).rgb;
    vec3 q10 = texture(uPicture, (vec2(ci) + vec2(1.5, 0.5)) / 3.0).rgb;
    vec3 q01 = texture(uPicture, (vec2(ci) + vec2(0.5, 1.5)) / 3.0).rgb;
    vec3 q11 = texture(uPicture, (vec2(ci) + 1.5) / 3.0).rgb;
    vec3 bg = mix(mix(q00, q10, cf.x), mix(q01, q11, cf.x), cf.y);
    vec3 avg = vec3(0.0);
    for (int j = 0; j < 3; ++j) for (int i = 0; i < 3; ++i)
        avg += texture(uPicture, vec2((float(i) + 0.5) / 3.0, (float(j) + 0.5) / 3.0)).rgb / 9.0;
    bg = 0.3 * mix(avg, bg, 0.6) * (1.0 - 0.35 * dot(s, s));

    // (6) Each strip's colour: the picture printed on it, lit by its side, creased at its hinges.
    float sh = uKnob2.x * closeK;
    vec3 col = bg;
    for (int n = 0; n < 2; ++n) {
        vec4 hit = n == 0 ? h2 : h1;  // the farther first, the nearer laid over it
        vec2 gl = n == 0 ? g2 : g1;
        if ((n == 0 ? t2 : t1) > 1e8) continue;
        bool back = hit.w >= 10.0;
        int k = int(hit.w - (back ? 10.0 : 0.0) + 0.5);
        vec2 pic = roll ? vec2(hit.y / V, hit.x / L) : vec2(hit.x / L, hit.y / V);
        vec2 stepU = roll ? vec2(0.0, 1.0 / H) : vec2(1.0 / (A * H), 0.0);
        vec3 c = vantRead(pic, stepU, gl.x);
        if (back) c = mix(c, vec3(lum(c)), 0.4) * 0.6;
        float u = hit.x - float(k) * w;
        // Lit from the upper left: sides facing it brighten, the rest fall into shade, and each side
        // darkens a little toward its creases, as folded card does.
        c *= mix(1.0, (0.2 + 1.1 * gl.y) * (1.0 - min(1.0, 3.0 * fold) * 0.3 * (1.0 - sin(kHalfTurn * clamp(u / w, 0.0, 1.0)))), sh);
        float pix = max(gl.x, 1.0) / H;
        float toHinge = min(k > 0 || closed > 0.5 ? u : 1e3, k < N - 1 || closed > 0.5 ? w - u : 1e3);
        float crease = 1.0 - smoothstep(0.0, 2.5 * pix, toHinge);
        c *= 1.0 - sh * min(1.0, 3.0 * fold) * (0.55 * crease + (back ? 0.35 * exp(-toHinge / (0.15 * w)) : 0.0));
        col = mix(col, c, hit.z);
    }
    return fadeIn(base, col, a);
}
