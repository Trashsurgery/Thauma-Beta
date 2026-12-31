// Surge (Time): only new light shows. What has just lit up blows out into a few flat bright planes
// of its own colour; what stays the same sinks to near black, keeping a faint copy of the picture
// so the frame is never empty. Thauma's own (5 Nov 2026): the relative rise, now against a while
// ago. Now is the mean of the six newest slices of the half-size ring; a while ago is the
// brightest of six slices around the delay, read from the same ring on the same small spread, so
// a still sharp edge is exactly as soft now as it was then and never reads as new light, and a
// grain speck that was there then is never beaten by now.
// rise = now / max(then, floor) - 1 - deadZone - half the spread among now's six (grain and
// flicker in the newest pictures raise the bar), kept where above zero. The strength is
// x / (1 + x) with x = gain * rise^2 / (rise + 0.25): a soft start, so a faint rise in grain gives
// a dim speck rather than a full plane, and a slow ceiling, so small and large rises land on
// different planes and the Levels control shows inside a lit shape. Then it is stepped into planes
// with eased edges, so a plane's border slides rather than flickers. New light that covers a wide
// area (a cut between clips, one part of a split layout or a letterboxed or bordered clip
// changing, the lights coming up) is held under a low ceiling, so it gives a dim wash of the new
// picture rather than a flash, while light that only moved (a turning or passing thing, however
// big) lights fully: see the guard below.
// Knob A delay (0.1 to 1 s), knob B gain, knob C floor (the divisor's least and a dead zone: low
// lets the dark parts fizz into soft specks, high keeps them calm), knob D colour (white-hot planes
// to the picture's own hue at full saturation). The fifth control, Levels, sets how many planes
// (2 to 8, crossfading between whole counts so it turns smoothly) and how far up them a rise
// reaches: low gives two deep flat tones for only the strongest rises, high gives eight finer
// planes that fainter rises reach too.

// The picture's own hue at full saturation: its least channel taken out and its greatest made 1;
// colours near grey stay near white, so nothing grey turns a random hue.
vec3 surgeHue(vec3 c) {
    float hi = maxChannel(c), lo = min(c.r, min(c.g, c.b));
    float spread = hi - lo;
    vec3 pure = (c - lo) / max(spread, 1e-4);
    return mix(vec3(1.0), pure, smoothstep(0.03, 0.25, spread / max(hi, 1e-3)));
}

// Steps 0..1 into `levels` planes, each step eased over `ease` either side of its middle (a quarter
// at the middle Levels), so a pixel near a step
// in noisy footage shades between two planes rather than flipping from one to the other.
float surgePlanes(float x, float levels, float ease) {
    float s = x * levels;
    float n = floor(s);
    return min((n + smoothstep(0.5 - ease, 0.5 + ease, s - n)) / levels, 1.0);
}

// The fast ring's layer for a slice `ago` slices back: the oldest there is until the ring has
// filled (the ring takes this frame's slice before the effect runs, so there is always one).
float surgeLayer(int ago) {
    int layer = uFastHead - clamp(ago, 0, max(uFastFilled - 1, 0));
    return float(layer - uFastSlices * int(floor(float(layer) / float(uFastSlices))));
}

// Four diagonal steps of half a ring texel round the pixel: each read takes the mean of the
// texels about it.
const vec2 kSurgeCorner[4] = vec2[4](vec2(0.5, 0.5), vec2(-0.5, -0.5), vec2(-0.5, 0.5), vec2(0.5, -0.5));

// The strength a wide new rise is held to: low enough that a cut gives only a dim wash of the new
// picture in its lowest planes, high enough that the frame never goes dead while the cut passes.
const float kSurgeCeiling = 0.3;

// The strength of the rise of `now` above `then` (see the top).
float surgeStrength(vec3 now, vec3 nowTop, vec3 then, float floorLight, float deadZone, float gain) {
    vec3 below = max(then, vec3(floorLight));
    float jitter = maxChannel((nowTop - now) / below);
    float r = max(maxChannel(min(now, vec3(16.0)) / below) - 1.0 - deadZone - 0.5 * jitter, 0.0);
    float x = gain * r * r / (r + 0.25);
    return x / (1.0 + x);
}

