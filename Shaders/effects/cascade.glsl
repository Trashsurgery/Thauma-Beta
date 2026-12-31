// Cascade (echo taps): several ghosts of the picture as it was a moment ago, laid over the
// present like a double exposure, at ages that bunch up near the present and spread going back
// (Fibonacci spacing 1, 2, 3, 5, scaled so the oldest lands on the reach), older ones fainter.
// Knob A reach: the oldest echo, 0.1 to 1 second from the fast history over the lower half of
// the knob, 1 to 8 seconds from the slow history over the upper half. Knob B echoes: 1 to 4,
// brought in one at a time, each fading in over the last quarter of its step while the others
// slide to their new places, so nothing pops. Knob C gate: centre off; towards the top only the
// bright past comes through, towards the bottom only the dark past, each ghost judged by its own
// lightness through a soft band so a moving edge never flickers. Knob D colour lag: up to 0.2
// seconds between a ghost's lightness and its colour (OkLab L from one moment, a and b from a
// little later), so moving edges fringe like colour arriving late on a worn tape.
// Every term is a real past picture scaled down and the blend never passes white, so it cannot
// flash. One echo with the gate off and no lag is Revenant's double exposure. Nothing persists.
// Knob 6 fan (flagship lift, 12 Nov 2026): each echo is read a step more zoomed in and turned than
// the one before it (up to a fifth more and 30 degrees a step at the top), so the echoes wind into a
// spiral about the middle; a turned echo fades out over its last 2% before the frame's edge, so no
// edge is dragged in. Knob 7 ghost hue: each echo's hue turned a step further round the wheel (a
// third of a turn a step at the top, so four echoes cover it). Both rest at 0, where every echo
// reads as it always did, pixel for pixel.
#define kCascadeBand (0.04 * exp2((uDetail - 0.5) * 4.0))  // half-width of the gate's soft band, in lightness

// The kth Fibonacci number past the repeated 1 (1, 2, 3, 5), and the same read at a count that is
// between whole numbers, so the spacing's scale slides as an echo joins.
float cascadeFib(float k) { return k <= 3.0 ? k : 3.0 + 2.0 * (k - 3.0); }

// Just above the middle of reach the ghosts cross from the fast memory to the slow one over this
// much of the knob, so reach has no jump at the middle (cascade-1); at the middle and below every
// ghost is read as it always was.
const float kCascadeCross = 0.03;

// A ghost: from the fast memory, the slow one (smooth in time, slowecho-1) or, just above the
// middle of reach, a blend of the two by `slow` (0 fast, 1 slow).
vec3 cascadePast(vec2 uv, float seconds, float slow) {
    if (slow >= 1.0) return pastSlowSmooth(uv, seconds);
    vec3 f = pastFast(uv, seconds);
    return slow > 0.0 ? mix(f, pastSlowSmooth(uv, seconds), slow) : f;
}

// A ghost's late colour, `seconds` ago. From the fast memory a moment older than it holds was
// clamped to its oldest picture, so the colour lag shrank to nothing as reach neared the middle
// (classic-second-1); past nine tenths of what it holds the slow memory takes over.
vec3 cascadeLate(vec2 uv, float seconds, float slow) {
    float held = float(max(uFastFilled - 1, 1)) / uFastRate;
    float late = max(slow, smoothstep(0.9 * held, held, seconds));
    return cascadePast(uv, seconds, late);
}

// Where echo k reads the past with the fan on: zoomed in by (1 + fan / 5) and turned by 30 degrees
// times fan, k - 1 times over (the first echo sits as it always did), about the middle.
vec2 cascadeFanAt(vec2 uv, float fan, int k) {
    float steps = float(k - 1);
    vec2 p = toPlane(uv) / pow(1.0 + 0.2 * fan, steps);
    return toUV(turn(p, radians(30.0) * fan * steps));
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float fan = uKnob2.x, hueStep = uKnob2.y * kTurn / 3.0;
    float slow = smoothstep(0.5, 0.5 + kCascadeCross, uKnob.x);
    float reach = uKnob.x > 0.5 ? mix(1.0, 8.0, (uKnob.x - 0.5) * 2.0) : mix(0.1, 1.0, uKnob.x * 2.0);

    // Echo k (2 to 4) is fully in from knob (k - 1) / 3 and fades in over the quarter step before it.
    float n = uKnob.y * 3.0;
    float count = 1.0;
    for (int k = 2; k <= 4; ++k) count += smoothstep(float(k) - 1.25, float(k) - 1.0, n);
    // The spacing's scale follows the count smoothly, so when an echo joins the others slide
    // rather than jump; with a whole number of echoes the oldest sits exactly at the reach.
    float scale = cascadeFib(count);

    float gate = uKnob.z * 2.0 - 1.0;
    float lag = uKnob.w * 0.2;
    vec3 sum = vec3(0.0);
    float weight = 0.0;
    for (int k = 1; k <= 4; ++k) {
        float fade = k == 1 ? 1.0 : smoothstep(float(k) - 1.25, float(k) - 1.0, n);
        if (fade <= 0.0) continue;
        float age = reach * cascadeFib(float(k)) / scale;
        vec2 at = uv;
        float inFrame = 1.0;
        if (fan > 0.0 && k > 1) {
            at = cascadeFanAt(uv, fan, k);
            vec2 edge = smoothstep(vec2(0.0), vec2(0.02), min(at, 1.0 - at));
            inFrame = edge.x * edge.y;  // the echo's weight stays, so a faded echo leaves a gap, never a brighter rest
            at = clamp(at, 0.0, 1.0);
        }
        vec3 ghost = cascadePast(at, age, slow);
        if (lag > 0.0) {
            vec3 lab = linearToLab(ghost);
            lab.yz = linearToLab(cascadeLate(at, age + lag, slow)).yz;
            ghost = labToLinear(lab);
        }
        if (hueStep > 0.0 && k > 1) ghost = turnHue(ghost, hueStep * float(k - 1));
        float g = 1.0;
        if (gate != 0.0) {
            // The ghost's own lightness (the cube root of its luminance, OkLab's scale for greys).
            float light = min(pow(max(lum(ghost), 0.0), 1.0 / 3.0), 1.0);
            if (gate > 0.0) {
                float t = kCascadeBand + gate * 0.85;  // at the top only lightness above 0.93 passes
                g = smoothstep(t - kCascadeBand, t + kCascadeBand, light);
            } else {
                float t = 1.0 + kCascadeBand + gate * 0.85;  // at the bottom only lightness below 0.15 passes
                g = 1.0 - smoothstep(t - kCascadeBand, t + kCascadeBand, light);
            }
        }
        float w = fade * max(1.0 - float(k) / (count + 1.0), 0.0);  // older echoes fainter
        sum += w * inFrame * g * ghost;
        weight += w;
    }
    vec3 echo = sum / max(weight, 1e-4);
    vec3 exposed = base + echo * max(vec3(1.0) - base, vec3(0.0));
    return fadeIn(base, exposed, uAmount);
}
