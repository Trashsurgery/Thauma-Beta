// Gasket, shown as Sonar (reworked 15 Nov 2026, Athron's test note: "completely revise this one
// into something else"; docs/design/sonar.md). The picture goes dark. On the beat a ping goes out
// as a ring of light; where the ring passes, the picture lights up, its outlines brightest, and
// then fades like a sonar screen's afterglow. What a ring lit is held as it was at the moment the
// ring passed, so a thing that moves on leaves its lit ghost behind until the next ping finds it.
// Faint echo rings follow each ping. Doppler: an outline moving away from the ping's centre shows
// red, one coming toward it shows blue, so the sound's direction is painted on the picture.
// The inputs are listed at the top of shaders/effects/common.glsl.
// Knob A speed (saved as cells): uKnob.x, a ring that crawls (two pings to cross) to one that
//   flies (a third of a ping); in sweep, how far the beam curls into a spiral, middle straight.
// Knob B reach: uKnob.y, a small pool round the centre to the far corners.
// Knob C echoes (saved as bits): uKnob.z, no echo to four echo rings; in sweep, one to four beams.
// Knob D under: uKnob.w, pitch dark between pings to the whole picture showing under them.
// The fifth control, afterglow: uDetail, a blink (0.12 s) to a long glow (about 4 s).
// Knob 6 ping (saved as step): uChoice2.x, every beat, every two beats, every bar, every two bars.
//   Never more than three pings a second: at a fast tempo a ping waits for the next beat in step.
// Knob 7 from (saved as fall): uChoice2.y, the centre, a new place each ping, the bottom edge
//   (rings rise like a ship's sonar), or a turning beam (a sweep).
// Knob 8 doppler (saved as ink): uKnob2.z, the picture's own colours to strong red and blue shifts.
// Knob 9 hue: uKnob2.w, turns the light's colours once round the wheel.
// Follows the bar. Thauma's own maths.

// Where the ping on beat `idx` of the 64-beat round starts, in screen heights across and up (x runs 0..aspect).
vec2 sonarOrigin(int from, int idx, float asp) {
    if (from == 1) {
        return vec2(mix(0.18, 0.82, cellRandom(ivec2(idx, 3), 0x50A7u)) * asp,
                    mix(0.2, 0.8, cellRandom(ivec2(idx, 7), 0x50A7u)));
    }
    if (from == 2) return vec2(0.5 * asp, -0.12);
    return vec2(0.5 * asp, 0.5);
}

// How far the farthest corner of the screen lies from o.
float sonarFar(vec2 o, float asp) {
    vec2 f = max(abs(o), abs(vec2(asp, 1.0) - o));
    return length(f);
}

// A front's light at time x after it passed (x < 0: not yet there): a sharp rise, a quick tail
// that truly ends (a plain falling curve leaves a faint wash the screen's curve makes visible).
float sonarPulse(float x, float w) {
    float y = x / w;
    return x >= 0.0 ? exp(-y - 0.15 * y * y) : exp(-(y * y) / 0.09);
}

// The picture `ago` seconds back, read three times for its colour and its outline (light change
// toward the next pixel across and up), in linear light. An outline counts only where something
// is lit, so the faint grain of a near-black picture never glows.
vec3 sonarAt(vec2 uv, float ago, vec2 stepUv, out vec2 grad, out float lit) {
    vec3 c0 = ago < 0.004 ? texture(uPicture, uv).rgb : pastAny(uv, ago);
    vec3 cx = ago < 0.004 ? texture(uPicture, uv + vec2(stepUv.x, 0.0)).rgb : pastAny(uv + vec2(stepUv.x, 0.0), ago);
    vec3 cy = ago < 0.004 ? texture(uPicture, uv + vec2(0.0, stepUv.y)).rgb : pastAny(uv + vec2(0.0, stepUv.y), ago);
    float l0 = lum(toScreen(c0)), lx = lum(toScreen(cx)), ly = lum(toScreen(cy));
    grad = vec2(lx - l0, ly - l0);
    lit = smoothstep(0.06, 0.22, max(l0, max(lx, ly)));
    return c0;
}

