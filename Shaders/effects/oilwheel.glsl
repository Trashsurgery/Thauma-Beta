// Oilwheel (liquid light show): blobs of coloured oil swirl and merge over the picture, as in a
// 1960s oil-and-water light show where the picture is the projector's lamp shining through the
// oil. The blobs are a sum of soft fields round moving centres (metaballs); where the field passes
// one the oil is. Each blob carries a dye that takes some colours out of the light, and where
// blobs overlap their dyes mix as inks do (taking out more), so cyan over magenta gives blue, not
// white. At every blob's rim the oil bends the picture like a lens, red a little more than blue,
// and throws a bright rim just inside the edge. Knob A cells (8 to 24 blobs, smaller as there are
// more), knob B merge (separate hard beads, to soft joined pools), knob C density (clear oil that
// only bends, to thick dye), knob D churn (its own clock: from still to a slow swirl, a lap in
// about twenty seconds at most). A soft hot spot in the middle, as from a projector. The amount
// fades it in. Ideas after Flenser by Stoatworks Labs (MIT); Thauma's own one-pass maths.
// Flagship lift (12 Nov 2026), knobs 6 to 8, each resting at 0 where the picture is as it always
// was. Roam: the blobs wander away from their paths, each on a slow round of its own on the churn
// clock, up to a third of the screen's height at the top, so the oil drifts across the picture.
// Rim light: the bright band inside each blob's edge grows wider and up to five times brighter, so
// the blobs read as lit glass; the picture's own light, never past the brightness cap. Heat: the
// blobs' edges boil harder (the wobble up to five times), and bubbles rise through the oil, small
// round lenses that pop into the field from the bottom and climb off the top on the bar clock,
// one screen height a bar at the top, more and faster the hotter.
const int kOilMost = 24;
const int kOilBubbles = 8;
#define kOilWobbleNow (kOilWobble * (1.0 + 4.0 * uKnob2.z))
#define kOilBend (0.04 * uDetail)    // the rim's push on the picture, in screen heights
const float kOilWobble = 0.025; // how far the blobs' edges wobble off round

