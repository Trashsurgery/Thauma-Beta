// Siren: something unseen races across the picture along a straight line. Ahead of it the
// picture bunches up and turns cool; behind it the picture stretches and turns warm. Past the
// speed of sound it drags a V-shaped shock across the frame: outside the V the picture is
// untouched; inside, the picture is doubled and folded, one fold live and the other a fraction of
// a second old, with a pale crease along the V's arms and the shock lit on one face.
// The inputs are listed at the top of shaders/effects/common.glsl.
// Knob A mach: uKnob.x, Mach 0.1 (a broad slow lean) to Mach 3 (a narrow V).
// Knob B pull: uKnob.y, barely bunched to pushed a seventh of the screen, the shock strongly lit.
// Knob C pace: uKnob.z, runs the clock uPhase (on the bar: 4, 2 or 1 bars a pass).
// Knob D colour: uKnob.w, no colour shift to cool ahead, warm behind and a bright crease.
// The fifth control, Path: uDetail, the line of travel, from straight up through level to straight
// down (it runs both ways along it).
// Knob 6 sync: uChoice2.x, free on the clock, or on the bar, flipping direction each pass.
// Knob 7 reach: uKnob2.y, a tight knot zipping past to the whole frame leaning as it passes.
// Two racers run half a pass apart, so one is always crossing. 2 reads a pixel outside the cones,
// up to 4 inside them above Mach 1.
// Thauma's own maths.

float gSv, gSRr, gSPw;
vec2 gSs, gSD, gSn;

struct SirenAt { vec2 dN, dF; float lN, lF, uN, uF, fN, fF, al, be; bool far_; };

SirenAt sirenAt(vec2 x) {
    SirenAt o;
    const float eps = 0.06;
    vec2 r = x - gSs;
    o.al = dot(r, gSD); o.be = dot(r, gSn);
    float r2 = o.al * o.al + o.be * o.be + eps * eps;
    float v = gSv;
    float Sd = v * v * o.al * o.al + (1.0 - v * v) * r2;
    float Sq = sqrt(max(Sd, 0.0));
    o.uN = r2 / max(Sq - v * o.al, 1e-5);
    o.lN = v * o.uN;
    o.fN = o.uN / max(Sq, 1e-5);
    o.far_ = v > 1.0 && o.al < 0.0 && Sd > 0.0;
    o.uF = o.far_ ? (v * (-o.al) + Sq) / (v * v - 1.0) : 0.0;
    o.lF = v * o.uF;
    o.fF = o.uF / max(Sq, 1e-5);
    o.dN = gSPw * o.lN * exp(-(o.lN / gSRr) * (o.lN / gSRr)) * gSD;
    o.dF = gSPw * o.lF * exp(-(o.lF / gSRr) * (o.lF / gSRr)) * gSD;
    return o;
}

// The fold guard: how much of the push to use so the map never folds over.
float sirenGuard(vec2 d0, vec2 dx, vec2 dy, float h) {
    vec2 c1 = (dx - d0) / h, c2 = (dy - d0) / h;
    float tr = c1.x + c2.y, det = c1.x * c2.y - c2.x * c1.y;
    if (1.0 + tr + det >= 0.3) return 1.0;
    float root = 1.0;
    if (abs(det) < 1e-6) root = abs(tr) > 1e-6 ? -0.7 / tr : 1.0;
    else {
        float q = tr * tr - 2.8 * det;
        if (q >= 0.0) {
            float s1 = (-tr - sqrt(q)) / (2.0 * det), s2 = (-tr + sqrt(q)) / (2.0 * det);
            root = 1.0;
            if (s1 > 0.0 && s1 <= 1.0) root = min(root, s1);
            if (s2 > 0.0 && s2 <= 1.0) root = min(root, s2);
        }
    }
    return clamp(0.9 * root, 0.0, 1.0);
}

