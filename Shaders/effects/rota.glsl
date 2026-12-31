// Rota (a duty rota for colours): the picture's colours are sorted into six families (red, yellow,
// green, cyan, blue, magenta) and only some are on duty at a time, in full colour; the rest rest,
// sunk towards grey. Duty passes slowly and fairly round the six on the rota, crossfading; in the
// step modes it hops from one family to the next on the beat (up, down, up and down, or at
// random), so the colours play an arpeggio to the tempo, each hop a quick tenth-of-a-second fade,
// never a cut. A pixel between two families belongs partly to both, so no colour is cut hard;
// greys have no family and stay as they are. No hue is ever changed: Cycle turns every hue, Rota
// gives each family a turn. Knob A pace (rota: still, to a family every 2 seconds) or step (steps:
// a quarter, half, one or two beats, longer when the tempo is too fast to keep hops under two and
// a half a second), knob B width (one to four families on duty), knob C rest (resting colours only
// greyed, to greyed and halved), knob D mode (rota, step up, step down, step up and down, step
// random). The amount fades it in. Thauma's own maths (hue families with a gain for each that
// moves on a slow rota or on the beat).
#define kRotaFade (0.1 * exp2((uDetail - 0.5) * 3.0))     // a step's crossfade, in seconds
const float kRotaQuickest = 0.4; // the shortest step, in seconds

vec3 rotaHsv(vec3 c) {
    float hi = maxChannel(c);
    float lo = min(c.r, min(c.g, c.b));
    float d = hi - lo;
    float h = 0.0;
    if (d > 1e-5) {
        if (hi == c.r) h = mod((c.g - c.b) / d, 6.0);
        else if (hi == c.g) h = (c.b - c.r) / d + 2.0;
        else h = (c.r - c.g) / d + 4.0;
    }
    return vec3(h, hi > 1e-5 ? d / hi : 0.0, hi);  // hue in families 0..6
}

// How far a family `k` is on duty with the window `width` families wide centred on `centre`.
float rotaDuty(float k, float centre, float width) {
    float d = abs(k - centre);
    d = min(d, 6.0 - d);
    return smoothstep(0.0, 1.0, clamp(0.5 * width + 0.5 - d, 0.0, 1.0));
}

// How far the pixel's hue `h` is on duty: its share in each family times that family's duty.
float rotaGain(float h, float centre, float width) {
    float g = 0.0;
    for (int k = 0; k < 6; ++k) {
        float d = abs(h - float(k));
        d = min(d, 6.0 - d);
        g += max(0.0, 1.0 - d) * rotaDuty(float(k), centre, width);
    }
    return min(g, 1.0);
}

// The family at the centre of step `n` in mode `mode` (1 up, 2 down, 3 up and down, 4 random).
float rotaStep(float n, int mode) {
    if (mode == 1) return mod(n, 6.0);
    if (mode == 2) return mod(-n, 6.0);
    if (mode == 3) {
        float t = mod(n, 10.0);
        return t <= 5.0 ? t : 10.0 - t;
    }
    return floor(stepRandom(n, 1024.0, 0, 0x524f5441u) * 6.0);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec3 hsv = rotaHsv(base);
    float width = 1.0 + 3.0 * uKnob.y;
    int mode = uChoice.w;
    float g;
    if (mode == 0) {
        g = rotaGain(hsv.x, uPhase, width);
    } else {
        const float kBeats[4] = float[4](0.25, 0.5, 1.0, 2.0);
        float beatSeconds = uBarSeconds / 4.0;
        float stepBeats = kBeats[min(int(uKnob.x * 4.0), 3)];
        for (int i = 0; i < 3; ++i)
            if (stepBeats * beatSeconds < kRotaQuickest) stepBeats *= 2.0;
        float beats = (uBarCount + uBarPhase) * 4.0;  // 0..64, round again
        float n = floor(beats / stepBeats);
        float into = (beats - n * stepBeats) * beatSeconds;  // seconds into this step
        float w = clamp(into / kRotaFade, 0.0, 1.0);
        float steps = 64.0 / stepBeats;  // a whole number: the beat count wraps at 64
        float before = rotaGain(hsv.x, rotaStep(mod(n - 1.0, steps), mode), width);
        float now = rotaGain(hsv.x, rotaStep(n, mode), width);
        g = mix(before, now, w);
    }
    // Knob 6 Place (effect upgrades train G, 13 Nov 2026): which part of the screen the rota plays
    // on. The whole screen in the middle; to the right the left half rests (every colour there off
    // duty) and the rota plays on the right half; to the left the other way round. The split is soft
    // over a tenth of the screen's height. (A first cut used a disc in the middle, which on the
    // still card held only greys, so its left end read 0.0016 against the middle.)
    if (abs(uKnob2.x - 0.5) > 1e-4) {
        float side = smoothstep(-0.05, 0.05, toPlane(uv).x);  // 0 on the left half, 1 on the right
        float off = uKnob2.x > 0.5 ? (uKnob2.x - 0.5) * 2.0 * (1.0 - side) : (0.5 - uKnob2.x) * 2.0 * side;
        g = mix(g, 0.0, off);
    }
    g = mix(1.0, g, smoothstep(0.05, 0.3, hsv.y));  // greys have no family: they stay
    float l = lum(base);
    vec3 resting = mix(vec3(l), base, 0.15) * (1.0 - 0.5 * uKnob.z);
    // Knob 7 Rest Look: what the resting colours look like. The old grey in the middle; to the left
    // they sink to black (a dark stage round the colours on duty); to the right they are bleached
    // pale, lifted toward white.
    if (uKnob2.y < 0.5 - 1e-4) resting *= 1.0 - (0.5 - uKnob2.y) * 2.0;
    else if (uKnob2.y > 0.5 + 1e-4) resting = mix(resting, vec3(0.6 + 0.4 * l), (uKnob2.y - 0.5) * 2.0);
    vec3 full = mix(resting, base, g) + 0.1 * g * base;
    return fadeIn(base, full, uAmount);
}
