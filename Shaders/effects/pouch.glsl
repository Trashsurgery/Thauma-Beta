// Pouch: one or two big round sacs swell out of the picture over the bar and sink back. Where the
// picture is stretched over a sac it thins, goes pale and lets warm light through like a balloon
// skin, with fine stretch lines; the picture squeezed round its rim turns deeper and richer. The
// dome has a wet shine, never brighter than the brightest part of the picture under it, and a dark
// fold at its rim gives it an edge. It swells fast, stays up most of the bar, then sinks.
// Knobs 6 to 9 (15 Nov 2026) make the sacs live: they shake like jelly, sprout buds, pop with a
// splash, and show the picture through a lens or from a few seconds ago. Each starts where the
// sacs did before, so a look made before them plays exactly as it did.
// The inputs are listed at the top of shaders/effects/common.glsl.
// Knob A size: uKnob.x, a small breath low in the frame to a dome over half the picture.
// Knob B place: uChoice.y, low in the middle, a pair at the sides taking turns, or a new spot
// each bar.
// Knob C thin: uKnob.z, colour unchanged, to skin nearly see-through and the rim deep.
// Knob D gloss: uKnob.w, matt to a broad wet highlight.
// The fifth control, Backlight: uDetail, no light through, to clear warm colour across the dome.
// Knob 6 wobble: uKnob2.x, still, to sacs that shudder as they swell and shake like jelly when
// they land (two lobes and three lobes ringing down), and sway gently while they hold.
// Knob 7 buds: uKnob2.y, none, to five smaller sacs sprouting round each sac's rim and pushing out
// from it as they grow, a bunch of grapes; they shrink away before the sac sinks.
// Knob 8 burst: uKnob2.z, the sac sinks slowly as before, to a sac that keeps blowing up taut
// through its hold, pops at the end of it, sends a ripple ring out through the picture and grows
// back from nothing.
// Knob 9 inside: uKnob2.w, two-way, middle as before. Right: the sac magnifies more and swirls
// until the picture in it is upside down, like a drop of water. Left: the sac shows the picture
// up to six seconds ago.
// Up to 12 sacs looked at for a pixel (two sacs and five buds each), 8 reads inside a sac and 1
// outside, plus 2 with Inside turned left. Follows the bar.
// Thauma's own maths.

vec3 pouchSlow(vec2 uv) {
    if (uSlowFilled <= 0) return texture(uPicture, uv).rgb;
    return historySlice(uSlow, uSlowSlices, uSlowHead, clamp(uv, 0.0, 1.0), 0);
}

// The jelly shake: how far a sac's skin rings at phase ph of its cycle (cycle seconds long),
// strongest just after it starts to swell and just after it lands, dying away in about a second,
// with a slow sway on top while it holds. Rings at 2.4 a second, a movement, never a flash.
float pouchShake(float ph, float cycle, float tb, float seed) {
    // Each ring starts from still (sin 0), the landing adds to the swell's, and both are gone by the
    // cycle's end, so the shake never jumps.
    float tStart = ph * cycle, tLand = (ph - 0.4) * cycle;
    float ring = 0.5 * exp(-1.1 * tStart) * sin(kTurn * 2.4 * tStart);
    if (tLand > 0.0) ring += exp(-1.1 * tLand) * sin(kTurn * 2.4 * tLand);
    ring *= 1.0 - smoothstep(0.9, 1.0, ph);
    float sway = 0.2 * sin(kTurn * (2.0 * tb + seed));  // two sways a bar, whole turns, so the 16-bar count wraps smoothly
    return ring + sway;
}