vec3 sirenCast(vec3 c, float f, float l, float k) {
    float t = k * clamp(log2(max(abs(f), 1e-4)), -1.5, 1.5) * exp(-(l / (1.6 * gSRr)) * (l / (1.6 * gSRr)));
    vec3 gain = vec3(exp2(-0.5 * t), exp2(-0.08 * t), exp2(0.5 * t));
    gain /= max(dot(gain, kLuma), 1e-4);
    return c * gain * clamp(exp2(0.3 * t), 0.6, 1.6);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float a = uAmount;
    if (a <= 0.0) return base;
    // Amount is a straight mix of the full effect, so it fades in evenly (the self-check's fades-in).
    float fa = a;
    a = 1.0;
    vec2 p = toPlane(uv);
    float px = 1.0 / float(textureSize(uPicture, 0).y);
    // (0) Constants.
    gSRr = mix(0.25, 1.2, uKnob2.y);
    float Hd = 0.5 * sqrt(uAspect * uAspect + 1.0);
    float wE = 2.0 * px, wC = max(2.5 * px, 0.003);
    // (1) Crossing. Two racers run half a pass apart, so while one is off the frame between passes
    // the other is crossing it: there is always something passing.
    float cyc0;
    bool onBar = uChoice2.x == 1;
    if (onBar) {
        float E = uKnob.z < 0.34 ? 4.0 : (uKnob.z < 0.67 ? 2.0 : 1.0);
        while (E * uBarSeconds < 1.25 && E < 16.0) E *= 2.0;
        // The first racer passes the middle of the frame on the downbeat; pace at nothing holds it
        // there (and keeps the second off the frame).
        cyc0 = (mod(uBarCount, 16.0) + uBarPhase) / E + 0.5;
        if (uKnob.z <= 0.0) cyc0 = 0.5;
    } else {
        cyc0 = 2.0 * uPhase;
    }
    // (2) Path.
    float theta = kTurn * (uDetail - 0.5);  // a full circle since Athron's test notes (15 Nov 2026; half before, look format 19 moves old looks)
    vec2 d = vec2(cos(theta), sin(theta));
    gSn = vec2(-d.y, d.x);
    gSv = 0.1 + 2.9 * uKnob.x * uKnob.x;
    float Lt = 1.2 * smoothstep(1.0, 1.4, gSv);
    vec2 toU = 1.0 / vec2(uAspect, 1.0);
    // (3, 4, 5) Each racer's push, with the fold guard, kept to its shock cone.
    vec2 push = vec2(0.0);
    float wR[2], fR[2], lR[2], kR[2], slR[2], distR[2], kinR[2], mFR[2], lNR[2];
    vec2 fuR[2];
    float ageR[2], fFR[2], lFR[2];
    float hs = 1.5 * px;
    for (int r = 0; r < 2; ++r) {
        float cyc = cyc0 + 0.5 * float(r);
        float phi = fract(cyc), cc = floor(cyc);
        bool even = mod(cc, 2.0) < 0.5;
        float sg = onBar ? (even ? 1.0 : -1.0) : 1.0;
        float h = onBar ? 0.10 * sg : (even ? 0.10 : -0.10);
        gSD = sg * d;
        float xs = mix(-(Hd + 0.4 * gSRr), Hd + 0.4 * gSRr + 0.6 * Lt, phi);  // little time spent off the frame
        gSs = gSD * xs + gSn * h;
        float win = smoothstep(0.0, 0.12, phi) * (1.0 - smoothstep(0.88, 1.0, phi));
        wR[r] = win; kinR[r] = 0.0; mFR[r] = 0.0;
        if (win <= 0.0) continue;
        gSPw = 0.45 * uKnob.y * a * win;
        SirenAt o = sirenAt(p), ox = sirenAt(p + vec2(hs, 0.0)), oy = sirenAt(p + vec2(0.0, hs));
        float scN = sirenGuard(o.dN, ox.dN, oy.dN, hs);
        float scF = o.far_ ? sirenGuard(o.dF, ox.dF, oy.dF, hs) : 1.0;
        // (6) Shock cone.
        float kin = 1.0, dist = 1.0;
        if (gSv > 1.0) {
            vec2 e = vec2(sqrt(1.0 - 1.0 / (gSv * gSv)), 1.0 / gSv);
            vec2 y2 = vec2(-o.al, abs(o.be));
            float t = dot(y2, e);
            dist = t < 0.0 ? length(y2) : y2.y * e.x - y2.x * e.y;
            kin = 1.0 - smoothstep(-wE, wE, dist);
        }
        push += kin * scN * o.dN;
        fR[r] = o.fN; lR[r] = o.lN; lNR[r] = o.lN; kR[r] = uKnob.w * a * win * kin;
        slR[r] = dot(vec2(dot(ox.dN - o.dN, gSD), dot(oy.dN - o.dN, gSD)) / hs, gSn);
        distR[r] = dist; kinR[r] = kin;
        if (gSv > 1.0 && kin > 0.0 && o.far_) {
            mFR[r] = 0.5 * kin * exp(-(o.lF / (2.0 * gSRr)) * (o.lF / (2.0 * gSRr))) * smoothstep(1.0, 1.1, gSv) * a * win;
            ageR[r] = 0.3 * smoothstep(0.0, gSRr, o.uF - o.uN);
            fuR[r] = clamp(uv + scF * o.dF * toU, 0.0, 1.0);
            fFR[r] = o.fF; lFR[r] = o.lF;
        }
    }
    if (wR[0] <= 0.0 && wR[1] <= 0.0) return base;
    // (7) Reads: one for both pushes, one more inside each cone's fold.
    vec3 full = mirrored(uv + push * toU);
    for (int r = 0; r < 2; ++r) {
        if (wR[r] <= 0.0 || kinR[r] <= 0.0) continue;
        full = sirenCast(full, fR[r], lR[r], kR[r]);
    }
    for (int r = 0; r < 2; ++r) {
        if (mFR[r] <= 0.0) continue;
        vec3 farC = ageR[r] > 0.0 ? pastFast(fuR[r], ageR[r]) : texture(uPicture, fuR[r]).rgb;
        farC = sirenCast(farC, -fFR[r], lFR[r], uKnob.w * a * wR[r]);
        full = mix(full, farC, mFR[r]);
    }
    for (int r = 0; r < 2; ++r) {
        if (wR[r] <= 0.0) continue;
        // Lift to A: the shock lit on one face, from the push's slope across the path.
        full *= 1.0 + 0.15 * uKnob.y * a * wR[r] * clamp(3.0 * slR[r], -1.0, 1.0);
        // (9) The crease along the arms.
        if (gSv > 1.0) {
            float cr = 0.35 * a * wR[r] * smoothstep(1.0, 1.25, gSv) * mix(0.6, 1.0, uKnob.w) * exp(-(distR[r] / wC) * (distR[r] / wC)) * exp(-(lNR[r] / (1.5 * gSRr)) * (lNR[r] / (1.5 * gSRr)));
            full = mix(full, vec3(lum(full)), 0.5 * cr / 0.35) * (1.0 + cr);
        }
    }
    return fadeIn(base, full, fa);
}
