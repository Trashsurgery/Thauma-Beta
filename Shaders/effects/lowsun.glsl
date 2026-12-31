// Lowsun (long shadows): the picture's lightness becomes the height of a land, and a sun sitting
// low over it casts long shadows across it, so faces, letters and shapes throw shadows over
// whatever lies beside them. The picture itself never moves: only its shadows are painted on. Each
// pixel marches towards the sun over the land (16 steps of a 24th of the screen's height, started
// a fixed dither step apart so a still picture never shimmers) and asks how far the land rises
// above its ray; the ray climbs at the sun's height, and the shadow's edge softens with the
// distance from what casts it. The land is read from a softened picture so the march is smooth.
// Slopes that face the sun get a thin warm rim, which keeps the land readable. Knob A height
// (flat, to a quarter of the screen's height), knob B the sun's direction (once round over the
// first nine tenths; the last tenth sets it circling, once in 20 seconds), knob C the sun's height
// (2 degrees, the longest shadows, to 40), knob D ink (how dark the shadows are; they never fall
// below a tenth of the picture). The amount fades it in. Thauma's own maths (height-field shadows
// by ray march, as terrain renderers cast them).
// Knob 6 sun path (flagship lift, 12 Nov 2026): the sun swings to and fro across the sky on the
// bar, once every four bars, either side of where knob B put it, over an arc that grows with the
// knob to a whole turn at the top (a half turn each way), so the shadows wheel round with the
// music. It rests at 0, where the sun stands as it always did. The swing is at its far end on the
// round's first downbeat (a cosine), so turning the knob while the bar clock stands moves the sun.
const float kLowsunStep = 1.0 / 24.0;  // the march's step, in screen heights
const int kLowsunSteps = 16;
#define kLowsunFloor (0.2 * uDetail)        // the darkest a shadow gets, as a share of the picture
const float kLowsunSoft = 4.0;         // the land's softness at the pixel, in pixels of a 1080-line picture
const float kLowsunMarchSoft = 18.0;   // and along the march, about half a step, so thin lines are never stepped over

// The halved picture whose softness is nearest `sigma` pixels of this picture (by ratio), found
// once, then read by number.
// The top picture counts at the softness the engine blurred it to (uBlurWide), not its halving
// alone: it is blurred on to 48 pixels or more (effects review repair 9, sundog-1, lowsun-1, 12 Nov 2026).
int lowsunLevelFor(float sigma) {
    int n = 0;
    for (int k = 1; k <= 4; ++k)
        if (k <= uBlurTop && (k == uBlurTop ? uBlurWide : uBlurSigma[k]) * uBlurSigma[k - 1] <= sigma * sigma) n = k;
    return n;
}

vec3 lowsunLevel(int n, vec2 uv) {
    if (n == 0) return texture(uBlur0, uv).rgb;
    if (n == 1) return texture(uBlur1, uv).rgb;
    if (n == 2) return texture(uBlur2, uv).rgb;
    if (n == 3) return texture(uBlur3, uv).rgb;
    return texture(uBlur4, uv).rgb;
}

float lowsunLand(vec2 uv, int n) { return sqrt(clamp(lum(lowsunLevel(n, uv)), 0.0, 1.0)); }

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float height = 0.25 * uKnob.x;
    // The knob's direction (a whole turn by nine tenths), and on top the clock's: the engine holds
    // the clock at nothing under nine tenths and runs it from there above, so the circling starts
    // from where the knob left the sun (finding lowsun-2, 11 Nov 2026).
    float a = (min(uKnob.y, 0.9) / 0.9 + uPhase) * kTurn;
    // The sun's path: a smooth swing of up to a half turn each way, four bars a round (the bar count
    // wraps at 16, a whole number of rounds, so it never jumps).
    if (uKnob2.x > 0.0) a += uKnob2.x * kHalfTurn * cos(kTurn * (uBarCount + uBarPhase) / 4.0);
    vec2 sun = vec2(cos(a), sin(a));                 // on the plane, in screen heights
    vec2 step_ = sun * kLowsunStep / vec2(uAspect, 1.0);  // the same, in picture coordinates
    float climb = tan(radians(mix(2.0, 40.0, uKnob.z))) * kLowsunStep;
    int sharp = lowsunLevelFor(kLowsunSoft * uPixelScale), soft = lowsunLevelFor(kLowsunMarchSoft * uPixelScale);
    float h0 = height * lowsunLand(uv, sharp);
    // Each pixel starts its march a dither step on (a 4 by 4 pattern of real pixels). At 1080 lines
    // that pattern is too fine to see; on a smaller picture it showed as a checker along every
    // shadow's edge (lowsun-4), so there each pixel marches two or four times, from starts spread
    // evenly through the step, and keeps the average: a picture under 810 lines marches twice,
    // under 405 lines four times. A small picture has few pixels, so it costs no more than 1080.
    int marches = uPixelScale >= 0.75 ? 1 : uPixelScale >= 0.375 ? 2 : 4;
    float first = pattern4(gl_FragCoord.xy);
    float o = 0.0;
    for (int q = 0; q < 4; ++q) {
        if (q >= marches) break;
        float start = fract(first + float(q) / float(marches));
        float shade = 0.0;
        for (int k = 0; k < kLowsunSteps; ++k) {
            float s = float(k) + start + 0.5;
            vec2 at = clamp(uv + s * step_, 0.0, 1.0);  // beyond the frame the land goes on as its edge
            float above = height * lowsunLand(at, soft) - (h0 + s * climb);
            // The shadow's edge softens with distance from what casts it, as a real sun's does.
            shade = max(shade, above / (0.08 * height + 0.01 * s * kLowsunStep));
        }
        o += clamp(shade, 0.0, 1.0);
    }
    o = height > 0.0 ? o / float(marches) : 0.0;
    // The rim: slopes facing the sun, over a pixel and a half of a 1080-line picture either side.
    vec2 d = 1.5 * uPixelScale / vec2(textureSize(uPicture, 0));
    vec2 slope = vec2(lowsunLand(uv + vec2(d.x, 0.0), sharp) - lowsunLand(uv - vec2(d.x, 0.0), sharp),
                      lowsunLand(uv + vec2(0.0, d.y), sharp) - lowsunLand(uv - vec2(0.0, d.y), sharp));
    float facing = length(slope) > 1e-4 ? max(0.0, dot(-normalize(slope), sun)) * smoothstep(0.0, 0.02, length(slope)) : 0.0;
    float ink = uKnob.w;
    vec3 full = base * (1.0 - (1.0 - kLowsunFloor) * ink * o) + 0.15 * ink * (1.0 - o) * facing * base * vec3(1.0, 0.85, 0.6);
    return fadeIn(base, full, uAmount);
}