// The lightness `seconds` ago from the one ring the caller chose (fast: the fast one; else the
// slow), nearest slice, so moments compared are averaged alike and a still picture reads still.
float sonarRingLum(vec2 uv, float seconds, bool fast) {
    if (fast) {
        int i = int(clamp(floor(seconds * uFastRate + 0.5), 0.0, float(max(uFastFilled - 1, 0))));
        return lum(toScreen(historySlice(uFast, uFastSlices, uFastHead, uv, i)));
    }
    int i = int(clamp(floor(seconds * uSlowRate + 0.5), 0.0, float(max(uSlowFilled - 1, 0))));
    return lum(toScreen(historySlice(uSlow, uSlowSlices, uSlowHead, uv, i)));
}

// The sweep's last two counted passes over a pixel. The beam turns at the spacing asked for
// (g0 beats a pass, so a changing tempo never changes its speed); only every m-th pass counts
// (m = g / g0, the doubling for the flash limit). Of the last two counted passes, the one on an
// even place of the doubled spacing is whole and the other weighs oddW. Gives their ages, in
// seconds: x for the even one, y for the other.
vec2 sonarSweepAges(float beats, float g0, float m, float beatSec, float phi) {
    float x = beats / g0 - phi;
    float n0 = floor(x);
    float nA = m * floor(n0 / m);  // the last counted pass
    float nB = nA - m;
    float aA = (x - nA) * g0 * beatSec, aB = (x - nB) * g0 * beatSec;
    bool aEven = mod(nA / m, 2.0) < 0.5;
    return aEven ? vec2(aA, aB) : vec2(aB, aA);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float a = uAmount;
    if (a <= 0.0) return base;
    float asp = uAspect;
    vec2 p = vec2(uv.x * asp, uv.y);
    vec3 bs = toScreen(base);
    float under = uKnob.w * uKnob.w;
    vec3 dark = base * under;
    float liveLit = smoothstep(0.06, 0.22, lum(bs));

    // (1) The ping clock, from the bar. The chosen spacing doubles until pings are at least 0.34 s
    // apart, so no place lights up more than three times a second. Every other ping on that
    // spacing fades in as the spacing widens from 0.34 to 0.42 s, so when a changing tempo crosses
    // the line where the spacing doubles, the extra pings are already gone and nothing jumps.
    float beatSec = max(uBarSeconds, 0.05) / 4.0;
    float beats = (uBarCount + uBarPhase) * 4.0;  // 0..64, round again every 16 bars
    int choice = clamp(uChoice2.x, 0, 3);
    float g = exp2(float(choice));
    for (int i = 0; i < 6; ++i)
        if (g * beatSec < 0.34 && g < 32.0) g *= 2.0;
    float I = g * beatSec;  // seconds between pings
    float oddW = smoothstep(0.34, 0.42, I);  // the weight of every other ping
    float k = floor(beats / g);
    float tau0 = (beats - k * g) * beatSec;  // seconds since the newest ping
    int perRound = int(64.0 / g);            // pings in the 16-bar round, always even
    int from = clamp(uChoice2.y, 0, 3);
    float speed = uKnob.x;
    // Seconds a ring takes to reach its end, from the spacing asked for (not the doubled one), so a
    // tempo crossing the doubling line never changes how fast the rings run: at most two pings.
    float Ic = exp2(float(choice)) * beatSec;
    float T = Ic * mix(2.0, 0.34, speed);
    float reachK = mix(0.15, 1.0, uKnob.y);
    float glowT = 0.12 * exp2(uDetail * 5.0);
    float nEcho = uKnob.z * 4.0;

    // (2) Every recent ping that has reached this pixel: when its ring passed, how strong it is out
    // here (rings weaken as they spread). The glow is the brightest ping's; the held picture is
    // that ping's. Rings from a new place each ping can cross a pixel close together, so a ping
    // that passes within 0.34 s after one already counted here is left out.
    float glow = 0.0, front = 0.0, echo = 0.0, lead = 0.0, age = -1.0;
    vec2 o = vec2(0.5 * asp, 0.5);
    float pulseW;
    if (from == 3) {
        // The sweep: beams turning round the centre, each pixel passed once a ping.
        float R = reachK * sonarFar(o, asp);
        vec2 dv = p - o;
        float d = length(dv);
        float arms = 1.0 + floor(uKnob.z * 3.0 + 0.5);
        float turn = atan(dv.y, dv.x + 1e-6) / kTurn;
        float curl = (speed - 0.5) * 3.0;
        float amp = (1.0 - smoothstep(0.8 * R, R, d)) * mix(1.0, 0.45, clamp(d / R, 0.0, 1.0));
        pulseW = max(0.02 * Ic, 0.01);
        if (amp > 0.0) {
            // The beam of the even pings, and of the pings between them (weighed by oddW).
            float g0 = exp2(float(choice));
            // Only the part of the beam's place past whole turns counts, so passes are counted by
            // their own time and the two sides of the angle's seam agree.
            vec2 ages = sonarSweepAges(beats, g0, g / g0, beatSec, fract(arms * turn + curl * d));
            float aEven = ages.x, aOdd = ages.y;
            float gE = exp(-aEven / glowT), gO = oddW * exp(-aOdd / glowT);
            age = gO > gE ? aOdd : aEven;
            glow = amp * max(gE, gO);
            front = amp * max(sonarPulse(aEven, pulseW), oddW * sonarPulse(aOdd, pulseW));
        }
    } else {
        pulseW = 0.009 / max(reachK, 0.15) * T;
        // From the oldest ping to the newest: each pass here is counted only if it comes at least
        // 0.34 s after the last one counted (with rings from one place that is every pass).
        // Six pings are looked at, so a ping has faded fully (by 2 Ieff after its pass) before it
        // leaves them. Ieff is the spacing the eye sees (the doubled one while every other ping is
        // faded out), so the fade does not jump when a changing tempo crosses the doubling line.
        // A new place is picked by the ping's beat in the round, so it stays put across that line.
        float Ieff = I * (2.0 - oddW);
        float last = -1.0;
        for (int j = 5; j >= 0; --j) {
            int idx = int(mod(k - float(j), float(perRound)));
            vec2 oj = sonarOrigin(from, int(mod((k - float(j)) * g, 64.0)), asp);
            float R = reachK * sonarFar(oj, asp);
            float d = length(p - oj);
            float t = tau0 + float(j) * I - d / R * T;
            if (d > R) continue;
            float amp = (1.0 - smoothstep(0.75 * R, R, d)) * mix(1.0, 0.4, d / R);
            float w = amp * (idx % 2 == 1 ? oddW : 1.0) * (1.0 - smoothstep(1.2 * Ieff, 2.0 * Ieff, t));
            if (t < 0.0) {
                if (j == 0) lead = w * sonarPulse(t, pulseW);
                continue;
            }
            if (w <= 0.0) continue;  // a ping not shown blocks nothing
            if (last >= 0.0 && last - t < 0.34) continue;
            last = t;
            float gl = w * exp(-t / glowT);
            if (gl >= glow) {
                glow = gl;
                age = t;
                o = oj;
            }
            front += w * sonarPulse(t, pulseW);
            for (int e = 1; e <= 4; ++e) {
                float ew = clamp(nEcho - float(e - 1), 0.0, 1.0) * pow(0.62, float(e));
                if (ew <= 0.0) break;
                echo += w * ew * sonarPulse(t - float(e) * 0.16 * Ic, 2.5 * pulseW);
            }
        }
    }

    if (age < 0.0 && lead <= 0.001) return fadeIn(base, dark, a);

    // (3) What the ring lit, as it was when the ring passed.
    vec2 stepUv = vec2(2.0 / (1080.0 * asp), 2.0 / 1080.0);
    vec2 grad;
    float ago = max(age, 0.0);
    float litHere;
    vec3 c = sonarAt(uv, ago, stepUv, grad, litHere);
    float edge = smoothstep(0.015, 0.16, length(grad)) * litHere;

    // (4) Doppler: which way the lit thing was moving along the ring's direction when the ring
    // passed. The light here is matched against the light a fifth of a second before, a little
    // nearer the ping's centre and a little farther out, all six reads from one ring (chosen by
    // the older moment, so a still picture reads still): matching the nearer place means it came
    // from there, moving away (red); matching the farther place, coming toward (blue). Sideways
    // movement shows no shift.
    float shift = 0.0;
    float dop = uKnob2.z;
    if (dop > 0.0 && litHere > 0.02 && (uFastFilled > 1 || uSlowFilled > 0)) {
        float fastReach = float(max(uFastFilled - 1, 0)) / max(uFastRate, 1.0);
        bool fast = uFastFilled > 1 && ago + 0.2 <= fastReach;
        vec2 rdir = normalize(p - o + vec2(1e-5, 0.0));
        vec2 rUv = vec2(rdir.x / asp, rdir.y);
        float now = sonarRingLum(uv, ago, fast);
        float then0 = sonarRingLum(uv, ago + 0.2, fast);
        float eIn = 0.0, eOut = 0.0;
        for (int i = 0; i < 2; ++i) {
            float dd = i == 0 ? 0.015 : 0.035;
            eIn += abs(now - sonarRingLum(uv - rUv * dd, ago + 0.2, fast));
            eOut += abs(now - sonarRingLum(uv + rUv * dd, ago + 0.2, fast));
        }
        float moved = smoothstep(0.02, 0.12, abs(now - then0));
        shift = clamp((eOut - eIn) / (eIn + eOut + 0.03), -1.0, 1.0) * moved * litHere;
    }

    // (5) The light: the live picture brightened, the held outlines in their own full colour.
    float top = maxChannel(c);
    vec3 hueOf = mix(vec3(0.75, 0.92, 1.0), c / max(top, 1e-4), smoothstep(0.0, 0.06, top));
    vec3 lab = linearToLab(hueOf);
    float hr = uKnob2.w * kTurn;
    mat2 turnHue = mat2(cos(hr), sin(hr), -sin(hr), cos(hr));
    lab.yz = turnHue * lab.yz;
    hueOf = max(labToLinear(lab), vec3(0.0));
    vec3 toneAway = vec3(1.0, 0.16, 0.08), toneNear = vec3(0.12, 0.42, 1.0);
    float sh = abs(shift) * dop;
    vec3 tone = shift > 0.0 ? toneAway : toneNear;
    vec3 ink = mix(hueOf, tone, clamp(sh * 1.6, 0.0, 1.0));
    // The area lit is the live picture (sharp), with the hue turn and the doppler shift; only the
    // outlines are held as the ring saw them, since the held pictures are smaller and a held area
    // reads as a blur. Dim flats (smoke, a near-black wash) stay dark, so the ping draws things.
    vec3 picLab = linearToLab(base);
    picLab.yz = turnHue * picLab.yz;
    vec3 picTurned = max(labToLinear(picLab), vec3(0.0));
    vec3 picLit = mix(picTurned, tone * maxChannel(base), clamp(sh * 1.3, 0.0, 1.0)) * 1.6 * (1.0 + sh) * (0.15 + 0.85 * liveLit);
    vec3 lit = picLit * (1.0 - 0.5 * edge) + ink * edge * (1.1 + 1.5 * sh);

    // The ring itself is a faint line where there is something to light; echo rings mostly catch
    // outlines, lifting the picture under them only a little (a thin band, never a flash).
    float ringLine = (0.12 * (front + lead) + 0.07 * echo) * liveLit;
    vec3 light = lit * (0.8 * glow + 1.3 * front + 0.3 * echo) + ink * ringLine;
    light += (0.6 * (front + lead) + 3.0 * echo) * edge * ink;
    vec3 full = addLight(dark, light * (1.0 - 0.6 * under));
    return fadeIn(base, full, a);
}
