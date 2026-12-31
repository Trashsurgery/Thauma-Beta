// Rime: frost creeps in from the edges of the frame, and wherever the ice has reached, the
// picture stops in time: held as it was when the frost arrived, seen through ice. Frost feathers
// grow out of seed points the way frost grows on a winter window: a spine with side branches at
// the ice angle, running ahead of the front. The ice is a mosaic of crystals, each tilted its own
// way, so the held picture under it is bent and frosted, thicker where the frost is older; small
// sparkles catch on the feathers. Then it thaws from the outer edge back to where it began: a dark
// wet band with a glossy sheen rides the melting edge, the held picture runs and fades back to
// life, and the next cycle begins.
// The inputs are listed at the top of shaders/effects/common.glsl.
// Knob A reach: uKnob.x, a thin lace in the corners to all but one small live hole.
// Knob B rough: uKnob.y, a smooth creeping arc to big frost feathers running far ahead.
// Knob C frost: uKnob.z, a clear held picture under faint haze to thick white-blue crystal.
// Knob D bars: uChoice.w, 2, 4 or 8 bars a freeze and thaw (at least 2 s, squeezed into 15 s).
// The fifth control, Crystal: uDetail, small crystals and fine feathers to big ones and big sparkles.
// Knob 6 from: uChoice2.x, from the edges (corners first), from the bottom, or from the middle.
// Knob 7 drip: uKnob2.y, the thaw just fades, to the held picture running down as it thaws
// (a slow sag of a few pixels while it is held, most of the run as it thaws).
// Knob 8 under: uKnob2.z, 0 holds a true still under the ice; up, time crawls on under the ice in
// slow motion (at a half, half speed), and at the top the live picture moves under it.
// Knob 9 refract: uKnob2.w, how far the crystals and feathers bend the picture under them.
// Each frozen pixel reads the picture at the moment the frost reached it (pastAny), so at Under 0
// it is a true still. 13 reads a pixel at most. Follows the bar.
// Thauma's own maths.

float rimeS(float x) { return x * x * (3.0 - 2.0 * x); }
float rimeSinv(float y) { return 0.5 - sin(asin(clamp(1.0 - 2.0 * y, -1.0, 1.0)) / 3.0); }
float rimeRidge(float n, float w) { return pow(max(1.0 - abs(2.0 * n - 1.0), 0.0), w); }

// How far the frost has to travel to reach p, 0 at its source to 1 at its far end, by Where.
float rimeReach(vec2 p, int from, out float wv, out float gd) {
    float A = uAspect;
    float dx = 0.5 * A - abs(p.x), dy = 0.5 - abs(p.y);
    if (from == 0) {
        float kk = 0.1;
        float e = -kk * log(exp(-dx / kk) + exp(-dy / kk));
        float e0 = -kk * log(2.0);
        float ec = -kk * log(exp(-0.5 * A / kk) + exp(-0.5 / kk));
        wv = smoothstep(-0.06, 0.06, dx - dy);
        gd = 1.0 / (ec - e0);
        return clamp((e - e0) * gd, 0.0, 1.0);
    }
    if (from == 1) {
        wv = 1.0; gd = 1.0;
        return clamp(p.y + 0.5, 0.0, 1.0);
    }
    float H = length(vec2(0.5 * A, 0.5));
    wv = p.y * p.y / (dot(p, p) + 1e-6); gd = 1.0 / H;
    return length(p) / H;
}

// Which way the frost travels at p (the way its reach grows), by Where.
vec2 rimeGrow(vec2 p, int from) {
    if (from == 1) return vec2(0.0, 1.0);
    vec2 g;
    if (from == 0) {
        float dx = 0.5 * uAspect - abs(p.x), dy = 0.5 - abs(p.y);
        float wx = 1.0 / (1.0 + exp(clamp((dx - dy) / 0.1, -30.0, 30.0)));
        g = vec2(-sign(p.x) * wx, -sign(p.y) * (1.0 - wx));
    } else {
        g = p;
    }
    return length(g) > 1e-6 ? normalize(g) : vec2(0.0, 1.0);
}

// One hash for a crystal cell: its seed's place (xy, 0..1) and two more numbers (zw, 0..1).
vec4 rimeCell(ivec2 c) {
    uint h = mixBits(uint(c.x) * 0x9E3779B1u + uint(c.y) * 0x85EBCA77u + 0x52494D40u);
    uint k = mixBits(h ^ 0x68E31DA4u);
    return vec4(float(h & 0xFFFFu), float(h >> 16), float(k & 0xFFFFu), float(k >> 16)) / 65536.0;
}

