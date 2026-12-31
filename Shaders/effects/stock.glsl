// Stock (film-lab looks): three looks of the film laboratory on one knob. Bleach bypass: the
// silver left in the print, so colour is muted, steely and hard in contrast. Three-strip: the rich
// candy reds and cyans of 1930s colour film, each colour record pushed away from the other two.
// Two-strip: the older orange and teal process, which had no blue record. The contrast curve is
// on a log scale of lightness, passing middle grey at the middle, so stage lights roll off instead
// of clipping (and light past white comes out no brighter than white). Knob A process (bleach
// bypass, three-strip, two-strip), knob B silver or dye (for bleach bypass how much colour
// survives, from grey to full; for the strip processes how rich the dyes are), knob C contrast
// (the curve's slope, 1 to 3), knob D misregister (the red plate printed up to five pixels of a
// 1080-line picture to the right and the blue as far up and to the left, as plates out of line). The amount fades it in. Thauma's own maths (textbook film-lab colour) from the project's own written
// description; no other code read.
#define kStockGrey (0.18 * exp2((uDetail - 0.5) * 2.0))  // middle grey, in linear light

// The contrast curve: lightness on a log scale to a screen value, middle grey at one half, light
// past white rolling off towards one. The slope counts against the screen's own curve (a slope
// of one is about as steep as the picture already is, three three times as steep).
float stockCurve(float y, float slope) {
    return 1.0 / (1.0 + pow(max(y, 1e-5) / kStockGrey, -slope / 2.2));
}

// A colour given a new lightness, keeping its hue and colourfulness.
vec3 stockLift(vec3 c, float y, float want) {
    return y > 1e-5 ? c * (want / y) : vec3(want);
}

vec3 stockProcess(vec3 c, int process, float slope) {
    c = max(c, vec3(0.0));
    float y = dot(c, kLuma);
    vec3 full;
    if (process == 0) {
        // Bleach bypass: a contrasty grey laid over the colour (overlay, on screen values), then
        // how much colour survives the silver.
        float g = stockCurve(y, slope);
        vec3 b = pow(clamp(c, 0.0, 1.0), vec3(1.0 / 2.2));
        vec3 over = mix(2.0 * b * g, 1.0 - 2.0 * (1.0 - b) * (1.0 - g), step(0.5, b));
        over = pow(over, vec3(2.2));
        float oy = dot(over, kLuma);
        full = mix(vec3(oy), over, uKnob.y);
    } else {
        // The strip processes: each dye record is its colour less the mean of the other two.
        vec3 rec = c - 0.5 * (c.gbr + c.brg);
        vec3 dyed = max(c + (0.4 + 1.1 * uKnob.y) * rec, vec3(0.0));
        if (process == 2) dyed.b = mix(dyed.b, dyed.g, 0.85);  // no blue record: blues go teal
        float dy = dot(dyed, kLuma);
        // The curve on lightness (its screen value back to linear light), with a warm lift of
        // 3% in the middle tones.
        float want = stockCurve(dy, slope);
        full = stockLift(dyed, dy, pow(want, 2.2));
        float mid = 4.0 * want * (1.0 - want);
        full *= 1.0 + 0.03 * mid * vec3(1.0, 0.0, -1.0);
    }
    return max(full, vec3(0.0));
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float slope = mix(1.0, 3.0, uKnob.z);
    int process = uChoice.x;
    vec3 full = stockProcess(base, process, slope);
    // The plates out of line: the red print from a little to the left, the blue from down right.
    float shift = 5.0 * uKnob.w;
    if (shift > 0.0) {
        vec2 texel = uPixelScale / vec2(textureSize(uPicture, 0));
        full.r = stockProcess(texture(uPicture, uv - vec2(shift * texel.x, 0.0)).rgb, process, slope).r;
        full.b = stockProcess(texture(uPicture, uv + vec2(shift * texel.x, -shift * texel.y)).rgb, process, slope).b;
    }
    full = min(full, vec3(max(7.5, maxChannel(base))));
    return fadeIn(base, full, uAmount);
}
