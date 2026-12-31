// Waterfall (the eye's motion aftereffect): while the picture moves, nothing shows; the effect only
// learns how each part of it moves. When the movement stops (a freeze, a held frame, a cut to a
// still), the still picture creeps the other way, slowing to a halt over a few seconds, as the rocks
// beside a waterfall seem to crawl upward after staring at it. Each region remembers its own
// motion: the keep measures it locally (a least-squares fit of the picture's slopes against its
// change since the last frame over a small window, as the Measures part does for the whole picture),
// learns it over the adapt time while the region moves, lets it fade over the decay time once still,
// and builds the creep from it as an offset that also fades. Knob A adapt time (1 to 10 seconds),
// knob B decay (1 to 8 seconds), knob C strength (how fast the creep runs, 0 to 9 times a tenth of
// the learned speed; 0 to 3 before 1.1, look format 19 takes an older look's place to a third), knob D softness (the creeping parts read softer, toward the blur's second
// halving). The amount fades it in. Thauma's own maths (the motion aftereffect as an adapted flow
// that decays; Lucas and Kanade's least squares for the local flow).
//
// The kept picture, at half size: RG the learned motion (screen heights a second, across and up)
// times how adapted the region is, BA the creep's offset (screen heights). Leaks: both fade, the
// learned motion over the decay once still, the offset over the decay always and quickly while
// the region moves again.
const float kWaterfallSlow = 0.3;      // the creep at strength 1, of the learned speed
const float kWaterfallMostSpeed = 2.0; // the local motion is held to this, screen heights a second
// The most the creep may carry, screen heights, by the fifth control (Creep Limit): 0.02 at the
// left, so its lower half bites at ordinary strengths, 0.15 at its middle as before, 0.3 at the top
// (waterfall-2, 12 Nov 2026).
#define kWaterfallMostCreep (uDetail < 0.5 ? 0.15 * pow(7.5, (uDetail - 0.5) * 2.0) : 0.15 * exp2((uDetail - 0.5) * 2.0))

float wfLight(vec3 c) { float l = lum(c); return l / (1.0 + l); }

// Freeze (knob 6, set B, 15 Nov 2026): the illusion shows only when moving footage stops dead, so
// the effect can stop it itself. Off its middle the picture is held still for a moment on the bar
// (the picture at the hold's start, from the history) and the creep runs over the held picture:
// every 4 bars just off the middle, every 2 further out, every bar at the end. To the right the hold
// leads into the downbeat and lets go on it (the music lands, the picture runs on); to the left it
// starts on the downbeat. A hold lasts half the time between holds, at most a second and a half (the
// history's reach), and fades out over a few frames (it starts from the picture of that moment, so it needs no fade in), so it lands at most one cut a bar (at
// 300 beats a minute, 1.25 a second). Returns how much is held (0 to 1) and, in `since`, how long
// the hold has lasted. Nothing at the middle.
float waterfallHold(out float since) {
    since = 0.0;
    float fz = (uKnob2.x - 0.5) * 2.0;
    if (fz == 0.0) return 0.0;
    float m = abs(fz);
    float every = m < 1.0 / 3.0 ? 4.0 : (m < 2.0 / 3.0 ? 2.0 : 1.0);
    float bar = max(uBarSeconds, 1e-3);
    float holdBars = min(0.5 * every, 1.5 / bar);
    float t = mod(uBarCount + uBarPhase, every) - (fz > 0.0 ? every - holdBars : 0.0);
    if (t < 0.0 || t >= holdBars) return 0.0;
    since = t * bar;
    float lasts = holdBars * bar;
    // No fade in: the hold starts from the picture of that moment, so it cannot jump (and with the bar
    // clock standing on a downbeat the left side holds at once, so the knob shows even then).
    return 1.0 - smoothstep(lasts - 0.12, lasts, since);
}