// Blob i's centre and radius at the clock's phase. The paths are whole numbers of turns per 64
// of the clock, which wraps at 64, so the wrap never jumps.
vec3 oilBlob(int i, int count, out float hue) {
    // Six random numbers from two hashes, a byte each.
    uint h1 = mixBits(uint(i) * 0x9E3779B9u + 61u), h2 = mixBits(uint(i) * 0x85EBCA6Bu + 62u);
    vec4 r1 = vec4(uvec4(h1, h1 >> 8, h1 >> 16, h1 >> 24) & 255u) / 256.0;
    vec2 r2 = vec2(uvec2(h2, h2 >> 8) & 255u) / 256.0;
    float nx = 48.0 + floor(r1.x * 32.0), ny = 48.0 + floor(r1.y * 32.0);
    float t = uPhase / 64.0 * kTurn;
    vec2 at = vec2(0.72 * uAspect * 0.5 * sin(nx * t + r1.z * kTurn), 0.42 * sin(ny * t + r1.w * kTurn));
    // Roam: a slow round of its own, 2 to 5 turns per 64 of the clock (whole numbers, so the wrap
    // never jumps), up to a third of a screen height across.
    if (uKnob2.x > 0.0) {
        float nr = 2.0 + floor(r2.x * 4.0);
        at += uKnob2.x * 0.33 * vec2(cos(nr * t + r1.z * kTurn * 0.37), sin(nr * t + r1.w * kTurn * 0.61));
    }
    hue = r2.y;
    return vec3(at, mix(0.06, 0.2, r2.x) * sqrt(10.0 / float(count)));
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    int count = int(floor(mix(8.0, 24.0, uKnob.x) + 0.5));
    vec2 p = toPlane(uv);
    // The blobs' edges wobble: noise read round a circle in its own space as the clock turns.
    float a = uPhase / 64.0 * kTurn * 40.0;
    vec2 round_ = 1.5 * vec2(cos(a), sin(a));
    vec2 q = p + kOilWobbleNow * (vec2(softNoise(p * 5.0 + round_, 66u), softNoise(p * 5.0 - round_.yx, 67u)) - 0.5) * 2.0;
    // The field, its dye mix and its slope, in one pass over the blobs (no reads).
    float phi = 0.0, share = 0.0;
    vec3 absorb = vec3(0.0);
    vec2 grad = vec2(0.0);
    for (int i = 0; i < kOilMost; ++i) {
        if (i >= count) break;
        float hue;
        vec3 b = oilBlob(i, count, hue);
        vec2 d = q - b.xy;
        float near = 1.0 / (dot(d, d) + 1e-4);
        float f = b.z * b.z * near;
        phi += f;
        grad -= 2.0 * f * near * d;
        float w = f * f;  // the nearest blob's dye leads; dyes mix where blobs meet
        vec3 dye = 1.0 - (0.5 + 0.5 * cos(kTurn * (hue + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0))));
        absorb += w * dye;
        share += w;
    }
    // Heat's bubbles: small clear lenses (no dye) rising on the bar clock, each at its own place
    // across and its own start up the screen; the hotter, the more and the faster.
    float heat = uKnob2.z;
    if (heat > 0.0) {
        float bars = uBarCount + uBarPhase;
        int bubbles = int(ceil(heat * float(kOilBubbles)));
        for (int i = 0; i < kOilBubbles; ++i) {
            if (i >= bubbles) break;
            uint hb = mixBits(uint(i) * 0x27D4EB2Fu + 63u);
            vec3 rb = vec3(uvec3(hb, hb >> 8, hb >> 16) & 255u) / 256.0;
            // 16 bars (the count's round) is a whole number of climbs: 1 to 4 a round.
            float climbs = 1.0 + floor(rb.z * 4.0 * heat);
            float up = fract(rb.y + climbs * bars / 16.0);
            vec2 b = vec2((rb.x - 0.5) * 0.9 * uAspect, mix(-0.6, 0.6, up));
            float radius = mix(0.025, 0.06, rb.z);
            vec2 d = q - b;
            float near = 1.0 / (dot(d, d) + 1e-4);
            float f = radius * radius * near;
            phi += f;
            grad -= 2.0 * f * near * d;
        }
    }
    absorb /= max(share, 1e-8);
    float merge = uKnob.y;
    float inside = smoothstep(1.0 - 0.5 * merge, 1.05, phi);
    // The lens at the rim: red bent a little more, blue a little less.
    vec2 push = kOilBend * grad / (1.0 + length(grad)) * inside / vec2(uAspect, 1.0);
    vec3 bent = vec3(mirrored(uv - 1.1 * push).r, mirrored(uv - push).g, mirrored(uv - 0.9 * push).b);
    // The dye: light through it keeps exp(-absorbance) of each colour.
    vec3 through = exp(-absorb * 3.0 * uKnob.z);
    // The bright rim: a band just inside each blob's edge, where the field is still near one.
    float rim = uKnob2.y;
    float edge = inside * (1.0 - smoothstep(1.1 + 0.5 * rim, 1.8 + 1.0 * rim, phi));
    float caustic = 0.6 * edge * edge * edge * (1.0 + 4.0 * rim);
    float hot = 1.15 - 0.3 * dot(p, p);
    // Rim Hue (knob 9, set B, 15 Nov 2026): the rim light's colour. White at the middle, as before;
    // the colour comes in over a fifth of the knob either way and runs round the wheel, the warm
    // half to the left (cyan, green, yellow to red at the end), the cool half to the right (cyan,
    // blue, violet to red at the end).
    vec3 rimColour = vec3(1.0);
    float rh = (uKnob2.w - 0.5) * 2.0;
    if (rh != 0.0) {
        vec3 c = 0.5 + 0.5 * cos(kTurn * (0.5 + 0.5 * rh + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0)));
        c *= c;
        rimColour = mix(vec3(1.0), 1.25 * c / max(maxChannel(c), 1e-4), smoothstep(0.0, 0.4, abs(rh)));
    }
    vec3 full = (bent * mix(vec3(1.0), through, inside) + caustic * lum(bent) * rimColour) * hot;
    full = min(full, vec3(max(7.5, maxChannel(base))));
    return fadeIn(base, full, uAmount);
}