vec3 runEffect(vec2 uv) {
    vec3 live = texture(uPicture, uv).rgb;
    float amt = uAmount;
    if (amt <= 0.0) return live;
    vec2 p = toPlane(uv);
    float r = uKnob.y, fr = uKnob.z;
    float under = uKnob2.z, refr = uKnob2.w;
    float cs = 1.5 * pow(4.0, uDetail);
    // (1) Cycle.
    float bar = max(uBarSeconds, 0.05);
    float N = exp2(float(1 + clamp(uChoice.w, 0, 2)));
    for (int i = 0; i < 3; ++i) if (N * bar < 2.0 && N < 16.0) N *= 2.0;
    float Tc = N * bar;
    float SR = uSlowRate > 0.0 ? float(uSlowSlices - 1) / uSlowRate : 16.0;
    float Tcap = min(15.0, 0.92 * SR);
    float k = min(1.0, Tcap / Tc);
    float Ta = Tc * k;
    // Each cycle starts 0.6 of a bar before a downbeat, so the frost is well grown on the one, and a
    // longer cycle shows less of it at the same moment (Bars shows on a still picture too).
    float c = (mod(uBarCount + uBarPhase + 0.6, N) / N) / k;
    if (c >= 1.0) return live;
    float delta = clamp(0.4 / Ta, 0.03, 0.08);
    float R = mix(0.10, 0.95, uKnob.x);
    // The frost grows over the first 20% of the cycle, holds, and thaws over the last 10%.
    float Wc = R * rimeS(clamp(c / 0.2, 0.0, 1.0));
    // (2) Where it comes from.
    int from = clamp(uChoice2.x, 0, 2);
    float wv, gd;
    float d = rimeReach(p, from, wv, gd);
    // (3) Early out: the nearest seed lies within 1.2 cells (so its reach is at most 1.2 cells' worth
    // less), and a feather leads its seed's reach by at most 0.6 of a cell.
    float cell = 0.065 * cs;
    float sr = 0.004 * gd * cs;
    float lead = r > 0.0 ? (1.25 + 0.6 * r) * cell * gd : 0.0;
    float amin = min(d * (1.0 - 0.25 * r) - 0.0125 * r, d * (1.0 - 0.15 * r) - lead);
    if (amin > Wc + 2.0 * sr) return live;
    // (4) The crystals, fixed in space: a mosaic of cells, each grown from one seed. The nearest seed
    // owns the pixel; the second nearest tells how close the crystal's edge is.
    vec2 gq = p / cell;
    ivec2 g0 = ivec2(floor(gq));
    float n1 = 1e9, n2 = 1e9;
    vec2 s1 = vec2(0.0);
    vec4 h1 = vec4(0.0);
    for (int y = -1; y <= 1; ++y)
        for (int x = -1; x <= 1; ++x) {
            ivec2 gc = g0 + ivec2(x, y);
            vec4 h = rimeCell(gc);
            vec2 s = vec2(gc) + 0.15 + 0.7 * h.xy;
            float e = dot(gq - s, gq - s);
            if (e < n1) { n2 = n1; n1 = e; s1 = s; h1 = h; }
            else if (e < n2) n2 = e;
        }
    float seam = sqrt(n2) - sqrt(n1);  // in cells: 0 on the edge between two crystals
    // The feather: it grows from the seed away from the frost's source, turned a little each way.
    vec2 sp = s1 * cell;
    float wvs, gds;
    float ds = rimeReach(sp, from, wvs, gds);
    // A second, closer early out now the seed is known: neither the plain front nor this feather
    // can have reached the pixel yet.
    float aFernMin = ds * (1.0 - 0.15 * r) - r * 0.6 * cell * gd;
    float aPlainMin = d * (1.0 - 0.25 * r) - 0.0125 * r;
    if (min(aPlainMin, r > 0.0 ? aFernMin : 1e9) > Wc + 2.0 * sr) return live;
    vec2 dir = turn(rimeGrow(sp, from), (h1.z - 0.5) * 1.3);
    vec2 side = vec2(-dir.y, dir.x);
    // A little wander, and each spine curls its own way, so no two feathers are stamped alike.
    vec2 o = gq - s1;
    float along = dot(o, dir);
    float across = dot(o, side) - (h1.w - 0.5) * 0.7 * along * along + 0.1 * (softNoise(2.3 * gq, 0x52494D44u) - 0.5);
    float aa = abs(across);
    float L = 0.9 + 0.6 * h1.w;                 // the spine's length, in cells
    float lane = smoothstep(-0.12, 0.0, along) * (1.0 - smoothstep(L - 0.15, L, along));
    float ws = 0.035, spine = exp(-across * across / (ws * ws)) * lane;
    // Side branches leave the spine forward, at the ice angle (60 degrees), shorter toward the tip.
    float root = along - 0.577 * aa;            // where on the spine this branch starts
    float pitch = 0.11 + 0.04 * h1.z;
    float bx = (fract(root / pitch + 0.5) - 0.5) * pitch;
    float wb = 0.022;
    float reachB = 0.55 * clamp(1.0 - root / L, 0.0, 1.0) * clamp(root / 0.15 + 0.3, 0.0, 1.0);
    wb *= 1.0 - 0.55 * clamp(aa / max(reachB, 1e-3), 0.0, 1.0);  // thinner toward the branch's end
    float barb = exp(-bx * bx / (wb * wb)) * (1.0 - smoothstep(0.6 * reachB, reachB, aa))
               * step(0.0, root) * step(root, L) * (0.55 + 0.45 * fract(sin(floor(root / pitch + 0.5) * 12.9898 + 78.233 * h1.z) * 43758.5453));
    float K = max(spine, 0.85 * barb);
    // Fine frost fur between the feathers, and the crystals' meeting lines.
    float fur = rimeRidge(softNoise(vec2(9.0 * dot(p, side), 2.0 * dot(p, dir)) * (3.0 / cs), 0x52494D31u), 6.0);
    float edge = exp(-seam * seam / 0.004);
    float j = softNoise(60.0 * p, 0x52494D37u);
    // (5) Arrival value and the moments. The plain front is a soft arc; a feather starts at its
    // seed, which freezes early, and grows out along its spine and branches.
    float aPlain = max(d * (1.0 - 0.25 * r * fur) + 0.025 * r * (j - 0.5), 0.0);
    // The seed freezes a little ahead of the front (more with Rough), then the feather shoots out
    // faster than the front moves.
    float aFern = ds * (1.0 - 0.15 * r) - r * 0.6 * cell * gd + (0.9 - 0.6 * r) * gd * cell * (max(root, 0.0) + aa);
    float useF = smoothstep(0.25, 0.6, K) * min(1.0, 3.0 * r);
    float a = mix(aPlain, min(aPlain, aFern), useF);
    float fin = smoothstep(0.0, 2.0 * sr, Wc - a);
    if (fin <= 0.0) return live;
    float ca = 0.2 * rimeSinv(clamp(a / R, 0.0, 1.0));
    float D = max(c - ca, 0.0) * Ta;
    float cm = 0.9 + (0.1 - delta) * rimeSinv(clamp(1.0 - a / R, 0.0, 1.0));
    float u = c >= 0.9 ? clamp((c - cm) / delta, 0.0, 1.0) : 0.0;
    float lf = smoothstep(0.0, 0.5, u), hf = smoothstep(0.0, 1.0, u);
    float fz = fin * (1.0 - hf), fi = fin * (1.0 - lf);
    // Under: the moment seen through the ice. At 0 the moment the frost came; up, time runs on
    // under the ice at Under's speed, and at the top it is now.
    float Dv = D * (1.0 - under);
    // How old and so how thick the ice is here.
    float thick = (0.55 + 0.45 * (1.0 - exp(-D / 2.5))) * (0.35 + 0.65 * fr);
    // The wet band at the melting edge.
    float wet = smoothstep(0.08, 0.4, u) * (1.0 - smoothstep(0.55, 1.0, u)) * fin;
    // (6) The bend. Each crystal is a plate tilted its own way and a weak lens over its own patch,
    // and the feathers are ridges: their slopes push the picture aside. All scaled by Refract and by
    // how thick the ice is, gone as the ice melts; the wet film bends it a little more.
    vec2 tilt = (h1.xy - 0.5) * 2.0 * 0.6 + o * 0.35;
    vec2 slope = side * (-2.0 * across / ws) * spine * 0.5
               + (dir - 0.577 * sign(across) * side) * (-2.0 * bx / wb) * barb * 0.4;
    vec2 bend = refr * thick * (1.0 - lf) * cell * (0.3 * tilt + 0.2 * slope);
    vec2 wn = vec2(0.0);  // the wet film's ripple, only where it is wet
    if (wet > 0.0) {
        wn = vec2(softNoise(vec2(70.0 * p.x, 18.0 * p.y), 0x52494D3Eu), softNoise(vec2(70.0 * p.x, 18.0 * p.y), 0x52494D3Fu)) - 0.5;
        bend += wet * (0.006 + 0.01 * refr) * wn;
    }
    // (7) The held picture, frosted: three reads spread across the crystal grain.
    float FR = float(uFastSlices - 1) / max(uFastRate, 1e-3);
    float slow = smoothstep(0.75 * FR, 0.95 * FR, Dv);
    vec2 q = 140.0 * p / cs;
    float cr = softNoise(q, 0x52494D38u);
    float vt = kTurn * softNoise(0.9 * q + 5.0, 0x52494D47u);  // the frosting's smear, turning with the grain
    vec2 v = (0.6 + 0.9 * cr) * vec2(cos(vt), sin(vt));
    float sg = cs * (0.5 + 6.0 * fr) * (1.0 + 1.5 * slow) * (0.6 + 0.8 * thick) * (1.0 - 0.6 * lf) / 1080.0;
    vec2 dr = vec2(0.0, (4.0 + 20.0 * uKnob2.y) / 1080.0 * (0.5 + softNoise(vec2(40.0 * p.x, 0.0), 0x52494D39u)) * ((0.15 + 0.35 * min(D / 2.0, 1.0)) * (1.0 - u) + u * u));
    vec2 b0 = p + dr + bend;
    vec3 held = 0.5 * pastAny(clamp(toUV(b0), 0.0, 1.0), Dv)
              + 0.25 * pastAny(clamp(toUV(b0 + sg * v), 0.0, 1.0), Dv)
              + 0.25 * pastAny(clamp(toUV(b0 + sg * turn(v, kTurn / 3.0)), 0.0, 1.0), Dv);
    // (8) The ice look: a little cold and milky, whiter on the feathers, the crystals' meeting lines
    // and the fur, and thicker where it is older.
    // The ice between the feathers is a clear, faintly milky glaze; the feathers, the fur and the
    // crystals' meeting lines are white.
    float milky = softNoise(p * 7.0 / cs, 0x52494D42u);
    float rr = 0.25 + 0.75 * r;
    float pat = clamp(rr * (0.85 * K + 0.3 * fur + 0.12 * edge) + 0.1 * cr, 0.0, 1.0);
    vec3 icy = mix(held, vec3(lum(held)) * vec3(0.92, 0.98, 1.06), 0.35 * fr);
    float lift = min(fr * (0.008 + 0.06 * milky * thick * thick + 0.34 * pat) * (0.45 + 0.8 * thick) * (1.0 + 0.25 * slow), 0.32);
    vec3 iced = icy * (1.0 - 0.5 * lift) + vec3(0.82, 0.91, 1.0) * lift;
    float dA = Wc - a;
    float rim = exp(-pow(abs((dA - 1.5 * sr) / sr), 2.0)) * (1.0 - smoothstep(0.17, 0.22, c));
    vec3 rimAdd = vec3(0.85, 0.93, 1.0) * 0.08 * (0.4 + 0.6 * fr) * rim;
    // Sparkles: small four-point stars that catch where the ice is whitest.
    vec3 glint = vec3(0.0);
    float gc = 0.04 * cs;
    ivec2 gs = ivec2(floor(p / gc));
    float h = cellRandom(gs, 0x52494D3Au);
    if (h < 0.14) {
        vec2 pc = (vec2(gs) + 0.25 + 0.5 * vec2(cellRandom(gs, 0x52494D3Bu), cellRandom(gs, 0x52494D3Cu))) * gc;
        vec2 og = (p - pc) * 1080.0 / cs;
        float st = exp(-dot(og, og) / 1.7) + 0.4 * exp(-pow(abs(og.x / 0.7), 2.0) - pow(abs(og.y / 5.0), 2.0))
                 + 0.4 * exp(-pow(abs(og.y / 0.7), 2.0) - pow(abs(og.x / 5.0), 2.0));
        float tb = (uBarCount + uBarPhase) / 16.0;
        float m = 3.0 + floor(3.0 * cellRandom(gs, 0x52494D3Du));
        float tw = 0.5 + 0.5 * sin(kTurn * (m * tb + h * 8.0));
        glint = vec3(0.9, 0.95, 1.0) * 0.32 * fr * tw * st * (0.35 + 0.65 * pat);
    }
    // (9) The melt: the wet band is darker and a touch richer, with a soft sheen along the film.
    vec3 look = mix(iced, held, lf);
    if (wet > 0.0) {
        vec3 wetC = mix(vec3(lum(look)), look, 1.15) * (1.0 - 0.28 * wet);
        float sheen = wet * smoothstep(0.62, 0.9, softNoise(vec2(24.0 * p.x, 6.0 * p.y) + 3.0 * wn, 0x52494D41u));
        look = max(mix(look, wetC, wet), vec3(0.0)) + vec3(0.8, 0.88, 1.0) * 0.07 * sheen;
    }
    // (10) Out.
    vec3 full = mix(live, look, fz) + (rimAdd + glint * fi);
    return fadeIn(live, full, amt);
}
