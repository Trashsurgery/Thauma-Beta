// Resonance (a synthesiser's filter on the picture): a resonant low-pass. Detail finer than the
// cutoff melts away, but detail right at the cutoff's size is boosted until it rings, with a light
// and a dark fringe either side of every edge of that size; one size of feature stands out,
// haloed, while everything finer goes soft. Sweep the cutoff and different sizes ring in turn,
// like a filter sweep. The picture's blur at the cutoff is the low-pass; the difference between
// two blurs a little finer and a little coarser than it is the band at the cutoff, and a second
// band half a step finer, taken away at half strength, puts the fringes either side, as a
// second-order filter's ringing does. The drive pushes the ringing harder and saturates it softly
// instead of clipping it. Veil is a plain blur with nothing ringing; Hone sharpens every size.
// Knob A cutoff (coarse at the left, fine at the right), knob B resonance, knob C drive, knob D
// sweep (still, to the cutoff swinging a third of the knob either way once every 2 seconds). The
// amount fades it in. Thauma's own maths (a resonant low-pass filter, carried from sound to the
// blur).
const float kResonanceFinest = 1.5;   // the cutoff's blur at the fine end, in pixels of a 1080-line picture
const float kResonanceCoarsest = 48.0;

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float tri = 4.0 * abs(fract(uPhase) - 0.5) - 1.0;  // -1..1, once round a sweep
    // The swing grows in over the sweep knob's first tenth, so leaving 0 never jumps the cutoff
    // (resonance-1); from a tenth up it swings as it always did.
    float cut = clamp(uKnob.x + 0.6 * uDetail * tri * smoothstep(0.0, 0.1, uKnob.w), 0.0, 1.0);
    float sigma = kResonanceFinest * pow(kResonanceCoarsest / kResonanceFinest, 1.0 - cut) * uPixelScale;
    vec3 low = blurredBy(sigma, uv, base);
    // Band, knob 6 (effect upgrades, train 5, 12 Nov 2026): the filter's width, the step between the
    // two blurs whose difference is the band: 1.62 at the middle as it always was, a narrow 1.07 at
    // the left (a sharp ring at one size), a wide 2.46 at the right (a broad soft ring).
    // At the middle the old constants stand, so the saved looks' maths is the same to the bit.
    float band = 1.62, deepest = 2.64;
    if (abs(uKnob2.x - 0.5) > 1e-4) {
        band = 1.62 * exp2((uKnob2.x - 0.5) * 1.2);
        deepest = band * 1.63;
    }
    vec3 finer = blurredBy(sigma / band, uv, base);
    vec3 coarser = blurredBy(sigma * band, uv, base);
    vec3 finest = blurredBy(sigma / deepest, uv, base);
    vec3 ringing = (finer - coarser) - 0.5 * (finest - low);
    // The drive pushes the ringing harder and saturates it softly: small fringes grow, strong
    // ones level off instead of clipping to white or black.
    float drive = mix(1.0, 4.0, uKnob.z);
    vec3 full = low + 1.5 * tanh(drive * uKnob.y * 6.0 * ringing / 1.5) / sqrt(drive);
    return fadeIn(base, full, uAmount);
}
