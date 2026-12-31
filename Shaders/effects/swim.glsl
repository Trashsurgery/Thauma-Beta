// Swim: every edge and texture of one chosen size seems to pour steadily one way (across, up, out
// of the middle, into it or round it) while nothing actually moves. A light edge rolls into a soft
// dark line, then back into the light edge a little further on, over and over, so a still picture
// flows as well as video does. Flat areas and colours stay exactly as they are.
// The inputs are listed at the top of shaders/effects/common.glsl.
// Knob A flow: uKnob.x, runs the clock uPhase (or, on the bar, one roll per 4, 2 or 1 bars).
// Knob B size: uKnob.y, which detail swims: fine 20 px grain to 60 px outlines (the plan's 200 px
// top waits for soft copies, job G4, so taps 40 px apart cannot fold fine grain back).
// Knob C push: uKnob.z, a faint shimmer, to the detail swapped for its turned copy, to overdriven.
// Knob D way: uChoice.w, right, left, up, down, outward, inward, clockwise, anticlockwise, and
// (15 Nov 2026, look format 19 keeps every older look's way) spiral out, spiral in.
// The fifth control, Shift: uDetail, plain flow at the middle; either side coarser moire fringes
// leaning one way or the other.
// Knob 6 sync: uChoice2.x, free, or on the bar.
// Knob 7 prism: uKnob2.y, a grey roll to every edge flowing as a rainbow.
// Knob 8 ripple (15 Nov 2026): uKnob2.z, a real wave that bends the picture and travels the flow's
// way at the roll's pace: a flag's wave across, pond rings out or in, a wobble round. On the bar it
// swells on every beat and settles to a third (the surge). 0 = no wave, as before.
// Knob 9 follow (15 Nov 2026): uKnob2.w, the flow leaves its straight path and runs along the
// picture's own outlines, round faces and shapes; flat parts, and outlines lying across the chosen
// way, keep the chosen way, so the flow still heads where the way says. Eight more reads.
// 0 = the chosen way only, as before.
// With knob 8 or 9 up, reads past the screen's edge fold back like a mirror instead of smearing.
// 14 reads a pixel (15 with ripple, 22 with follow). The weights find one size of detail along the
// flow and its quarter-turned twin; the turned copy replaces the detail, so it seems to travel.
// Thauma's own maths.

