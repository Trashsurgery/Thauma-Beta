// Sundog (ice halo): every bright light in the picture gets a thin ring at a fixed distance, red
// on its inside edge and blue outside, and two bright "dogs" on the ring to its left and right, as
// the low sun does through ice crystals. Not a glow and not a streak: a drawn ring, the same size
// round every light. Each pixel asks whether there is a light at the ring's distance from it, in
// any direction. A first look round 16 directions on a very soft picture finds the two directions
// where most light lies (never side by side); each is then searched finely (four directions across
// its share of the circle, at two distances a little apart for the ring's red and blue edges) on
// a sharp picture, so the ring is whole, thin and its colours stay apart. At first only lights
// that are points get a ring: a line or a broad bright area (lit round it on some side) gets none.
// Where the light found lies level with the pixel, the ring grows the dogs. A direction is searched
// finely only if the first look found light there that stands out from the directions either side
// (or, once broad lights ring, enough light for one), so skies and dark parts cost little. Knob A
// ring size (5% to 30% of the screen's height), knob B dogs, knob C colour (a white ring, to a
// full rainbow edge), knob D lights (points only, to every bright light: lines and bright areas
// then ring too, as a broad halo). The amount fades it in. Thauma's own maths (the 22-degree halo and parhelia, drawn as a
// fixed ring-and-dogs stamp round every light).
const int kSundogLook = 16;      // directions of the first look round
const int kSundogPicks = 2;      // directions searched finely
const float kSundogApart = 0.06; // how far round a light is looked at to tell a point, in screen heights
#define kSundogLevel (mix(0.3, 0.9, uDetail))  // lightness a light must pass
const float kSundogFaint = 0.01; // a first-look direction this dim on the soft picture holds no light worth a ring
const float kSundogPeak = 0.008; // how far a first-look direction must stand above those two either side to hold a light
const float kSundogBroad = 0.15; // how bright a first-look direction must be to hold a broad light
const float kSundogShare = 0.4;  // the second direction is searched only if it holds this share of the first's light

// The halved picture whose softness is nearest `sigma` pixels of this picture (by ratio), found
// once. Each stage below then runs with that picture handed in whole, so the reads inside a loop
// never choose among the five pictures one by one.
// The top picture counts at the softness the engine blurred it to (uBlurWide), not its halving
// alone: it is blurred on to 48 pixels or more (effects review repair 9, sundog-1, lowsun-1, 12 Nov 2026).
int sundogLevelFor(float sigma) {
    int n = 0;
    for (int k = 1; k <= 4; ++k)
        if (k <= uBlurTop && (k == uBlurTop ? uBlurWide : uBlurSigma[k]) * uBlurSigma[k - 1] <= sigma * sigma) n = k;
    return n;
}

// How much light there is at `uv`: what passes the level, in lightness.
float sundogLight(sampler2D level, vec2 uv) {
    if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) return 0.0;
    float l = pow(lum(texture(level, uv).rgb), 1.0 / 3.0);
    return min(max(0.0, l - kSundogLevel) * 3.0, 1.5);
}

// The first look round the pixel at the ring's distance, on a soft picture: the brightest
// direction, and every direction's light.
int sundogLook(sampler2D level, vec2 uv, vec2 step_, float gap, out float look[kSundogLook]) {
    int first = 0;
    for (int k = 0; k < kSundogLook; ++k) {
        float t = float(k) * gap;
        look[k] = lum(texture(level, uv + vec2(cos(t), sin(t)) * step_).rgb);
        if (look[k] > look[first]) first = k;
    }
    return first;
}

// The fine look across one picked direction's share of the circle, on a sharp picture: four
// directions at two distances a little apart (the ring's red inside, its blue outside, green
// between them). Gives the light found, how much of it, the direction it lies in, and across how
// many of the four directions it reaches (from the first to the last lit at a third of the most).
vec3 sundogFine(sampler2D level, vec2 uv, vec2 step_, float t0, float gap, float spread, out float lit, out float litAt,
                out float reach) {
    vec3 sum = vec3(0.0);
    lit = 0.0;
    litAt = 0.0;
    float each[4];
    for (int j = 0; j < 4; ++j) {
        float t = t0 + (float(j) - 1.5) * gap / 3.0;  // from half a share back to half a share on
        vec2 dir = vec2(cos(t), sin(t)) * step_;
        float inside = sundogLight(level, uv + dir * (1.0 - 0.5 * spread));
        float outside = sundogLight(level, uv + dir * (1.0 + 0.5 * spread));
        vec3 r = vec3(inside, 0.5 * (inside + outside), outside);
        sum += r;
        lit += r.g;
        litAt += r.g * t;
        each[j] = r.g;
    }
    float most = max(max(each[0], each[1]), max(each[2], each[3]));
    int first = 4, last = -1;
    for (int j = 0; j < 4; ++j)
        if (each[j] >= most / 3.0 && most > 0.0) {
            first = min(first, j);
            last = max(last, j);
        }
    reach = float(max(last - first + 1, 0));
    return sum;
}

