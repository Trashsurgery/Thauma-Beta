// Gulp: rings of squeezing travel through the picture like a throat swallowing. Each ring
// pinches the picture to a narrow waist, the picture's own edge colour stretched out as the
// tube walls, with fat magnified lumps between. With carry up the picture is really moved on in
// gulps: it waits, lurches forward as a ring passes, and waits again.
// The inputs are listed at the top of shaders/effects/common.glsl.
// Knob A squeeze: uKnob.x, a faint ripple to a waist 12% high.
// Knob B carry: uChoice.y, how far each ring carries the picture on: none, a quarter, a half,
// three quarters of a spacing.
// Knob C spacing: uKnob.z, 13 tight ribs in two screens to one swallow a screen long; the count
// is whole so the rings lock to the two-screen mirror and the clock's wrap never shows.
// Knob D pace: uKnob.w, runs the clock uPhase.
// The fifth control, Ring: uDetail, broad soft waists to thin tied cords (curved so the middle
// is the written ring, power 3).
// Knob 6 way: uChoice2.x, the swallow runs down, up, left to right or right to left.
// Knob 7 midline: uKnob2.y, where across the picture the pinch is pulled to.
// 2 reads a pixel, 4 in the tube wall, at most 8 inside the half-second wrap dissolve.
// Thauma's own maths.

// The axis: x along the swallow, y across it, and back to picture coordinates.
vec2 gulpToAxis(vec2 uv, int way) {
    if (way == 0) return vec2(1.0 - uv.y, uv.x);
    if (way == 1) return vec2(uv.y, uv.x);
    if (way == 3) return vec2(1.0 - uv.x, uv.y);
    return uv;
}
vec2 gulpFromAxis(vec2 s, int way) {
    if (way == 0) return vec2(s.y, 1.0 - s.x);
    if (way == 1) return vec2(s.y, s.x);
    if (way == 3) return vec2(1.0 - s.x, s.y);
    return s;
}

// One gulp: the picture at this pixel for one way of reading the clock (ps runs -0.5..0.5).
vec3 gulpAt(vec2 uv, float ps) {
    int way = clamp(uChoice2.x, 0, 3);
    vec2 xy = gulpToAxis(uv, way);
    float x = xy.x, y = xy.y;
    float a = pow(uAmount, 1.5);  // the warp's change grows faster than its strength, so Amount fades in evenly
    float p = uPhase;

    // (2) Spacing, a whole count of rings in the two-screen mirror period.
    float lw = exp2(log2(2.0 / 13.0) * (1.0 - uKnob.z));
    float n = clamp(floor(2.0 / lw + 0.5), 2.0, 13.0);
    float lam = 2.0 / n;
    // (3) Phase: one turn moves the rings 4n whole spacings.
    float phi = (8.0 * p - x) / lam;
    // (4) Strengths: carry plus the squeeze's slope never pass 0.9, so nothing folds.
    float sq = a * uKnob.x;
    float carry = a * 0.25 * float(clamp(uChoice.y, 0, 3));
    float b = min(0.3, 0.9 - carry);
    // (5) Transport: still between rings, fastest under each.
    float xs = x - 8.0 * carry * ps + (carry + b * sq) * lam * sin(kTurn * phi) / kTurn;

    // (7) Pinch.
    float h = 0.5 - 0.5 * cos(kTurn * phi);
    float nR = 1.0 + 5.0 * pow(clamp(uDetail, 0.0, 1.0), 1.3219);
    float g = pow(h, nR);
    float k = max(0.12, 1.0 - 0.88 * sq * g);
    float m = mix(0.15, 0.85, uKnob2.y);
    float ys = m + (y - m) / k;

    // (8) One read, folded along the axis; outside the waist the tube wall is the soft edge row.
    float xf = 1.0 - abs(1.0 - mod(xs, 2.0));
    vec3 col;
    if (ys >= 0.0 && ys <= 1.0) {
        col = texture(uPicture, gulpFromAxis(vec2(xf, ys), way)).rgb;
    } else {
        vec2 size = vec2(textureSize(uPicture, 0));
        vec2 texAxis = (way == 0 || way == 1) ? size.yx : size;
        float half_ = 0.5 / texAxis.y;
        float ye = clamp(ys, half_, 1.0 - half_);
        float along = 0.01 / ((way == 0 || way == 1) ? 1.0 : uAspect);  // 0.01 screens along the axis
        col = 0.5 * texture(uPicture, gulpFromAxis(vec2(xf, ye), way)).rgb
            + 0.25 * texture(uPicture, gulpFromAxis(vec2(clamp(xf - along, 0.0, 1.0), ye), way)).rgb
            + 0.25 * texture(uPicture, gulpFromAxis(vec2(clamp(xf + along, 0.0, 1.0), ye), way)).rgb;
    }

    // (9) Wall shade: none at a shallow ring, 65% darker at the deepest.
    float dw = 0.0;
    float lo = m - m * k, hi = m + (1.0 - m) * k;
    if (y < lo) dw = (lo - y) / max(m * (1.0 - k), 1e-4);
    else if (y > hi) dw = (y - hi) / max((1.0 - m) * (1.0 - k), 1e-4);
    float wq = dw > 0.0 ? smoothstep(0.0, 1.0, dw) : 0.0;
    col *= 1.0 - 0.65 * wq * (1.0 - k) / 0.88;

    // (10) Wet shading, zero mean across the frame.
    float gp = nR * pow(max(h, 1e-6), nR - 1.0) * kHalfTurn * sin(kTurn * phi);
    float n2 = 2.0 * nR;
    float gmax = n2 * kHalfTurn * pow((n2 - 1.0) / n2, (n2 - 1.0) / 2.0) * sqrt(1.0 / n2);
    float L = gp / max(gmax, 1e-4);
    col *= 1.0 + 0.25 * sq * L * (2.0 * (y - 0.5));
    return max(col, vec3(0.0));
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float a = uAmount;
    if (a <= 0.0) return base;
    float p = uPhase;
    float ps = p < 0.5 ? p : p - 1.0;
    vec3 col = gulpAt(uv, ps);
    // (6) Hide the transport's wrap: at p = 0.5 it jumps 8 carry screens, whole two-screen
    // periods only when 4 carry is whole; otherwise a soft dissolve across the jump.
    float carry = pow(a, 1.5) * 0.25 * float(clamp(uChoice.y, 0, 3));
    if (fract(4.0 * carry) > 0.001 && abs(p - 0.5) < 0.01) {
        vec3 c0 = gulpAt(uv, p), c1 = gulpAt(uv, p - 1.0);
        col = mix(c0, c1, smoothstep(0.49, 0.51, p));
    }
    return fadeIn(base, col, fadeShare(a, 0.05));
}