const float kSwimE[7] = float[7](0.29163, 0.09104, -0.17873, -0.14260, 0.02487, 0.05787, 0.00174);
const float kSwimO[7] = float[7](0.0, 0.24519, 0.12849, -0.09672, -0.10614, 0.00025, 0.03521);

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float a = uAmount;
    if (a <= 0.0) return base;
    vec2 p = toPlane(uv);
    // (1) Wavelength.
    float Hpx = 1080.0 * max(uPixelScale, 1e-3);
    float lam1080 = 20.0 * pow(3.0, uKnob.y);
    float lamPx = max(lam1080 * uPixelScale, 4.0);
    float lambda = lamPx / Hpx;
    float h = lambda / 5.0;
    float px = 1.0 / Hpx;
    // (2) Direction at the pixel.
    float r = length(p), rr = max(r, 1e-4);
    int w = clamp(uChoice.w, 0, 9);
    vec2 d = w == 0 ? vec2(1.0, 0.0) : w == 1 ? vec2(-1.0, 0.0) : w == 2 ? vec2(0.0, 1.0) : w == 3 ? vec2(0.0, -1.0)
           : w == 4 ? p / rr : w == 5 ? -p / rr : w == 6 ? vec2(p.y, -p.x) / rr : w == 7 ? vec2(-p.y, p.x) / rr
           : w == 8 ? vec2(p.x + p.y, p.y - p.x) / (rr * sqrt(2.0)) : vec2(-p.x - p.y, p.x - p.y) / (rr * sqrt(2.0));
    vec2 n = vec2(-d.y, d.x);
    float sr = w == 7 ? 1.0 : -1.0;
    bool round_ = w == 6 || w == 7;
    float cf = w < 4 ? 1.0 : !round_ ? smoothstep(0.25 * lambda, 0.75 * lambda, r) : smoothstep(0.5 * lambda, 1.25 * lambda, r);
    if (cf <= 0.0) return base;
    float Rk = uKnob2.z, Fk = uKnob2.w;
    bool fold = Rk > 0.0 || Fk > 0.0;
    // The clock, worked out before the ripple, which travels on it.
    float ph = uPhase;
    if (uChoice2.x == 1) {
        float flow = uKnob.x;
        if (flow <= 0.0) ph = 0.0;
        else {
            float K = flow <= 1.0 / 3.0 ? 4.0 : flow <= 2.0 / 3.0 ? 2.0 : 1.0;
            for (int i = 0; i < 4; ++i) if (K * uBarSeconds < 1.67 && K < 16.0) K *= 2.0;
            ph = fract((uBarCount + uBarPhase) / K);
        }
    }
    // (2b) Ripple: where the picture is read from. Eight rolls long; the wave moves one length a
    // roll, the way the flow pours. Its steepest slope stays under 0.8, so it never folds over.
    vec2 pr = p;
    vec3 seen = base;
    if (Rk > 0.0) {
        float lamR = 8.0 * lambda;
        float th = atan(p.y, p.x) / kTurn;
        float s = w < 4 ? dot(p, d) / lamR : w == 4 ? r / lamR : w == 5 ? -r / lamR
                : w == 8 ? r / lamR + 3.0 * th : w == 9 ? -r / lamR - 3.0 * th  // three spiral arms
                : (w == 6 ? -1.0 : 1.0) * th * max(1.0, floor(0.5 * kTurn * 0.5 / lamR + 0.5));
        float A = 0.12 * lamR * Rk;
        if (uChoice2.x == 1) {
            // The surge: each beat the wave swells in a quarter of the beat, then settles back to a
            // third of its height (never flat, so the wave shows on the beat itself too).
            float bp = fract(uBarPhase * 4.0);
            A *= 0.35 + 0.65 * min(smoothstep(0.0, 0.25, bp) * (1.0 - bp) * (1.0 - bp) * 1.85, 1.0);
        }
        vec2 way = (w == 4 || w == 5 || w >= 8) ? d : n;
        // Round the middle the wave fades in over a length and a half of itself (not over the
        // roll's short fade), so it never folds over there; spiral arms crowd there too.
        float fadeR = w < 4 ? 1.0 : smoothstep(0.0, 1.5 * lamR, r);
        pr = p + A * sin(kTurn * (s - ph)) * fadeR * way;
        seen = mirrored(toUV(pr));
    }
    // (2c) Follow: the outline's own line. Four pairs of reads a little way round the pixel (across,
    // up and the two diagonals) measure how much the lightness changes each way, both a slope and a
    // thin line's ridge; the four are summed on a doubled angle, so a line's two sides agree and the
    // way of most change comes out without a sign. The outline runs square to it.
    vec2 dirF = d;
    if (Fk > 0.0) {
        float g = 0.75 * lambda;
        float lc = pow(min(lum(seen), 4.0), 1.0 / 3.0);
        vec2 acc = vec2(0.0);
        for (int i = 0; i < 4; ++i) {
            vec2 u = g * (i == 0 ? vec2(1.0, 0.0) : i == 1 ? vec2(0.7071, 0.7071) : i == 2 ? vec2(0.0, 1.0) : vec2(-0.7071, 0.7071));
            float lp = pow(min(lum(mirrored(toUV(pr + u))), 4.0), 1.0 / 3.0);
            float lm = pow(min(lum(mirrored(toUV(pr - u))), 4.0), 1.0 / 3.0);
            float e = (lp - lm) * (lp - lm) + 4.0 * (0.5 * (lp + lm) - lc) * (0.5 * (lp + lm) - lc);
            acc += e * (i == 0 ? vec2(1.0, 0.0) : i == 1 ? vec2(0.0, 1.0) : i == 2 ? vec2(-1.0, 0.0) : vec2(0.0, -1.0));
        }
        float gm = sqrt(length(acc));
        if (gm > 1e-4) {
            // The outline's line, pointed to the chosen way's side; an outline lying across the way
            // lets go, so the flow never flips there.
            float ga = 0.5 * atan(acc.y, acc.x);
            vec2 t = vec2(-sin(ga), cos(ga));
            float al = dot(d, t);
            if (al < 0.0) { t = -t; al = -al; }
            float wt = Fk * smoothstep(0.02, 0.12, gm) * smoothstep(0.0, 0.35, al);
            dirF = turn(d, wt * atan(d.x * t.y - d.y * t.x, al));
        }
    }
    vec2 bend = dirF - d;
    // (3) Thirteen taps.
    float E = 0.0, O = 0.0;
    vec3 Ec = vec3(0.0), Oc = vec3(0.0);
    for (int k = -6; k <= 6; ++k) {
        vec2 q = round_ ? turn(pr, sr * float(k) * h / rr) + 0.5 * px * n : pr + float(k) * h * d + 0.5 * px * n;
        q += float(k) * h * bend;
        vec3 c = fold ? mirrored(toUV(q)) : texture(uPicture, clamp(toUV(q), vec2(0.0), vec2(1.0))).rgb;
        float l = pow(min(lum(c), 4.0), 1.0 / 3.0);
        vec3 lc = pow(clamp(c, vec3(0.0), vec3(4.0)), vec3(1.0 / 3.0));
        int ak = abs(k);
        float e = kSwimE[ak], o = kSwimO[ak] * float(sign(k));
        E += e * l; O += o * l;
        Ec += e * lc; Oc += o * lc;
    }
    // (4) The phase.
    float F = uDetail - 0.5;
    float phiS;
    if (w < 4) phiS = kTurn * abs(F) * dot(p, d + sign(F) * 0.6 * n) / lambda;
    else if (w < 6) phiS = kTurn * F * r / lambda;  // signed, so the two ends ring opposite ways
    else phiS = kTurn * F * r / lambda;
    float phi = kTurn * ph + phiS;
    // (5) Turn the detail and put it back.
    float Dt = E * cos(phi) - O * sin(phi);
    float G = pow(1.6 * uKnob.z, 0.7);
    float dl = clamp(G * cf * (Dt - E), -0.5, 0.5);
    vec3 lab = linearToLab(seen);
    float L1 = max(lab.x + dl, 0.0);
    if (L1 < lab.x) lab.yz *= L1 / max(lab.x, 1e-4);
    lab.x = L1;
    vec3 full = max(labToLinear(lab), vec3(0.0));
    float P = uKnob2.y;
    if (P > 0.0) {
        vec3 phc = phi + P * vec3(-1.0, 0.0, 1.0) * kTurn / 3.0;
        vec3 dlc = clamp(G * cf * (Ec * cos(phc) - Oc * sin(phc) - Ec), vec3(-0.5), vec3(0.5));
        vec3 bc = pow(max(seen, vec3(0.0)), vec3(1.0 / 3.0));
        vec3 rgb = pow(max(bc + dlc, vec3(0.0)), vec3(3.0));
        full = mix(full, rgb, smoothstep(0.0, 0.15, P));
    }
    return fadeIn(base, full, a);
}
