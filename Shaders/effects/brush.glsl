// Brush (strokes): the picture redrawn as streaky brush strokes that follow its own outlines.
// The way the picture's lightness slopes at each pixel gives the outline's direction there (along
// the outline, a quarter turn from the slope); the picture is then smeared along that direction,
// and a fixed grain smeared the same way gives each stroke its bristle streaks (line integral
// convolution, Cabral and Leedom 1993). Where the picture is flat and has no outline, the strokes
// lie on a diagonal. Knob A length (the stroke 4 to 48 pixels of a 1080-line picture), knob B grain
// (smooth smears, to deep bristle streaks), knob C cross (strokes along the outlines, to strokes
// across them, combing the edges out), knob D follow (strokes that follow the finest detail, to
// strokes that follow only the broad shapes). The amount fades the strokes in. Thauma's own maths
// from the published method.
const int kBrushReads = 8;               // reads each side of the pixel along the stroke
// The grain's cells, in 1080-line pixels: 1.5 at the middle of knob 6, bristle width (effect
// upgrades, train 4, 12 Nov 2026), as it always was; 0.75 at the left (fine), 3 at the right (coarse).
#define kBrushGrainCell (1.5 * exp2((uKnob2.x - 0.5) * 2.0))
#define kBrushGrainDepth (0.9 * uDetail)     // how far the bristle streaks lighten and darken the paint

float brushLight(vec2 uv) { return sqrt(lum(texture(uPicture, uv).rgb)); }

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec2 texel = 1.0 / vec2(textureSize(uPicture, 0));
    // The slope, measured over 1 to 8 pixels of a 1080-line picture either side.
    float reach = mix(1.0, 8.0, uKnob.w) * uPixelScale;
    vec2 d = reach * texel;
    vec2 slope = vec2(brushLight(uv + vec2(d.x, 0.0)) - brushLight(uv - vec2(d.x, 0.0)),
                      brushLight(uv + vec2(0.0, d.y)) - brushLight(uv - vec2(0.0, d.y)));
    // Along the outline, turned towards across it by the cross knob; on flat picture the diagonal
    // takes over smoothly, so a stroke never spins where there is nothing to follow.
    vec2 along = vec2(-slope.y, slope.x);
    float strength = length(along);
    vec2 dir = normalize(along / max(strength, 1e-6) * smoothstep(0.0, 0.02, strength) + vec2(0.7071, 0.7071) * 1e-3);
    dir = turn(dir, uKnob.z * 0.5 * kHalfTurn);
    float len = mix(4.0, 48.0, uKnob.x * uKnob.x) * uPixelScale;
    vec2 stepUV = dir * len / float(2 * kBrushReads) * texel;
    vec2 stepPx = dir * len / float(2 * kBrushReads) / uPixelScale;  // in 1080-line pixels
    // On a picture under 1080 lines the grain and its streaks keep the size in real pixels they
    // have at 1080 lines (the cell 1.5 real pixels), so they stay bristle streaks, not snow; the
    // picture's own smear keeps its length against the picture.
    float grainScale = max(1.0, 1.0 / uPixelScale);
    vec2 here = gl_FragCoord.xy / uPixelScale / grainScale;
    stepPx /= grainScale;
    // Weighed most at the pixel and fading to the stroke's ends.
    vec3 paint = base;
    float weights = 1.0, squares = 1.0;
    float grain = cellRandom(ivec2(floor(here / kBrushGrainCell)), 41u) - 0.5;
    for (int i = 1; i <= kBrushReads; ++i) {
        float w = 1.0 - float(i) / float(kBrushReads + 1);
        paint += w * (texture(uPicture, uv + stepUV * float(i)).rgb + texture(uPicture, uv - stepUV * float(i)).rgb);
        grain += w * (cellRandom(ivec2(floor((here + stepPx * float(i)) / kBrushGrainCell)), 41u) +
                      cellRandom(ivec2(floor((here - stepPx * float(i)) / kBrushGrainCell)), 41u) - 1.0);
        weights += 2.0 * w;
        squares += 2.0 * w * w;
    }
    paint /= weights;
    // The grain summed along the stroke, scaled to spread by about one whatever the weights (a
    // plain random number spreads by 0.29).
    float streak = grain / (0.2887 * sqrt(squares));
    vec3 lab = linearToLab(paint);
    lab.x *= 1.0 + kBrushGrainDepth * uKnob.y * clamp(streak, -1.5, 1.5) * 0.5;
    // Streaks on light past white stay under what the stroke already holds (the guard checks' 8).
    vec3 full = min(labToLinear(lab), vec3(max(7.5, maxChannel(paint))));
    return fadeIn(base, full, uAmount);
}