// The guard. It asks two things of a pixel whose light rose past the ceiling. Wide: four pairs of
// taps a fixed way off (across, up and down, and both diagonals, reaching about half the frame's
// height across and a quarter of it up and down); a pair counts when either of its taps also holds
// new light, so inside a region cut along a straight side, one of every pair lies inside, and
// three pairs of four are asked for, so a region's corner holds too. New, not moved: light that
// moved (a turning flower, a passing car) has a colour the picture already had nearby a while ago,
// so a tap's light now, and the pixel's, is new only if it is unlike every colour the taps and the
// pixel had then (the pixel's must be unlike all but one, so one stray match does not undo a cut).
// Colours are compared as hue and light on a log scale; hue counts only where the light is
// clear of the dark, so grain in dark parts never reads as new colour. A pair's first tap is the
// one towards the frame's middle, and the second is read only when the first is not new; the
// guard stops as soon as the answer is known.

// A colour's key: its hue (the colour over its greatest channel) and its light on a log scale.
vec4 surgeKey(vec3 c) {
    float m = max(maxChannel(c), 0.1);
    return vec4(c / m, log2(m));
}

// How far apart two keys are: about 1 where the hue differs by a sixth or the light by a factor
// of two. Hue counts only where both colours are above a dim grey.
float surgeApart(vec4 a, vec4 b) {
    return max(maxChannel(abs(a.rgb - b.rgb)) * 5.5 * smoothstep(-3.3, -2.0, min(a.w, b.w)), abs(a.w - b.w));
}

// One tap at `q`, read where four ring texels meet (their mean, so grain counts for half): its
// colour then joins `seen` at `slot`, and the result is how new its colour now is (0 seen, 1 new).
float surgeTap(vec2 q, vec2 texel, float nowLayer, float thenLayer, inout vec4 seen[9], int slot) {
    q = (floor(clamp(q, 0.0, 1.0) / texel - 0.5) + 1.0) * texel;
    vec4 n = surgeKey(max(textureLod(uFast, vec3(q, nowLayer), 0.0).rgb, vec3(0.0)));
    vec4 t = surgeKey(max(textureLod(uFast, vec3(q, thenLayer), 0.0).rgb, vec3(0.0)));
    seen[slot] = t;
    float d = surgeApart(n, t);
    if (d > 0.8)
        for (int j = 0; j < 9; ++j) d = min(d, surgeApart(n, seen[j]));
    return smoothstep(0.8, 1.5, d);
}

// A pair of taps either side of the pixel, the one towards the frame's middle first.
float surgePair(vec2 uv, vec2 off, vec2 texel, float nowLayer, float thenLayer, inout vec4 seen[9], int slot) {
    off *= dot(off, vec2(0.5) - uv) >= 0.0 ? 1.0 : -1.0;
    float best = surgeTap(uv + off, texel, nowLayer, thenLayer, seen, slot);
    if (best < 0.99) best = max(best, surgeTap(uv - off, texel, nowLayer, thenLayer, seen, slot + 1));
    return best;
}

