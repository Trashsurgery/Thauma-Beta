// Hone (sharpen): edges and detail brought out, an unsharp mask on the picture's lightness. The
// soft copy it sharpens against is Veil's blur (Engine::runBlur), so the radius can reach from the
// finest detail to broad local contrast at the same cost. Knob A radius (1 to 32 pixels of a
// 1080-line picture, even by ratio), knob B halo (from edges held between the darkest and brightest
// around them, to edges that ring with light and dark rims). The amount fades the sharpened picture
// in; the strength is the amount's, so there is no strength knob.
#define kHoneStrength (2.5 * exp2((uDetail - 0.5) * 3.0))

// A neighbour's lightness: the cube root of its luminance, OkLab's lightness for greys and close
// to it for colours, at a third of the cost.
float honeLight(vec2 uv) { return pow(lum(texture(uPicture, uv).rgb), 1.0 / 3.0); }

// From Kino (Sharpen.shader), Unlicense, Keijiro Takahashi. Changed for Thauma: the picture is
// sharpened against a Gaussian blur of the radius instead of its eight neighbours, on OkLab
// lightness, and the eight neighbours at the radius only bound how far an edge may ring past them
// (the halo knob).
vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec3 lab = linearToLab(base);
    vec3 softLab = linearToLab(blurredBy(uBlurWant, uv, base));
    float soft = softLab.x;
    float l = lab.x + kHoneStrength * (lab.x - soft);
    // Colour (knob 6, effect upgrades train D, 13 Nov 2026): the colour sharpened as the lightness
    // is at the right (colour edges crisp), softened toward the blur's colour at the left (the
    // lightness sharp on soft colour, as a print). Only the lightness at the middle, as before.
    if (abs(uKnob2.x - 0.5) > 1e-4) {
        float colour = (uKnob2.x - 0.5) * 2.0;
        if (colour > 0.0) lab.yz += colour * kHoneStrength * (lab.yz - softLab.yz);
        else lab.yz = mix(lab.yz, softLab.yz, -colour);
    }
    vec2 h = uBlurWant / vec2(textureSize(uPicture, 0));
    float n = honeLight(uv + vec2(0.0, h.y)), s = honeLight(uv - vec2(0.0, h.y));
    float e = honeLight(uv + vec2(h.x, 0.0)), w = honeLight(uv - vec2(h.x, 0.0));
    float ne = honeLight(uv + h), sw = honeLight(uv - h);
    float nw = honeLight(uv + vec2(-h.x, h.y)), se = honeLight(uv + vec2(h.x, -h.y));
    float lo = min(lab.x, min(min(min(n, s), min(e, w)), min(min(ne, sw), min(nw, se))));
    float hi = max(lab.x, max(max(max(n, s), max(e, w)), max(max(ne, sw), max(nw, se))));
    // Past them the edge rings only as far as the halo lets it, and never past the lightness of
    // light 7.5 times white (the guard checks' limit is 8) or below black.
    float rimUp = max(min(uKnob.y * (hi - lo), 1.95 - hi), 1e-4);
    float rimDown = max(min(uKnob.y * (hi - lo), lo), 1e-4);
    if (l > hi) l = hi + rimUp * tanh((l - hi) / rimUp);
    if (l < lo) l = lo - rimDown * tanh((lo - l) / rimDown);
    vec3 sharp = min(labToLinear(vec3(l, lab.yz)), vec3(max(7.5, maxChannel(base))));
    return fadeIn(base, sharp, uAmount);
}
