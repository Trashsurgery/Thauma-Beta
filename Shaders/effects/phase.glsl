// Phase (phase modulation on the picture): each row is read like a tape whose speed depends on
// what it is playing. Parts brighter than the picture round about make the read head run fast and
// darker parts slow it, so bright areas are squeezed and dark ones stretched along the row, and
// the picture bunches and spreads by its own content, as if printed on elastic. Edges stay crisp:
// it is a warp, not a blur. On a still scene the warp is still; it moves only as the picture does.
// The read position is the rate summed from the row's anchor out to the pixel, over 24 samples of
// a softened picture; the anchor stays put and the far end of the row drifts in or out with what
// the row holds (a read past the frame comes back off it, mirrored). Squash and Shear move the
// picture by a fixed shape; Phase's warp is the picture's own brightness, so another scene gives
// another warp. Knob A stretch (none, to bright parts read several times as fast and dark ones
// almost stopped), knob B anchor (left, centre, right, or alternating bands that pull opposite
// ways, breaking upright lines into zigzags), knob C direction (rows, columns, or both), knob D
// smoothing (the warp follows fine content, to only coarse). The amount fades it in. Thauma's own
// maths (phase modulation: a read position that is the running sum of a rate set by the signal).
const int kPhaseSteps = 24;      // samples from the anchor to the point
#define kPhaseBands (24.0 * exp2((uDetail - 0.5) * 3.0))  // the alternating anchor's bands across the frame
const float kPhaseSlowest = 0.15;

// The halved picture whose softness is nearest `sigma` pixels of this picture (by ratio), found
// once, then read by number. The top picture is blurred by 48 pixels of a 1080-line picture
// (phase-1), and is chosen where it always was at 1080 lines (from Smoothing about 0.36); on a
// smaller picture the halved pictures stand for the same share of the screen, so it is chosen at
// the same place there too.
int phaseLevelFor(float sigma) {
    int n = 0;
    for (int k = 1; k <= 4; ++k)
        if (k <= uBlurTop && uBlurSigma[k] * uBlurSigma[k - 1] <= sigma * sigma) n = k;
    return n;
}

vec3 phaseLevel(int n, vec2 uv) {
    if (n == 0) return texture(uBlur0, uv).rgb;
    if (n == 1) return texture(uBlur1, uv).rgb;
    if (n == 2) return texture(uBlur2, uv).rgb;
    if (n == 3) return texture(uBlur3, uv).rgb;
    return texture(uBlur4, uv).rgb;
}

// Where along its line (rows when `down` is false, columns when true) the point `uv` reads from:
// the anchor, plus the rate summed from the anchor out to the point. The halved picture comes in
// as `level`, chosen once by the caller: a choice of picture inside the loop kept the card from
// fetching the 24 samples together, and put Phase both ways on the line of its speed check.
// Knob 6 Flip (effect upgrades train F, 13 Nov 2026), a list of three: 0 the warp the other way
// (bright parts stretched, dark parts squeezed), 1 as it was, 2 every contrast squeezed (what
// stands out from its surroundings either way reads fast, the flat parts slow).
float phaseRead(sampler2D level, vec2 uv, bool down, int anchor, float stretch, float around) {
    float x = down ? uv.y : uv.x;
    float across = down ? uv.x : uv.y;
    if (anchor == 3) anchor = int(mod(floor(across * kPhaseBands), 2.0)) * 2;  // left, right, left...
    float a = float(anchor) * 0.5;
    float step_ = (x - a) / float(kPhaseSteps);
    float sum = 0.0;
    for (int i = 0; i < kPhaseSteps; ++i) {
        float t = a + (float(i) + 0.5) * step_;
        vec2 q = down ? vec2(across, t) : vec2(t, across);
        float l = sqrt(clamp(lum(texture(level, q).rgb), 0.0, 1.0));
        float d = l - around;
        if (uChoice2.x == 0) d = -d;
        else if (uChoice2.x == 2) d = 2.0 * abs(d) - 0.25;
        sum += max(kPhaseSlowest, 1.0 + stretch * d * 3.0);
    }
    return a + sum * step_;
}

float phaseReadAt(int lv, vec2 uv, bool down, int anchor, float stretch, float around) {
    if (lv == 0) return phaseRead(uBlur0, uv, down, anchor, stretch, around);
    if (lv == 1) return phaseRead(uBlur1, uv, down, anchor, stretch, around);
    if (lv == 2) return phaseRead(uBlur2, uv, down, anchor, stretch, around);
    if (lv == 3) return phaseRead(uBlur3, uv, down, anchor, stretch, around);
    return phaseRead(uBlur4, uv, down, anchor, stretch, around);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float stretch = 2.0 * uKnob.x;
    float sigma = mix(8.0, 40.0, uKnob.w) * uPixelScale;
    int lv = phaseLevelFor(sigma);
    // Smoothing (synthesis-time-second-2): near the two places where the picture read goes a step
    // softer, both warps are drawn and blended over a short stretch of the knob, so it turns
    // instead of leaping. Elsewhere, the start included, one warp is drawn as before.
    int other = lv;
    float blend = 0.0;
    if (lv >= 1) {
        float x = log2(sigma * sigma / (uBlurSigma[lv] * uBlurSigma[lv - 1]));  // past the step down to lv
        if (x < 0.25) {
            other = lv - 1;
            blend = 1.0 - smoothstep(-0.25, 0.25, x);
        }
    }
    if (other == lv && lv + 1 <= min(uBlurTop, 4)) {
        float x = log2(sigma * sigma / (uBlurSigma[lv + 1] * uBlurSigma[lv]));  // short of the step up
        if (x > -0.25) {
            other = lv + 1;
            blend = smoothstep(-0.25, 0.25, x);
        }
    }
    // What is bright or dark is told against the softest picture round the pixel: the engine blurs
    // it by 48 pixels of a 1080-line picture, the same share of the screen at every size (phase-1).
    float around = sqrt(clamp(lum(phaseLevel(min(uBlurTop, 4), uv)), 0.0, 1.0));
    int dir = uChoice.z;  // 0 rows, 1 columns, 2 both
    vec2 at = uv;
    if (dir != 1) at.x = phaseReadAt(lv, at, false, uChoice.y, stretch, around);
    if (dir != 0) at.y = phaseReadAt(lv, at, true, uChoice.y, stretch, around);
    vec3 warped = mirrored(at);
    if (blend > 0.0) {
        vec2 at2 = uv;
        if (dir != 1) at2.x = phaseReadAt(other, at2, false, uChoice.y, stretch, around);
        if (dir != 0) at2.y = phaseReadAt(other, at2, true, uChoice.y, stretch, around);
        warped = mix(warped, mirrored(at2), blend);
    }
    return fadeIn(base, warped, uAmount);
}
