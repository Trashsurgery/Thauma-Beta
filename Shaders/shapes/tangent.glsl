// Tangent: bands from the tangent's ramp. Each band rises over a quarter of its width, holds
// bright for a quarter, then drops to dark at a razor edge where the tangent runs off to infinity,
// and stays dark for the other half (only the positive half shows).
// Knob A turns the bands from upright (0) through a lattice (0.5) to lying flat (1) by mixing the
// wave across with the wave down. Knob B goes from the steep wave tan(pi c) to the gentle tan(c),
// whose bands are pi times wider and softer. Travel moves the upright bands across, one band a unit.
// Maths from docs/design/tangent.md.

const float kTangentPlace = -1.5707963;  // where the bands sit at travel 0: c = x + travel - pi/2
const float kTangentClamp = 10000.0;     // the tangent stays a real number right at a pole

// One direction's wave: the steep and the gentle tangent mixed by knob B.
float tangentWave(float c, float gentle) {
    float steep = c - floor(c + 0.5);              // -0.5..0.5, poles at the ends
    float soft = c - kHalfTurn * floor(c / kHalfTurn + 0.5);  // -pi/2..pi/2, poles at the ends
    return mix(clamp(tan(kHalfTurn * steep), -kTangentClamp, kTangentClamp),
               clamp(tan(soft), -kTangentClamp, kTangentClamp), gentle);
}

float tangentRaw(vec2 c, vec2 k) {
    return clamp(mix(tangentWave(c.x, k.y), tangentWave(c.y, k.y), k.x), 0.0, 1.0);
}

// How far c is past the nearest pole of the waves in use (negative before it), in field units.
float tangentPast(float c, float gentle) {
    float best = 1e9;
    if (gentle < 1.0) {
        float s = c - floor(c + 0.5);
        best = s >= 0.0 ? s - 0.5 : s + 0.5;
    }
    if (gentle > 0.0) {
        float s = c - kHalfTurn * floor(c / kHalfTurn + 0.5);
        float u = s >= 0.0 ? s - 0.5 * kHalfTurn : s + 0.5 * kHalfTurn;
        if (abs(u) < abs(best)) best = u;
    }
    return best;
}

// Within aa of a pole across, the bright side before it is faded into the dark side after it
// over two aa, so the razor edge is one smooth pixel wide and never crawls.
float tangentAcross(vec2 c, vec2 k, float aa) {
    float v = tangentRaw(c, k);
    if (k.x >= 1.0) return v;
    float u = tangentPast(c.x, k.y);
    if (abs(u) >= aa) return v;
    float before = tangentRaw(vec2(c.x - u - aa, c.y), k);
    float after = tangentRaw(vec2(c.x - u + aa, c.y), k);
    return mix(before, after, smoothstep(-aa, aa, u));
}

float shapeTangent(vec2 q, vec2 k, float travel, float clock, float aa) {
    vec2 c = vec2(q.x + travel + kTangentPlace, q.y);
    float v = tangentAcross(c, k, aa);
    if (k.x <= 0.0) return v;
    float u = tangentPast(c.y, k.y);
    if (abs(u) >= aa) return v;
    float before = tangentAcross(vec2(c.x, c.y - u - aa), k, aa);
    float after = tangentAcross(vec2(c.x, c.y - u + aa), k, aa);
    return mix(before, after, smoothstep(-aa, aa, u));
}