// Whether the light at `uv` is a point (1) rather than part of a line or a bright area (0): what
// lies a little way off in eight directions, against the light there, on a picture soft enough
// that a line through it lights at least two of the eight well. Past the frame counts as lit: a
// line leaving the picture is not a point.
float sundogPoint(sampler2D level, vec2 uv) {
    float here = lum(texture(level, uv).rgb);
    if (here <= 1e-4) return 0.0;
    float round_ = 0.0;
    // Straight across first: a line or an area through the light usually lights these four
    // enough to settle it, and the four between them are then not read.
    const vec2 kRound[8] = vec2[8](vec2(1.0, 0.0), vec2(0.0, 1.0), vec2(-1.0, 0.0), vec2(0.0, -1.0), vec2(0.7071, 0.7071),
                                   vec2(-0.7071, 0.7071), vec2(-0.7071, -0.7071), vec2(0.7071, -0.7071));
    for (int k = 0; k < 8; ++k) {
        if (k == 4 && 4.0 * round_ >= 8.0 * here) return 0.0;
        vec2 at = uv + kSundogApart * kRound[k] / vec2(uAspect, 1.0);
        round_ += at.x < 0.0 || at.x > 1.0 || at.y < 0.0 || at.y > 1.0 ? here : lum(texture(level, at).rgb);
    }
    return clamp(1.0 - 4.0 * round_ / (8.0 * here), 0.0, 1.0);
}

// The same three stages with the picture picked by number, once each.
int sundogLookAt(int n, vec2 uv, vec2 step_, float gap, out float look[kSundogLook]) {
    if (n == 0) return sundogLook(uBlur0, uv, step_, gap, look);
    if (n == 1) return sundogLook(uBlur1, uv, step_, gap, look);
    if (n == 2) return sundogLook(uBlur2, uv, step_, gap, look);
    if (n == 3) return sundogLook(uBlur3, uv, step_, gap, look);
    return sundogLook(uBlur4, uv, step_, gap, look);
}

vec3 sundogFineAt(int n, vec2 uv, vec2 step_, float t0, float gap, float spread, out float lit, out float litAt, out float reach) {
    if (n == 0) return sundogFine(uBlur0, uv, step_, t0, gap, spread, lit, litAt, reach);
    if (n == 1) return sundogFine(uBlur1, uv, step_, t0, gap, spread, lit, litAt, reach);
    if (n == 2) return sundogFine(uBlur2, uv, step_, t0, gap, spread, lit, litAt, reach);
    if (n == 3) return sundogFine(uBlur3, uv, step_, t0, gap, spread, lit, litAt, reach);
    return sundogFine(uBlur4, uv, step_, t0, gap, spread, lit, litAt, reach);
}

