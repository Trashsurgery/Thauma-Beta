// Limit (circle limit): the picture tiled over a hyperbolic disc, the tiles shrinking toward the
// rim like the old circle-limit engravings. The disc (the Poincare model) fills the screen's
// height; inside it a regular tiling of p-sided tiles, q meeting at each corner, each tile a copy
// of the middle of the picture, every other copy mirrored and a touch darker. The disc slides
// slowly through the tiling (a Mobius map, which moves the tiles without bending them), so tiles
// stream out of the middle and crowd into the rim. Knob A sides (4, 5, 6 or 8), knob B corners (3,
// 4, 5 or 6, raised to the smallest that makes a hyperbolic tiling), knob C drift (its own clock: from
// still to one slide round in 20 seconds), knob D outside (the picture dimmed beyond the disc at the
// left; the tiling carried on over the whole frame, mirrored in the rim, at the right). The amount
// fades it in. Thauma's own maths from the textbook: the Poincare disc and reflection groups of
// hyperbolic triangles (Coxeter).
const int kLimitSteps = 40;         // reflections at most to bring a point into the middle tile
const float kLimitDisc = 2.1;       // the plane's scale: the rim at 0.476 screen heights from the middle
const float kLimitSlide = 0.35;     // how far the drift slides the disc (a share of its radius)
// A mirrored tile's light, by the fifth control (Tile Light): near black at the left for a bold
// checker of tiles, 0.85 at its middle as before, full at the right (limit-3, 12 Nov 2026).
#define kLimitShade (uDetail < 0.5 ? mix(0.25, 0.85, 2.0 * uDetail) : mix(0.85, 1.0, 2.0 * uDetail - 1.0))
const float kLimitOutsideDim = 0.15;

// Folds z into the middle tile's half wedge: turns it by whole sides, mirrors it into [0, pi / p]
// and reflects it in the edge circle (centre (d, 0), radius r) while it is past that edge. Returns
// the folded point; `flips` counts the mirrorings and reflections (odd: a mirrored copy).
vec2 limitFold(vec2 z, float p, float d, float r, out int flips) {
    flips = 0;
    float wedge = kTurn / p;
    for (int i = 0; i < kLimitSteps; ++i) {
        float a = atan(z.y, z.x);
        float k = floor(a / wedge);
        z = turn(z, -k * wedge);
        if (atan(z.y, z.x) > 0.5 * wedge) {
            // Mirror in the line at half the wedge.
            vec2 m = vec2(cos(0.5 * wedge), sin(0.5 * wedge));
            z = 2.0 * dot(z, m) * m - z;
            flips += 1;
        }
        vec2 q = z - vec2(d, 0.0);
        float qq = dot(q, q);
        if (qq >= r * r) break;
        z = vec2(d, 0.0) + q * (r * r / qq);
        flips += 1;
    }
    return z;
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    // Sides and corners; corners raised until 1/p + 1/q < 1/2 (a hyperbolic tiling).
    const float kSides[4] = float[4](4.0, 5.0, 6.0, 8.0);
    float p = kSides[clamp(uChoice.x, 0, 3)];
    float q = float(clamp(uChoice.y, 0, 3) + 3);
    q = max(q, p == 4.0 ? 5.0 : (p < 7.0 ? 4.0 : 3.0));
    float s = pow(sin(kHalfTurn / p), 2.0), c = pow(cos(kHalfTurn / q), 2.0);
    float d = sqrt(c / (c - s)), r = sqrt(s / (c - s));  // d^2 - r^2 = 1: the edge meets the rim square on
    // The middle tile's edge sits d - r from the middle; its picture is scaled so that edge reads
    // 0.4 of the screen's height from the picture's middle, whatever the tiling.
    // Zoom (knob 6, effect upgrades train D, 13 Nov 2026): into each tile's picture, half as
    // much of it at the right, twice at the left; as before at the middle.
    float show = 0.4 / (d - r) * exp2((uKnob2.x - 0.5) * 2.0);

    // Disc Size (knob 7): the disc's rim from a third of the screen's height across at the left to
    // past its edges at the right; the old disc at the middle.
    vec2 z = toPlane(uv) * kLimitDisc * exp2((0.5 - uKnob2.y) * 2.0);
    float len = length(z);
    // Outside the disc: the tiling carried on, mirrored in the rim (z / |z|^2), for knob D.
    bool outside = len >= 1.0;
    vec2 w = outside ? z / max(len * len, 1e-6) : z;
    // The slide: a Mobius map of the disc onto itself, (w + a) / (1 + conj(a) w), round a slow
    // figure of eight (whole turns of the clock, so its wrap never jumps).
    float t = kTurn * uPhase;
    vec2 a = kLimitSlide * vec2(sin(t), 0.6 * sin(2.0 * t));
    vec2 num = w + a;
    vec2 den = vec2(1.0 + a.x * w.x + a.y * w.y, a.x * w.y - a.y * w.x);
    w = vec2(num.x * den.x + num.y * den.y, num.y * den.x - num.x * den.y) / max(dot(den, den), 1e-6);
    int flips;
    vec2 f = limitFold(w, p, d, r, flips);
    vec3 tiled = mirrored(0.5 + f * show / vec2(uAspect, 1.0));
    if ((flips & 1) == 1) tiled *= kLimitShade;
    // The rim softened over 2% of the radius, from the tiling to what lies outside.
    vec3 beyond = mix(base * kLimitOutsideDim, tiled, uKnob.w);
    vec3 full = outside ? beyond : mix(tiled, beyond, smoothstep(0.98, 1.0, len));
    return fadeIn(base, full, uAmount);
}