// How a wobbling sac's edge sits at angle ang: 1 is round.
float pouchEdge(float ang, float shake, float w, float seed) {
    return 1.0 + w * shake * (0.2 * cos(2.0 * (ang - seed * kTurn)) + 0.11 * cos(3.0 * (ang + seed * 4.0)));
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float a = uAmount;
    if (a <= 0.0) return base;
    vec2 p = toPlane(uv);
    float tb = uBarCount + uBarPhase;
    int place = clamp(uChoice.y, 0, 2);
    float wob = clamp(uKnob2.x, 0.0, 1.0);
    float buds = clamp(uKnob2.y, 0.0, 1.0);
    float burst = clamp(uKnob2.z, 0.0, 1.0);
    float inside = clamp(uKnob2.w, 0.0, 1.0);
    // (2) Inflation: swells over the first 40% of a cycle, holds full, sinks over the last fifth.
    // Burst shortens the sink to a pop and lets the sac go right down to nothing.
    float Nb = uBarSeconds < 1.2 ? 2.0 : 1.0;
    float cycle = Nb * max(uBarSeconds, 0.1);
    float Rmax = mix(0.08, 0.45, uKnob.x);
    float popEnd = mix(1.0, 0.83, burst);
    float floorI = 0.45 * (1.0 - burst);
    int nFull = int(floor(buds * 5.0));
    float nPart = fract(buds * 5.0);
    // (1) Where: pick the sac this pixel is most inside. Burst's ripple first moves the place read.
    vec2 cs2[2] = vec2[2](vec2(0.0), vec2(0.0));
    float over2[2] = float[2](0.0, 0.0);
    float Rs2[2] = float[2](1.0, 1.0), Is2[2] = float[2](0.0, 0.0), ph2[2] = float[2](0.0, 0.0);
    vec2 push = vec2(0.0);
    for (int s = 0; s < 2; ++s) {
        if (s == 1 && place != 1) break;
        float ph = mod(tb + (s == 1 ? 0.5 * Nb : 0.0), Nb) / Nb;
        float Is = smoothstep(0.0, 0.4, ph) * (1.0 - smoothstep(0.8, popEnd, ph));
        Is = floorI + (1.0 - floorI) * Is;  // a smaller sac stays between swells, so it never just vanishes
        vec2 cs;
        if (place == 0) cs = vec2(0.0, -0.18);
        else if (place == 1) cs = vec2((s == 0 ? -1.0 : 1.0) * 0.45 * uAspect * 0.6, -0.05);
        else {
            int cyc = int(floor(tb / Nb));
            float Rs = Rmax;
            vec2 room = max(vec2(0.5 * uAspect, 0.5) - 0.6 * Rs, vec2(0.05));
            cs = (vec2(cellRandom(ivec2(cyc, 3), 0x7001u), cellRandom(ivec2(cyc, 5), 0x7002u)) * 2.0 - 1.0) * room;
        }
        // Burst also keeps blowing the sac up through its hold, taut and a little bigger, until it pops.
        float over = burst * smoothstep(0.4, 0.8, ph) * (1.0 - smoothstep(0.8, popEnd, ph));
        cs2[s] = cs; Rs2[s] = Rmax * (0.3 + 0.7 * Is) * (1.0 + 0.18 * over); Is2[s] = Is; ph2[s] = ph;
        over2[s] = over;
        // (9) The pop's ripple: a ring running out from the rim, pushing the picture outward.
        if (burst > 0.0 && ph > 0.8) {
            float tp = (ph - 0.8) * cycle;
            vec2 q = p - cs;
            float dist = length(q);
            float rr = Rmax * 0.9 + 0.7 * tp;
            float wd = 0.035 + 0.08 * tp;
            float x = (dist - rr) / wd;
            float strength = burst * smoothstep(0.0, 0.04, tp) * exp(-2.5 * tp) * (1.0 - smoothstep(0.92, 1.0, ph));
            float amt = 0.06 * strength * x * exp(-x * x);
            // and the popped skin's middle springs back
            float recoil = 0.25 * strength * exp(-3.0 * tp) * sin(kTurn * 3.0 * tp) * (1.0 - smoothstep(0.0, rr, dist));
            push += (dist > 1e-5 ? q / dist : vec2(0.0)) * amt - q * recoil;
        }
    }
    bool pushed = dot(push, push) > 0.0;
    if (pushed) p -= push;
    float bestRho = 1e9, I = 0.0, R = 1.0, edgeR = 1.0, taut = 0.0;
    vec2 c0 = vec2(0.0);
    for (int s = 0; s < 2; ++s) {
        if (s == 1 && place != 1) break;
        float ph = ph2[s], Is = Is2[s];
        vec2 cs = cs2[s];
        float Rs = Rs2[s];
        float shake = 0.0, seed = float(s) * 0.37 + 0.11;
        if (wob > 0.0) {
            shake = pouchShake(ph, cycle, tb, seed);
            cs += wob * shake * 0.04 * Rs * vec2(cos(seed * 9.0), sin(seed * 9.0));
        }
        if (Is > 0.001) {
            vec2 q = p - cs;
            float e = wob > 0.0 ? pouchEdge(atan(q.y, q.x), shake, wob, seed) : 1.0;
            float rho = length(q) / (Rs * e);
            if (rho < bestRho) { bestRho = rho; I = Is; R = Rs; c0 = cs; edgeR = e; taut = over2[s]; }
        }
        // (10) Buds: smaller sacs sprouting round the rim after the sac starts to swell, pushing out
        // as they grow and gone again before it sinks, so a new set can sprout next time.
        if (buds > 0.0) {
            int cyc = int(floor(tb / Nb));
            float sink = 1.0 - smoothstep(0.8, popEnd, ph);
            for (int j = 0; j < 5; ++j) {
                if (j > nFull || (j == nFull && nPart <= 0.0)) break;
                float r1 = cellRandom(ivec2(cyc * 2 + s, j), 0x7011u);
                float r2 = cellRandom(ivec2(cyc * 2 + s, j), 0x7012u);
                float start = 0.08 + 0.05 * float(j);
                float Ij = smoothstep(start, start + 0.32, ph) * (1.0 - smoothstep(0.72, 0.95, ph)) * sink;
                if (j == nFull) Ij *= nPart;
                if (Ij <= 0.001) continue;
                float ang = kTurn * ((float(j) + 0.6 * r1) / 5.0 + 0.13 * float(s) + 0.25 * float(cyc));
                vec2 dir = vec2(cos(ang), sin(ang));
                float Rp = Rs;
                vec2 cj = cs + dir * Rp * (0.72 + 0.22 * Ij * buds);
                float Rj = Rp * mix(0.32, 0.55, r2) * Ij;  // grows from a point, so it never pops in
                float shj = wob > 0.0 ? pouchShake(ph, cycle, tb, r1) : 0.0;
                vec2 qj = p - cj;
                float ej = wob > 0.0 ? pouchEdge(atan(qj.y, qj.x), shj, wob, r2) : 1.0;
                float rhoj = length(qj) / (Rj * ej);
                if (rhoj < bestRho) { bestRho = rhoj; I = Ij * max(Is, 0.5); R = Rj; c0 = cj; edgeR = ej; taut = 0.0; }
            }
        }
    }
    if (bestRho >= 1.0 || I <= 0.0) return pushed ? fadeIn(base, mirrored(toUV(p)), a) : base;
    float rho = bestRho;
    // (3) The dome: stretched near the middle, squeezed toward the rim.
    float k = 0.65 * I * (1.0 + 0.3 * taut);  // at most 0.845, so the skin never turns inside out
    float J = (1.0 - k * (1.0 - rho * rho)) * (1.0 - k + 3.0 * k * rho * rho);
    vec2 d = (p - c0) * (1.0 - k * (1.0 - rho * rho));
    // (11) Inside, turned right: more magnified, then swirled round until the picture is upside
    // down, the middle first and the rim catching up, so the turn is smooth all the way.
    float lensR = clamp((inside - 0.5) * 2.0, 0.0, 1.0);
    if (lensR > 0.0) {
        float lr = smoothstep(0.0, 1.0, lensR);
        float edgeFade = 1.0 - smoothstep(0.75, 1.0, rho);  // nothing turns at the rim, so it meets the picture outside
        float spin = 0.5 * kTurn * lr * (1.0 - 0.35 * (1.0 - lr) * rho * rho) * I * edgeFade;
        d = turn(d * (1.0 - 0.5 * sin(0.5 * kTurn * lensR) * I * edgeFade), spin);
    }
    // (6) Stretch lines where the skin is thinnest.
    if (J < 0.6) {
        float sector = floor((atan(d.y, d.x) / kTurn + 0.5) * 48.0);
        float bend = radians(0.6) * (0.6 - J) / 0.6 * (2.0 * cellRandom(ivec2(int(sector), 9), 0x7003u) - 1.0);
        d = turn(d, bend);
    }
    vec2 src = toUV(c0 + d);
    vec3 c = mirrored(src);
    vec3 plain = c;
    // A sac almost gone (Burst pops it to nothing) fades its whole skin out with it, so it never
    // vanishes or appears in one frame; at least 0.45 without Burst, so this is 1 there.
    float held = smoothstep(0.0, 0.1, I);
    // (12) Inside, turned left: the sac holds the picture from up to six seconds ago, fading to now
    // at its rim so the edge does not cut.
    float olderL = clamp((0.5 - inside) * 2.0, 0.0, 1.0);
    if (olderL > 0.0) {
        vec2 sw = 1.0 - abs(1.0 - mod(src, 2.0));  // the mirrored place, as mirrored() reads it
        vec3 old = pastAny(clamp(sw, 0.0, 1.0), 6.0 * olderL);
        c = mix(c, old, smoothstep(0.0, 0.2, olderL) * (1.0 - smoothstep(0.75, 0.97, rho)) * held);
    }
    // (4) Colour follows the stretch, in ink density; paling held to +0.4 lightness.
    vec3 D = -log(clamp(c, 0.03, 1.0));
    vec3 cn = exp(-min(D * pow(J, 1.5 * uKnob.z), vec3(4.0)));
    vec3 l0 = linearToLab(max(c, vec3(0.0))), l1 = linearToLab(cn);
    if (l1.x > l0.x + 0.4) cn = labToLinear(vec3(l0.x + 0.4, l1.yz));
    // (5) Backlight through the thin skin, capped at the sac's own light.
    float thinShare = clamp(1.0 - J, 0.0, 1.0);
    if (uDetail > 0.0 && thinShare > 0.0) {
        vec3 bl = pouchSlow(uv) * vec3(1.0, 0.75, 0.5);
        float cap = lum(pouchSlow(toUV(c0)));
        bl *= min(1.0, cap / max(lum(bl), 1e-4));
        // A warm glow through the thinnest skin, so the sac reads even on a dark picture.
        bl += vec3(0.32, 0.17, 0.06) * smoothstep(0.1, 0.5, thinShare) * I;
        cn = mix(cn, bl, min(1.6 * uDetail * thinShare, 0.85));
    }
    // (7) Gloss, capped at the brightest of four reads across the dome.
    if (uKnob.w > 0.0) {
        vec3 nrm = vec3((p - c0) / (R * edgeR), sqrt(max(1.0 - rho * rho, 0.0)));
        vec3 h = normalize(normalize(vec3(-1.0, 1.0, 1.5)) + vec3(0.0, 0.0, 1.0));
        float spec = pow(max(dot(normalize(nrm), h), 0.0), mix(60.0, 12.0, uKnob.w)) * 0.25 * uKnob.w * I;
        float capB = 0.0;
        for (int i = 0; i < 4; ++i) {
            vec2 o = 0.5 * R * vec2((i & 1) == 0 ? -1.0 : 1.0, (i & 2) == 0 ? -1.0 : 1.0);
            capB = max(capB, maxChannel(pouchSlow(toUV(c0 + o))));
        }
        cn = max(cn, min(cn + spec, vec3(capB)));
    }
    // (8) The rim: the skin folds down into the picture there, a dark ring that gives the sac its edge.
    float rim = smoothstep(0.72, 0.93, rho) * (1.0 - smoothstep(0.93, 1.0, rho));
    cn *= 1.0 - 0.55 * rim * I;
    if (held < 1.0) cn = mix(plain, cn, held);
    return fadeIn(base, cn, a);
}