float sundogPointAt(int n, vec2 uv) {
    if (n == 0) return sundogPoint(uBlur0, uv);
    if (n == 1) return sundogPoint(uBlur1, uv);
    if (n == 2) return sundogPoint(uBlur2, uv);
    if (n == 3) return sundogPoint(uBlur3, uv);
    return sundogPoint(uBlur4, uv);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float height = float(textureSize(uPicture, 0).y);
    float radius = mix(0.05, 0.3, uKnob.x);  // screen heights
    float spread = 0.2 * uKnob.z;            // the rainbow edge, as a share of the radius
    float gap = kTurn / float(kSundogLook);
    vec2 step_ = radius / vec2(uAspect, 1.0);  // the ring's distance, in picture coordinates
    // The first look: where round the pixel, at the ring's distance, the light lies, on a picture
    // soft enough that a light anywhere in a direction's share of the circle shows.
    float look[kSundogLook];
    int pick[kSundogPicks];
    sundogLookAt(sundogLevelFor(0.6 * gap * radius * height), uv, step_, gap, look);
    float any_ = uKnob.w * uKnob.w;  // how far lights that are not points ring too
    // While only points ring, one direction is searched: the one that stands out most from those
    // two either side (a light at the ring's distance does; a line crossing the circle, the only
    // thing a second search would find, gets no ring then anyway). Once lines and areas ring
    // too, a second direction as well, for a line's second crossing.
    // The loops keep fixed counts and the choice is a skip inside them: a count that changes with
    // the knob stops the loops being laid out in full, which made every light ring cost three
    // times as much over Rush on the gate.
    // Past the half way the second direction and the broad lights come in from nothing, so the
    // knob glides (sundog-2): `broad` rises from 0 at the half way to 1 at the top. The first
    // direction goes over with it from the one that stands out most (below the half way) to the
    // brightest (at the top), as it was at each end.
    bool pointsOnly = any_ < 0.25;
    float broad = clamp((any_ - 0.25) / 0.75, 0.0, 1.0);
    pick[0] = 0;
    float best = -1e9;
    for (int k = 0; k < kSundogLook; ++k) {
        float score = look[k] - (1.0 - broad) * 0.5 * (look[(k + 2) % kSundogLook] + look[(k + kSundogLook - 2) % kSundogLook]);
        if (score > best) {
            best = score;
            pick[0] = k;
        }
    }
    // The second direction is never next to the first, which the fine look already covers: a
    // line of light crosses the circle twice, and both crossings must be found.
    for (int n = 1; n < kSundogPicks; ++n) {
        pick[n] = 0;
        if (pointsOnly) continue;
        int at = -1;
        for (int k = 0; k < kSundogLook; ++k) {
            bool near_ = false;
            for (int m = 0; m < n; ++m) {
                int apart = abs(k - pick[m]);
                near_ = near_ || min(apart, kSundogLook - apart) <= 1;
            }
            if (!near_ && (at < 0 || look[k] > look[at])) at = k;
        }
        pick[n] = max(at, 0);
    }
    int pointLevel = sundogLevelFor(0.25 * kSundogApart * height);
    // The fine look, on a sharp picture as soft as half its spacing (so a small light never falls
    // between two reads), across each picked direction's share of the circle; the middle of what
    // it found is then asked whether it is a point. The dogs: where the light found lies level
    // with the pixel, to its left or right, the ring grows a bright warm patch, as the parhelia
    // sit on the halo level with the sun.
    int sharp = sundogLevelFor(0.5 * gap / 3.0 * radius * height);
    vec3 ring = vec3(0.0);
    float dogs = 0.0;
    for (int n = 0; n < kSundogPicks; ++n) {
        if (n > 0 && pointsOnly) continue;
        // Nothing to find where the first look saw next to no light (most of a dark frame), and
        // the second direction only when it holds a fair share of the first's light: the fine
        // search and the point test are most of the cost. A direction must also stand out from
        // those either side of it, as a light at the ring's distance does and a sky or a smooth
        // fall of light does not; or, once broad lights ring too, be bright enough to hold one.
        int p = pick[n];
        float peak = look[p] - 0.5 * (look[(p + 2) % kSundogLook] + look[(p + kSundogLook - 2) % kSundogLook]);
        if (look[p] < max(kSundogFaint, n == 0 ? 0.0 : kSundogShare * look[pick[0]])) continue;
        if (peak < kSundogPeak && (any_ < 0.25 || look[p] < kSundogBroad)) continue;
        float fade = (n > 0 || peak < kSundogPeak) ? broad : 1.0;  // what only rings past the half way
        float lit, litAt, reach;
        vec3 sum = sundogFineAt(sharp, uv, step_, float(pick[n]) * gap, gap, spread, lit, litAt, reach);
        if (lit > 1e-4) {
            float t = litAt / lit;
            // With every light ringing, whether it is a point no longer matters; and light that
            // reaches across all four of the fine look's directions, nearly as far round the ring
            // as the point test looks, is no point.
            bool wide = reach >= 4.0 && gap * radius >= 0.8 * kSundogApart;
            float w = any_ > 0.999 ? 1.0 : wide ? any_ : max(sundogPointAt(pointLevel, uv + vec2(cos(t), sin(t)) * step_), any_);
            ring += 0.6 * sum * w * fade;
            // Knob 6 Dog Angle (effect upgrades train F, 13 Nov 2026): where on the halo the two dogs
            // sit, level with the light in the middle, turned up to a quarter turn either way.
            dogs += lit * w * fade * smoothstep(0.93, 1.0, abs(cos(t - (uKnob2.x - 0.5) * kHalfTurn)));
        }
    }
    ring = min(ring, vec3(1.0));
    vec3 light = 0.3 * ring + uKnob.y * 0.6 * min(dogs, 1.5) * vec3(1.0, 0.92, 0.78);
    return fadeIn(base, addLight(base, light), uAmount);
}
