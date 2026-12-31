// Crease (wavefold): the picture's lightness folded back on itself, so a smooth gradient turns
// into ridges of light and shade, like the lines of a map. Knob A folds (1 to 32, even by ratio:
// at 1 with the triangle form the picture is as it was; at 8 a ramp from black to white runs up
// and down eight times, four ridges), knob B form (triangle: smooth ridges; sine: soft ripples;
// saw: a torn ramp with a quick drop; square: bold stripes, the edge eased a little), knob C
// colour (from the lightness folded with the colour kept, to each screen channel folded on its own, which fringes), knob D
// drift (the ridges flow through the picture, from still to one wave a second, half a wave for
// the saw and the square; uPhase counts waves). Lightness is read through a small cross of five
// reads that widens with the folds (from four folds up), so the grain of a video does not turn
// into ridges. Square has at most 16 folds: past that it flips at every speck. The amount fades
// it in.
// Thauma's own maths (study note effects-wavefold-and-bits.md: words and formulas only).
const float kCreaseMostSquare = 16.0;
// The saw's rise, of each turn. Until effect repair 17 (12 Nov 2026) the fifth control, Fold Ramp,
// moved it from 0.68 through five sixths at its middle to seven eighths (a cliff above that dropped
// whole areas in one frame; Athron's pick 3a, 11 Nov 2026). The fifth control is now Fold Tilt and
// the saw keeps five sixths.
const float kCreaseRise = 0.83333333;
// Fold Tilt (the fifth control, crease-1): at its ends the folding gains this many waves a screen
// height along a slope, so even flat colour breaks into slanted bands; none at the middle.
const float kCreaseTilt = 3.0;
// The square's flip, eased over this much of the wave's height either side of the middle. A hard
// flip turned each flat area over in one frame (flicker 0.0116 on a still picture with hard edges,
// at any speed); eased like this an area crosses in about four frames at the square's top speed
// and reads 0.0069 (Athron's pick 4a, 11 Nov 2026). 0.02 read 0.0093 and 0.015 was still over.
const float kCreaseSquareEase = 0.03;

// A wave of period 1 that rises from 0 to 1 over its first half, so at one fold the triangle
// gives back what went in.
float creaseWave(float y, int form) {
    float f = fract(y);
    if (form == 0) return 1.0 - abs(1.0 - 2.0 * f);
    if (form == 1) return 0.5 - 0.5 * cos(kTurn * f);
    if (form == 2) {
        // A torn ramp: it rises over most of its turn and drops back over the last sixth, so a
        // drifting drop slides across the picture instead of cutting whole areas at once.
        float u = fract(2.0 * y);
        return u < kCreaseRise ? u / kCreaseRise : (1.0 - u) / (1.0 - kCreaseRise);
    }
    return smoothstep(0.5 - kCreaseSquareEase, 0.5 + kCreaseSquareEase, 1.0 - abs(1.0 - 2.0 * f));
}

float creaseFold(float v, float folds, int form, float tilt) {
    return creaseWave(0.5 * folds * clamp(v, 0.0, 0.9999) + uPhase + tilt, form);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    int form = uChoice.y;
    // Fold Tilt: a slope across the screen added to the folding, down-right below the middle,
    // up-right above it, none at the middle (all four forms).
    float lean = 2.0 * uDetail - 1.0;
    float tilt = kCreaseTilt * abs(lean) * ((uv.x - 0.5) * uAspect + sign(lean) * (uv.y - 0.5));
    float folds = pow(32.0, uKnob.x);
    if (form == 3) folds = min(folds, kCreaseMostSquare);

    // The calm picture the folds read: a cross of five, half a pixel wide at one fold, two and a
    // half at 32 (in 1080p pixels).
    vec2 px = (0.5 + folds / 16.0) * uPixelScale / vec2(textureSize(uPicture, 0));
    vec3 calm = (2.0 * base + texture(uPicture, uv + vec2(px.x, 0.0)).rgb + texture(uPicture, uv - vec2(px.x, 0.0)).rgb +
                 texture(uPicture, uv + vec2(0.0, px.y)).rgb + texture(uPicture, uv - vec2(0.0, px.y)).rgb) / 6.0;

    // Lightness folded, the colour kept and scaled with it, so a dark ridge is dark, not neon. The
    // calm picture comes in from one fold to four, so one fold gives the picture back.
    float calming = clamp((folds - 1.0) / 3.0, 0.0, 1.0);
    calm = mix(base, calm, calming);
    vec3 lab = linearToLab(base);
    float light = linearToLab(calm).x;
    float folded = creaseFold(light, folds, form, tilt);
    lab.yz *= clamp(folded / max(light, 1e-4), 0.0, 2.0);
    lab.x = folded;
    vec3 byLight = labToLinear(lab);

    // Each screen channel folded on its own.
    vec3 s = toScreen(calm);
    vec3 byChannel = fromScreen(vec3(creaseFold(s.r, folds, form, tilt), creaseFold(s.g, folds, form, tilt), creaseFold(s.b, folds, form, tilt)));

    return fadeIn(base, mix(byLight, byChannel, uKnob.z), uAmount);
}
