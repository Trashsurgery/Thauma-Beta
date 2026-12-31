// Nest: nested squares. Knob A rounds the corners, from truly hard ones towards circles;
// knob B moves from one set of squares round the middle to a grid of blocks, each nested.
// Travel makes the squares grow outwards. Its own knobs C to E: ring width, rings, turn per ring.
// Reworked 16 Nov 2026 (docs/design/shape-nest.md): corner rounding is spread evenly along knob A,
// and knob B now shrinks a grid of nests in from off-screen instead of blending two distance fields
// (that blend cancelled out over whole patches near the middle of B, which broke into shards and
// flipped a whole patch at once while drifting).
float nestNorm(vec2 p, float n) {
    vec2 a = abs(p);
    float m = max(max(a.x, a.y), 1e-6);
    a /= m;
    return m * pow(pow(a.x, n) + pow(a.y, n), 1.0 / n);
}

// The corner's point on the diagonal walks evenly (eased by A^1.7, so 0.3 stays nearly square)
// down to a circle's (power 2) at 1. Under the start setting, 0.3, it walks straight on out to the
// square's own corner at 0 (27 Dec 2026: until then 0 stopped at a power-16 curve, still a little
// round); at 0.3 and up nothing changed. A power of 8192 is a hard corner to within a fifth of a
// pixel, at 4K too, and keeps the division away from log2(1) = 0.
float nestPower(float a) {
    const float start = 0.3;
    const float squareCorner = 0.95760328;  // 2^(-1/16)
    const float circleCorner = 0.70710678;  // 2^(-1/2)
    a = clamp(a, 0.0, 1.0);
    float s = mix(squareCorner, circleCorner, pow(max(a, start), 1.7));
    if (a < start) s = mix(1.0, s, a / start);
    return -1.0 / min(log2(s), -1.0 / 8192.0);
}

// The rings once each is turned by its own distance from the middle (`spread` radians a ring). Whatever
// its turn and its corners, a ring at distance d lies between d and d times the square root of 2 from the
// middle, so only the few rings that can reach this pixel are looked at, and the nearest edge wins.
// From ring 64 out, past the corners of a centred picture at any frequency, the rings all turn alike and
// one look finds the pixel's ring: a shape pushed far aside or folded stays whole and costs no more.
// `closed` (0..1): a single ring at full width is one solid piece, so what drifts through it turns alike.
const float kNestAlike = 64.0;

float nestRing(vec2 p, float n, float middle, float width, float spread, float closed, float count, float aa) {
    float d = nestNorm(turn(p, -spread * min(mix(middle, 0.5, closed), kNestAlike)), n);
    return clamp((0.5 * width - abs(d - middle)) / (1.5 * aa) + 0.5, 0.0, 1.0) * ringsEnd(d, count, aa);
}

float nestTurned(vec2 p, float n, float travel, float width, float spread, float closed, float count, float aa) {
    travel = fract(travel);
    float far = length(p), reach = 0.5 * width + 0.75 * aa;
    float v = 0.0;
    if (far * 0.70710678 < kNestAlike + reach) {
        // Ring -1 is the one being born in the middle.
        int first = max(int(ceil(far * 0.70710678 - travel - 0.5 - reach)), -1);
        int last = int(floor(min(min(far, count + aa) + reach, kNestAlike) - travel - 0.5));
        for (int i = first; i <= last && v < 1.0; ++i)
            v = max(v, nestRing(p, n, float(i) + 0.5 + travel, width, spread, closed, count, aa));
    }
    if (far + reach > kNestAlike) {
        float d = nestNorm(turn(p, -spread * mix(kNestAlike, 0.5, closed)), n);
        // The nearest ring past 64, also where the nearest of all is one the loop drew: its soft edge reaches in.
        float middle = max(floor(d - travel), floor(kNestAlike - travel - 0.5) + 1.0) + 0.5 + travel;
        v = max(v, nestRing(p, n, middle, width, spread, closed, count, aa));
    }
    return v;
}

float shapeNest(vec2 q, vec2 k, float travel, float clock, float aa) {
    float n = nestPower(k.x);
    // Cells across grow with the square root of B: none at 0 (one nest; cells 20000 units wide),
    // the old grid of 2-unit cells at 1. Each cell holds its own nest, the same ring spacing as
    // the middle one, and neighbouring cells meet with equal values, so there is no seam to jump.
    float cell = 2.0 / max(sqrt(clamp(k.y, 0.0, 1.0)), 1e-4);
    vec2 at = floor(q / cell + 0.5);
    vec2 local = q - cell * at;
    if (gMore.x == 0.5 && gMore.y == 0.0 && gMore.z == 0.5) return bandOf(fract(nestNorm(local, n) - travel), 0.5, aa);
    // Its own knobs (27 Dec 2026): C ring width (centre = half and half), D rings (0 = endless), E turn
    // per ring (centre = none, up to an eighth of a turn either way).
    float count = gMore.y > 0.0 ? ringCount(gMore.y) : 1e9;
    float widest = mix(0.95, 1.0 + 1.5 * aa, ringAlone(count));
    float width = gMore.x < 0.5 ? mix(0.04, 0.5, 2.0 * gMore.x) : mix(0.5, widest, 2.0 * gMore.x - 1.0);
    if (gMore.z == 0.5) {
        float d = nestNorm(local, n);
        return bandOf(fract(d - travel), width, aa) * ringsEnd(d, count, aa);
    }
    // Neighbouring cells turn opposite ways, like cogs, so their edges still meet with equal values.
    if (mod(at.x + at.y, 2.0) > 0.5) local.x = -local.x;
    float closed = ringAlone(count) * clamp(2.0 * gMore.x - 1.0, 0.0, 1.0);
    return nestTurned(local, n, travel, width, (gMore.z - 0.5) * 0.5 * kHalfTurn, closed, count, aa);
}