// The region's motion since the last frame (screen heights a second, across and up), how sure
// that is (0 where the picture is flat, so no motion can be seen) and how much the region changed
// (the mean change of its pressed lightness in a 60th of a second). Both frames from the history,
// so they are taken alike: its newest picture and the picture before that one, which lies
// uFastStep slices back (at 30 frames a second each frame is written twice, so the newest two
// slices are one picture) and was taken uFastStepSeconds earlier, the real time the change is
// divided by. A three by three grid of each, two kept texels apart (one read each; until the
// history holds two pictures, the last is this one, so nothing is seen to move). Each of the four
// squares of the grid gives its slopes (of the two frames' mean) and its change; the least
// squares over the four is the motion.
vec4 waterfallFlow(vec2 uv) {
    int last = clamp(uFastStep, 0, max(uFastFilled - 1, 0));
    float perSecond = 1.0 / max(uFastStepSeconds, 1e-3);
    vec2 h = 2.0 * uKeepTexel;
    float now[9], was[9];
    for (int j = 0; j < 3; ++j)
        for (int i = 0; i < 3; ++i) {
            vec2 at = uv + vec2(i - 1, j - 1) * h;
            now[j * 3 + i] = wfLight(historySlice(uFast, uFastSlices, uFastHead, at, 0));
            was[j * 3 + i] = wfLight(historySlice(uFast, uFastSlices, uFastHead, at, last));
        }
    float sxx = 0.0, sxy = 0.0, syy = 0.0, sxt = 0.0, syt = 0.0, change = 0.0;
    // A square's sides, in screen heights. A kept texel is square, so the grid's squares are as
    // wide as they are high whatever the picture's shape.
    float across = h.y * 2.0, up = h.y * 2.0;
    for (int j = 0; j < 2; ++j)
        for (int i = 0; i < 2; ++i) {
            int a = j * 3 + i, b = a + 1, c = a + 3, d = a + 4;  // its corners
            float gx = 0.5 * ((now[b] + now[d] - now[a] - now[c]) + (was[b] + was[d] - was[a] - was[c])) / across;
            float gy = 0.5 * ((now[c] + now[d] - now[a] - now[b]) + (was[c] + was[d] - was[a] - was[b])) / up;
            float dt4 = (now[a] + now[b] + now[c] + now[d]) - (was[a] + was[b] + was[c] + was[d]);
            float gt = 0.25 * dt4 * perSecond;  // a second's change
            sxx += gx * gx; sxy += gx * gy; syy += gy * gy;
            sxt += gx * gt; syt += gy * gt;
            change += 0.25 * abs(dt4);
        }
    const float reg = 0.25;  // a flat region gives no motion rather than noise
    float det = (sxx + reg) * (syy + reg) - sxy * sxy;
    vec2 v = -vec2((syy + reg) * sxt - sxy * syt, (sxx + reg) * syt - sxy * sxt) / det;
    float len = length(v);
    if (len > kWaterfallMostSpeed) v *= kWaterfallMostSpeed / len;
    return vec4(v, smoothstep(0.5, 4.0, sxx + syy), change / 4.0 * perSecond / 60.0);
}

vec4 keepStart(vec2 uv) { return vec4(0.0); }

// The kept picture spread a little over its neighbours each frame, so the learned motion and the
// creep are smooth fields (a region drifts as one) and not a texel's own noisy guess. By the
// frame's time (half way to the neighbours' mean in a 60th of a second), so it spreads as far in
// a second at every frame rate.
vec4 waterfallKept(vec2 uv, float reach) {
    vec2 h = reach * uKeepTexel;
    vec4 round_ = texture(uKeep, uv + vec2(h.x, 0.0)) + texture(uKeep, uv - vec2(h.x, 0.0)) +
                  texture(uKeep, uv + vec2(0.0, h.y)) + texture(uKeep, uv - vec2(0.0, h.y));
    return mix(texture(uKeep, uv), 0.25 * round_, min(1.0, 30.0 * uKeepDt));
}

vec4 keepStep(vec2 uv) {
    vec4 k = waterfallKept(uv, 1.5);
    vec2 learned = k.xy, creep = k.zw;
    vec4 f = waterfallFlow(uv);
    float dt = uKeepDt;
    float adapt = mix(1.0, 10.0, uKnob.x), decay = mix(1.0, 8.0, uKnob.y);
    // Moving: the region's lightness changes by more than a thousandth in a 60th of a second, or it moves at
    // more than a fifth of what it learned.
    float seen = f.z;
    float moving = max(smoothstep(0.0005, 0.002, f.w), seen * smoothstep(0.5, 1.0, length(f.xy) / max(0.05, 0.2 * length(learned))));
    // While Freeze holds the picture (set B), the region is still: nothing is learned and the creep runs.
    float heldFor;
    float held = waterfallHold(heldFor);
    if (held > 0.0) moving *= 1.0 - held;
    // Learn where the motion can be seen; fade once still.
    learned += (f.xy - learned) * min(1.0, dt / adapt) * moving * seen;
    learned *= 1.0 - min(1.0, dt / decay) * (1.0 - moving);
    // The creep runs against what was learned while still, and fades: over the decay, and in a
    // fifth of a second once the region moves again.
    // Only where the picture has detail: a flat region shows no creep, and a creep built there
    // would carry the detail beside it in from far away.
    creep += -learned * kWaterfallSlow * 9.0 * uKnob.z * dt * (1.0 - moving) * seen;
    creep *= 1.0 - min(1.0, dt / decay);
    creep *= 1.0 - min(1.0, dt / 0.2) * moving;
    float cl = length(creep);
    if (cl > kWaterfallMostCreep) creep *= kWaterfallMostCreep / cl;
    return vec4(learned, creep);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec2 creep = texture(uKeep, uv).zw;  // already spread over its neighbours each frame
    vec2 at = toUV(toPlane(uv) - creep);
    vec3 c = mirrored(at);
    // Freeze (set B): the held picture, crept the same way.
    float since;
    float held = waterfallHold(since);
    if (held > 0.0) c = mix(c, pastAny(1.0 - abs(1.0 - mod(at, 2.0)), since), held);
    // Softer where it creeps, toward the blur's second halving.
    float soft = uKnob.w * smoothstep(0.0, 0.02, length(creep));
    if (soft > 0.0) c = mix(c, blurPicture(1, 1.0 - abs(1.0 - mod(at, 2.0))), soft);
    return fadeIn(base, c, uAmount);
}
