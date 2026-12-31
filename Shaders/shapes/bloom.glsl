// Bloom: four rings of petals, turning in alternate directions.
// Knob A sets the number of petals (2 to 12, settling softly on whole numbers);
// knob B adds a gear-tooth ripple along each petal. Travel turns the rings.
// Its own knob C (gMore.x, 27 Dec 2026, docs/design/shape-bloom.md), weight: heavier petal lines.
float bloomRing(float r, float a, float radius, float petals, float gear) {
    float c = cos(0.5 * petals * a);
    float rho = radius * (0.45 + 0.55 * abs(c)) + gear * 0.16 * radius * cos(3.0 * petals * a);
    float slope = -radius * 0.55 * 0.5 * petals * sin(0.5 * petals * a) * sign(c)
                  - gear * 0.16 * radius * 3.0 * petals * sin(3.0 * petals * a);
    float s = slope / max(r, 1e-3);
    return abs(r - rho) / sqrt(1.0 + s * s);
}

// How far a pixel is from a petal line drawn as a broad stroke. The distance above is measured straight in and out, which
// holds for a thin line only: a broad one would break into spikes and slits where a petal turns. So the line is cut into
// short straight pieces, always at the same places along it (one at each cusp), and the ones near the pixel are measured.
// `reach` is how far off it still matters; nearer than `width` the pixel is lit whatever the rest says.
float bloomNear(float r, float a, float radius, float petals, float gear, float width, float reach) {
    float wave = gear * 0.16 * radius;
    if (r > radius + wave + reach || r < 0.45 * radius - wave - reach) return 1e9;
    float piece = kHalfTurn / (petals * ceil(max(16.0, 108.0 / petals)));  // 216 to 384 of them round the ring
    float side = r > 1.001 * reach ? asin(reach / r) : kHalfTurn;
    float cusp = kHalfTurn / petals;
    float first = floor((a - side - cusp) / piece), count = ceil((a + side - cusp) / piece) - first;
    // Near the middle: the nearest pieces are those the pixel looks out at. Two or three petals bend far enough round
    // for that to take in twice as many.
    float most = petals < 3.5 ? 128.0 : 64.0;
    if (count > most) {
        first = floor((a - cusp) / piece) - 0.5 * most + 1.0;
        count = most;
    }
    // Two pointers turned by a fixed step, so no sine is worked out per piece: one round the ring, one along the petals.
    float at = cusp + piece * first;
    vec2 spoke = vec2(cos(at - a), sin(at - a)), along = vec2(cos(0.5 * petals * at), sin(0.5 * petals * at));
    vec2 spokeStep = vec2(cos(piece), sin(piece)), alongStep = vec2(cos(0.5 * petals * piece), sin(0.5 * petals * piece));
    float best = 1e9;
    vec2 last = vec2(0.0);
    for (int i = 0; i <= 128; ++i) {
        if (float(i) > count || best < width) break;
        float c2 = along.x * along.x;
        float gears = ((32.0 * c2 - 48.0) * c2 + 18.0) * c2 - 1.0;  // cos(6 x) from cos(x)
        vec2 point = (radius * (0.45 + 0.55 * abs(along.x)) + wave * gears) * spoke - vec2(r, 0.0);
        if (i > 0) best = min(best, segmentDistance(vec2(0.0), last, point));
        last = point;
        spoke = vec2(spoke.x * spokeStep.x - spoke.y * spokeStep.y, spoke.y * spokeStep.x + spoke.x * spokeStep.y);
        along = vec2(along.x * alongStep.x - along.y * alongStep.y, along.y * alongStep.x + along.x * alongStep.y);
    }
    return best;
}

// The rose with Weight up.
float bloomWeight(float r, float phi, float lower, float between, float gear, float travel, float aa) {
    float width = 0.011 + 0.06 * gMore.x, reach = width + 0.08;
    vec2 near = vec2(1e9);  // the two petal counts, faded into each other
    for (int i = 0; i < 4; ++i) {
        float radius = 0.3 * float(i + 1);
        float a = phi - (((i & 1) == 0 ? 1.0 : -1.0) * travel * kTurn + float(i) * 0.4);
        if (between < 1.0 && near.x > width) near.x = min(near.x, bloomNear(r, a, radius, lower, gear, width, reach));
        if (between > 0.0 && near.y > width) near.y = min(near.y, bloomNear(r, a, radius, lower + 1.0, gear, width, reach));
    }
    vec2 past = max(near - width, 0.0);
    vec2 stroke = vec2(lineOf(near.x, width, aa), lineOf(near.y, width, aa)) + 0.3 * max(exp(-22.0 * past) - 0.172, 0.0);
    return clamp(mix(stroke.x, stroke.y, between), 0.0, 1.0);
}

float shapeBloom(vec2 q, vec2 k, float travel, float clock, float aa) {
    float r = length(q);
    float phi = atan(q.y, q.x);
    float petals = 2.0 + 10.0 * k.x;
    float lower = floor(petals);
    float between = smoothstep(0.35, 0.65, petals - lower);
    float best = 1e9;
    for (int i = 0; i < 4; ++i) {
        float radius = 0.3 * float(i + 1);
        float spin = ((i & 1) == 0 ? 1.0 : -1.0) * travel * kTurn + float(i) * 0.4;
        float a = phi - spin;
        float d = mix(bloomRing(r, a, radius, lower, k.y), bloomRing(r, a, radius, lower + 1.0, k.y), between);
        best = min(best, d);
    }
    float v = clamp(lineOf(best, 0.011, aa) + 0.3 * exp(-best * 22.0), 0.0, 1.0);
    if (gMore.x > 0.0) v = mix(v, bloomWeight(r, phi, lower, between, k.y, travel, aa), smoothstep(0.0, 0.2, gMore.x));
    return v;
}
