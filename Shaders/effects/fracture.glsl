// Fracture (bit tricks): each screen channel as a whole number of a few bits, and the bits
// themselves played with, so ramps break into steep saw-teeth, bands of the range turn inside
// out, and the three channels part into fringes of colour. Knob A depth (8 bits down to 1, even
// across the knob, blended between neighbouring whole counts so it turns smoothly), knob B twist
// (the bits turned round by 1 to 4 places, the top ones coming back in at the bottom; there is no
// "none", because a value only cut to a few bits is Terrace), knob C flip (bit planes turned over,
// from the finest upward; the top two only in the last fifth of the knob, since turning the top
// plane over inverts half the picture), knob D grain (random bits poured into the planes under
// the top two, new each frame like Silver's grain, so over any patch it averages out). The amount
// fades it in. Thauma's own maths (study note effects-wavefold-and-bits.md: words and formulas
// only): whole numbers and their bits, nothing else.
// `grain` here is a whole number of planes (fractureValue blends between neighbouring counts).
uint fractureBits(float s, int bits, int twist, float flip, int grain, uint noise) {
    uint top = (1u << uint(bits)) - 1u;
    uint v = min(uint(clamp(s, 0.0, 1.0) * float(top + 1u)), top);
    int k = twist % bits;
    if (k > 0) v = ((v << uint(k)) | (v >> uint(bits - k))) & top;
    // Flip: the planes from the finest up to `flip` (in planes, with the next one half turned).
    float planes = flip * float(bits);
    uint whole = (1u << uint(min(int(planes), bits))) - 1u;
    v ^= whole;
    // Grain: random bits in the planes below the top two.
    int room = max(bits - 2, 0);
    uint mask = (1u << uint(clamp(grain, 0, room))) - 1u;
    v ^= noise & mask;
    return v;
}

// One count of grain planes, with the half-turned flip plane blended in.
float fractureFlipped(float s, int bits, int twist, float flip, int grain, uint noise) {
    float a = float(fractureBits(s, bits, twist, flip, grain, noise));
    // The half-turned plane: blended with the next plane over, so the knob never jumps.
    float planes = flip * float(bits);
    int next = int(planes);
    if (next < bits) {
        float b = float(fractureBits(s, bits, twist, float(next + 1) / float(bits), grain, noise));
        a = mix(a, b, planes - float(next));
    }
    return a;
}

float fractureValue(float s, int bits, int twist, float flip, float grain, uint noise) {
    float top = float((1u << uint(bits)) - 1u);
    // Grain planes blended between neighbouring whole counts, so the grain knob turns smoothly
    // instead of in five jumps with dead stretches between (fracture-1). On a whole count it is
    // as it always was.
    float count = grain * float(max(bits - 2, 0));
    int g = int(floor(count));
    float a = fractureFlipped(s, bits, twist, flip, g, noise);
    float f = count - float(g);
    if (f > 0.0) a = mix(a, fractureFlipped(s, bits, twist, flip, g + 1, noise), f);
    return a / top;
}

// One channel at a twist that may be between two whole twists (Colour Split).
float fractureChannel(float s, int lo, int hi, float between, float twist, float flip, float grain, uint noise) {
    int t0 = int(floor(twist));
    float tf = twist - float(t0);
    float a = mix(fractureValue(s, lo, t0, flip, grain, noise), fractureValue(s, hi, t0, flip, grain, noise), between);
    if (tf <= 0.0) return a;
    float b = mix(fractureValue(s, lo, t0 + 1, flip, grain, noise), fractureValue(s, hi, t0 + 1, flip, grain, noise), between);
    return mix(a, b, tf);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec3 s = toScreen(base);
    float depth = mix(8.0, 1.0, uKnob.x);
    int lo = int(floor(depth));
    int hi = min(lo + 1, 8);
    float between = depth - float(lo);
    int twist = 1 + uChoice.y;
    // The flip knob reaches the top two planes only in its last fifth.
    float flip = uKnob.z < 0.8 ? 0.75 * uKnob.z / 0.8 : 0.75 + 0.25 * (uKnob.z - 0.8) / 0.2;
    // The grain's cells: a pixel of a 1080-line picture, never under a real pixel (the old fifth
    // knob's grain size was too fine to see; fracture-2).
    ivec2 cell = ivec2(gl_FragCoord.xy / max(1.0, uPixelScale));
    // Colour Split (the fifth control since effect repair 17): red, green and blue twisted by
    // different amounts. Together at the middle; to the left red is twisted one more place, to the
    // right red one more and blue two more, blended so the knob turns smoothly.
    float lean = 2.0 * uDetail - 1.0;
    vec3 extra = lean < 0.0 ? vec3(-lean, 0.0, 0.0) : vec3(lean, 0.0, 2.0 * lean);
    uint frame = uint(uFrame) * 3u;
    uvec3 noise = uvec3(mixBits(uint(cell.x) + mixBits(uint(cell.y) + mixBits(frame))),
                        mixBits(uint(cell.x) + mixBits(uint(cell.y) + mixBits(frame + 1u))),
                        mixBits(uint(cell.x) + mixBits(uint(cell.y) + mixBits(frame + 2u))));
    vec3 out3;
    for (int c = 0; c < 3; ++c) {
        out3[c] = fractureChannel(s[c], lo, hi, between, float(twist) + extra[c], flip, uKnob.w, noise[c]);
    }
    return fadeIn(base, fromScreen(out3), uAmount);
}
