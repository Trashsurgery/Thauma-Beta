// Magnet: a complex function drawn as bands and spokes, like contour lines round magnets.
// Each pixel is a complex number z pushed through f(z) = A(z) C(z) / B(z): three zeros (the
// dark hearts, where the bands crowd) and two poles (where they fly off), all orbiting the
// centre as travel turns. Brightness is bands of ln|f| (one per e-fold, scaled by knob B) at 60%
// weight, plus thin spokes where the angle of f crosses one of eight equally spaced angles.
// Both widths are in pixels; both fade flat where they would repeat faster than once every two
// pixels, so the whirlpools round the poles never shimmer. Hue is left to the mixer.
// Knob A (poles) spreads the zeros and poles out from the centre; knob B (bands) sets the band
// density. Travel is the orbit phase; its own clock slides the bands outward from the zeros.
// Knob C (gMore.x), spokes: none at the bottom, today's eight in the middle, twenty-four at the top, each
// number blending into the next. Knob D (gMore.y), band brightness: from today's grey to full white (27 Dec 2026).
vec2 magnetMul(vec2 a, vec2 b) { return vec2(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x); }

vec2 magnetRoot(float r, float angle) { return r * vec2(cos(angle), sin(angle)); }

// ln|f| (held between 1e-6 and 1e6, so a pole under a pixel stays a number) and the angle of f.
vec2 magnetField(vec2 q, float spread, float phi) {
    // Whole turns per unit of travel (one forward, one backward, one double), so travel wraps unseen.
    vec2 num = q - magnetRoot(spread, phi);
    num = magnetMul(num, q - magnetRoot(0.8 * spread, phi + 2.1));
    num = magnetMul(num, q - magnetRoot(1.1 * spread, 2.0 * phi + 4.2));
    vec2 den = q - magnetRoot(0.6 * spread, 1.0 - phi);
    den = magnetMul(den, q - magnetRoot(0.95 * spread, 3.6 - phi));
    float n2 = max(dot(num, num), 1e-30), d2 = max(dot(den, den), 1e-30);
    float size = clamp(0.5 * (log(n2) - log(d2)), -13.8155, 13.8155);
    vec2 f = magnetMul(num, vec2(den.x, -den.y));  // the same angle as num / den
    if (dot(f, f) < 1e-30) f = vec2(1.0, 0.0);
    return vec2(size, atan(f.y, f.x));
}

// The spokes for any place of the knob but the middle, from the angle of f here and one pixel to the right and up.
float magnetSpokes(float place, float here, float right, float up) {
    // Between two whole numbers both sets of spokes show: the next one fades in over the first half of the
    // way, the old one out over the second, so the picture never dims. Worked out in turns of the angle.
    float count = place < 0.5 ? 16.0 * place : 8.0 + 32.0 * (place - 0.5);
    float whole = floor(count), part = count - whole;
    vec2 toNext = vec2(right - here, up - here) / kTurn;
    toNext -= floor(toNext + 0.5);
    float pixel = max(abs(toNext.x) + abs(toNext.y), 1e-6);
    float spoke = 0.0;
    for (int set = 0; set < 2; ++set) {
        float n = whole + float(set);
        float there = min(2.0 * (set == 0 ? 1.0 - part : part), 1.0);
        if (n < 1.0 || there <= 0.0) continue;
        float off = abs(fract(here / kTurn * n + 0.5) - 0.5);  // to the nearest of n spokes, in gaps
        float gapPixel = pixel * n;
        spoke = max(spoke, there * lineOf(off, 0.8 * gapPixel, gapPixel) * (1.0 - smoothstep(0.25, 0.5, gapPixel)));
    }
    return spoke;
}

float shapeMagnet(vec2 q, vec2 k, float travel, float clock, float aa) {
    float spread = k.x;
    float phi = travel * kTurn;
    float density = mix(1.0, 6.0, k.y);
    // The field here and one pixel along each axis, for widths in pixels (the type's own finite
    // differences, so they hold inside the polar seam blend too, where fwidth would not).
    vec2 f0 = magnetField(q, spread, phi);
    vec2 fx = magnetField(q + vec2(aa, 0.0), spread, phi);
    vec2 fy = magnetField(q + vec2(0.0, aa), spread, phi);

    // Bands: distance to the nearest band centre, 0..0.5 of a band.
    float u = f0.x * density - 0.125 * clock;
    float toBand = abs(fract(u) - 0.5);
    float bandAa = max((abs(fx.x - f0.x) + abs(fy.x - f0.x)) * density, 1e-6);  // one pixel, in bands
    float band = clamp((0.25 - toBand) / (1.5 * bandAa) + 0.5, 0.0, 1.0);
    band = mix(0.5, band, 1.0 - smoothstep(0.25, 0.5, bandAa));

    // Spokes: distance to the nearest of eight angles, 0..0.5 of a spoke gap. The angle's pixel
    // step is unwrapped across the atan seam (v repeats every 8).
    const float kSpokes = 8.0;
    float v = f0.y * (kSpokes / kTurn);
    float toSpoke = abs(fract(v + 0.5) - 0.5);
    float dvx = (fx.y - f0.y) * (kSpokes / kTurn), dvy = (fy.y - f0.y) * (kSpokes / kTurn);
    dvx -= kSpokes * floor(dvx / kSpokes + 0.5);
    dvy -= kSpokes * floor(dvy / kSpokes + 0.5);
    float spokeAa = max(abs(dvx) + abs(dvy), 1e-6);
    float spoke = lineOf(toSpoke, 0.8 * spokeAa, spokeAa) * (1.0 - smoothstep(0.25, 0.5, spokeAa));

    if (gMore.x != 0.5) spoke = magnetSpokes(gMore.x, f0.y, fx.y, fy.y);
    float bright = 0.6;
    if (gMore.y > 0.0) bright = mix(0.6, 1.0, gMore.y);
    return clamp(mix(bright * band, 1.0, spoke), 0.0, 1.0);
}
