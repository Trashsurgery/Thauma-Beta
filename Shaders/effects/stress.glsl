// Stress (photoelastic fringes): stressed clear plastic between two crossed polarising filters
// shows nested rainbow fringes, more of them where the stress is higher. Here the stress is how
// fast the picture changes across space, so every edge and gradient is wrapped in coloured fringe
// bands, a strong edge in many bands and a flat part in none, each band parted from the next by a
// dark line, as the fringe orders are. Where the slope runs along the polariser the bands fade, as
// they do in the real thing. Flat parts keep the picture, dimmed to a glassy grey. Strata cuts the
// picture's brightness into bands; Stress follows its slope, whatever the brightness. Knob A
// fringes (one to twelve bands at full stress), knob B sensitivity, knob C colours (rainbow, a
// two-colour orange and blue, or cold), knob D polariser (half a turn across nine tenths of the
// knob; the last tenth sets it turning, once in 30 seconds). The amount fades it in. Thauma's own
// maths (isochromatic fringe orders and the isoclinic dark bands of photoelasticity).
// The softness, in pixels of a 1080-line picture: at the fifth knob's middle the halved picture
// 2's own (what every older look read; it was 5.0 pixels, which read that picture), a third
// to three times that at its ends (effects review repair 10, 12 Nov 2026).
#define kStressSoft (uBlurSigma[2] * exp2((uDetail - 0.5) * 3.0))

// The height the slope is read from: the picture softened between the two nearest halved pictures, so the fifth
// knob glides and the softness is the same share of the screen at every size (it picked one
// picture by number: a two- or three-place switch, dead on small pictures; stress-3, light-print-time-second-2).
float stressHeight(vec2 uv, float level) { return sqrt(clamp(lum(halvedAt(level, uv, false)), 0.0, 1.0)); }

// The fringe colour of order `n` (its fraction is the hue), in one of the three sets.
vec3 stressColour(float n, int set) {
    float h = fract(n);
    vec3 c;
    if (set == 0) {
        c = 0.5 + 0.5 * cos(kTurn * (h + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0)));
    } else if (set == 1) {
        c = mix(vec3(1.0, 0.45, 0.08), vec3(0.1, 0.35, 1.0), 0.5 + 0.5 * cos(kTurn * h));
    } else {
        c = mix(vec3(0.15, 0.95, 0.85), vec3(0.45, 0.25, 1.0), 0.5 + 0.5 * cos(kTurn * h));
    }
    // Dark between the orders, as the fringes are.
    return c * c * (0.55 - 0.45 * cos(kTurn * n));
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float sigma = halvedLevelOf(kStressSoft * uPixelScale);
    vec2 d = 3.0 * uPixelScale / vec2(textureSize(uPicture, 0));
    vec2 slope = vec2(stressHeight(uv + vec2(d.x, 0.0), sigma) - stressHeight(uv - vec2(d.x, 0.0), sigma),
                      stressHeight(uv + vec2(0.0, d.y), sigma) - stressHeight(uv - vec2(0.0, d.y), sigma));
    float stress = length(slope) * mix(1.0, 16.0, uKnob.y);
    // Glass, knob 6 (effect upgrades, train 5, 12 Nov 2026): the glass's thickness, which sets how
    // many fringe orders a stress makes: a quarter at the left, as it always was at the middle, four
    // times at the right.
    float n = stress / (1.0 + stress) * 2.0 * mix(1.0, 12.0, uKnob.x) * exp2((uKnob2.x - 0.5) * 4.0);  // the count eases in, so a hard edge never packs bands finer than it shows
    // The knob's angle (half a turn by nine tenths, which looks as none), and on top the clock's:
    // the engine holds the clock at nothing under nine tenths and runs it from there above, so the
    // turning starts from where the knob left the polariser (finding stress-1, 11 Nov 2026).
    float theta = (min(uKnob.w, 0.9) / 0.9 * 0.5 + uPhase) * kTurn;
    float along = length(slope) > 1e-5 ? sin(2.0 * (atan(slope.y, slope.x) - theta)) : 1.0;
    float w = smoothstep(0.02, 0.12, stress) * mix(1.0, along * along, 0.9);
    float l = lum(base);
    vec3 glass = mix(base, l * vec3(0.85, 0.9, 0.95), 0.5);
    // Where the bands are packed finer than about three pixels each, they fade to their mean colour
    // instead of turning to coloured pixel noise (stress-2, 12 Nov 2026). The mean is exact: eight
    // even steps round a band average the colour, a sum of waves under the eighth.
    float crowd = fwidth(n);
    vec3 band = stressColour(n, uChoice.z);
    if (crowd > 0.25) {
        vec3 mean = vec3(0.0);
        for (int k = 0; k < 8; ++k) mean += stressColour(float(k) / 8.0, uChoice.z);
        band = mix(band, mean / 8.0, smoothstep(0.25, 0.5, crowd));
    }
    vec3 fringe = band * (0.3 + 0.9 * sqrt(min(l, 1.0)));
    return fadeIn(base, mix(glass, fringe, w), uAmount);
}