// How much of a rise at `uv` to hold (0 none, 1 all the way down to the ceiling).
float surgeHold(vec2 uv, vec3 now, vec3 then, vec2 texel, float nowLayer, float thenLayer) {
    vec4 seen[9];
    seen[0] = surgeKey(max(then, vec3(0.0)));
    for (int j = 1; j < 9; ++j) seen[j] = vec4(100.0);
    vec2 across = vec2(0.55 / uAspect, 0.0), upDown = vec2(0.0, 0.28), diagonal = vec2(0.39 / uAspect, 0.2);
    float wide = surgePair(uv, across, texel, nowLayer, thenLayer, seen, 1);
    wide += surgePair(uv, upDown, texel, nowLayer, thenLayer, seen, 3);
    if (wide < 0.5) return 0.0;
    wide += surgePair(uv, diagonal, texel, nowLayer, thenLayer, seen, 5);
    if (wide < 1.5) return 0.0;
    if (wide < 2.99) wide += surgePair(uv, diagonal * vec2(1.0, -1.0), texel, nowLayer, thenLayer, seen, 7);
    if (wide <= 2.5) return 0.0;
    // The pixel's own light: its distance to the second nearest colour seen.
    vec4 here = surgeKey(now);
    float nearest = 1e9, second = 1e9;
    for (int j = 0; j < 9; ++j) {
        float d = surgeApart(here, seen[j]);
        second = max(nearest, min(second, d));
        nearest = min(nearest, d);
    }
    return min(1.25 * smoothstep(2.5, 2.95, wide) * smoothstep(1.0, 1.6, second), 1.0);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec2 ringTexel = 1.0 / vec2(textureSize(uFast, 0).xy);

    // First a quick look: the newest slice against the one at the delay. Where that already
    // rises past the ceiling, the guard below asks whether the rise is wide.
    float delay = mix(0.1, 1.0, uKnob.x);
    int far = int(delay * uFastRate + 0.5);
    int first = clamp(far - 3, 6, max(uFastSlices - 6, 6));
    float floorLight = mix(0.02, 0.15, uKnob.z);
    float deadZone = mix(0.2, 0.6, uKnob.z);
    float gain = mix(1.0, 9.0, uKnob.y * sqrt(uKnob.y));
    vec3 now = max(texture(uFast, vec3(uv + ringTexel * kSurgeCorner[0], surgeLayer(0))).rgb, vec3(0.0));
    vec3 then = texture(uFast, vec3(uv + ringTexel * kSurgeCorner[3], surgeLayer(first + 3))).rgb;
    float strength = surgeStrength(now, now, then, floorLight, deadZone, gain);

    // The guard (see above), only where the quick look already rises past the ceiling.
    float hold = 0.0;
    if (strength > kSurgeCeiling)
        hold = surgeHold(uv, now, then, ringTexel, surgeLayer(0), surgeLayer(first + 3));

    // Unless the rise is wholly held (the quick look is enough for that), the full measure. Now:
    // the six newest slices, each read on its own corner, with how far the brightest of them
    // stands above their mean. A while ago: the brightest of six slices in a row around the
    // delay, kept inside the ring and older than now's six, read on the same corners as now so
    // both are equally soft.
    if (hold < 0.999) {
        vec3 nowTop = now;
        for (int k = 1; k < 6; ++k) {
            vec3 s = max(texture(uFast, vec3(uv + ringTexel * kSurgeCorner[k & 3], surgeLayer(k))).rgb, vec3(0.0));
            now += s;
            nowTop = max(nowTop, s);
        }
        now /= 6.0;
        for (int k = 0; k < 6; ++k)
            if (k != 3)
                then = max(then, texture(uFast, vec3(uv + ringTexel * kSurgeCorner[k & 3], surgeLayer(first + k))).rgb);
        strength = surgeStrength(now, nowTop, then, floorLight, deadZone, gain);
    }
    // Levels: below the middle the strength is squared on the way down (only strong rises reach
    // the top), above it raised towards a 0.87 power (fainter rises climb into the lower planes);
    // at the middle it is left as it is. Then the wide-area hold.
    float level = clamp(uDetail, 0.0, 1.0);
    float fewer = max(1.0 - 2.0 * level, 0.0), more = max(2.0 * level - 1.0, 0.0);
    strength = pow(strength, exp2(fewer - 0.2 * more));
    strength = min(strength, mix(1.0, kSurgeCeiling, hold));

    // Planes: a soft threshold first, so a faint rise stays dark, then the steps; the plane count
    // crossfades between its two nearest whole numbers. With few planes each step is wide, so its
    // edge is eased over more of it (grain near a step shades rather than flips).
    float count = mix(2.0, 8.0, level);
    float lo = floor(count);
    float ease = 0.25 + 0.22 * fewer;
    float lit = smoothstep(0.05, 0.4, strength);
    float plane = mix(surgePlanes(strength, lo, ease), surgePlanes(strength, lo + 1.0, ease), count - lo) * lit;
    plane = max(plane, lit / count);

    // White-hot keeps the hue in its lower planes and whitens towards the top one, so even the
    // lowest plane reads as coloured light, never a grey slab. Light grows as the plane squared,
    // so the steps between planes stay plain to see.
    vec3 hue = surgeHue(now);
    vec3 tint = mix(mix(hue, vec3(1.0), smoothstep(0.45, 1.0, plane)), hue, uKnob.w);
    vec3 light = tint * (1.25 * plane * plane);
    vec3 still = 0.04 * max(base, vec3(0.0));  // a faint copy: still white sits near a fifth grey
    vec3 result = addLight(still, light);
    return fadeIn(base, result, uAmount);
}
