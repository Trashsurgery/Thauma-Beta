// Squint: one frame built from two pictures sorted by size. The fine lines (edges, texture) are
// always the live picture, etched on top; the broad light and shade come from another picture: the
// same picture upside down, slid half a frame, or some seconds ago. It reads as a live line drawing
// over the soft glow of a different moment or a different way up. Reversed swaps the roles: live
// broad light under the past's outlines.
// The inputs are listed at the top of shaders/effects/common.glsl.
// Knob A split: uKnob.x, only the finest texture live, to only bold outlines live (32 px).
// Knob B other: uChoice.y, past, reversed, upside down, or slid half a frame.
// Knob C time: uKnob.z, live (a tenth of a second for past and reversed) to 16 seconds ago.
// Knob D fine: uKnob.w, plain lines to a sketchy etching, never white sparks.
// The fifth control, Colour: uDetail, the other picture brings its own colours, to the live colours
// staying with only light and shade borrowed.
// No clock, no bar: the other picture is the input moved in place or in time, so it adds no
// flashes. Built before the soft copies (G4): 17 or 18 reads a pixel.
// Thauma's own maths.

float gSqS;

vec3 squintOther(vec2 q) {
    q = clamp(q, 0.0, 1.0);
    if (gSqS < 0.05) return texture(uPicture, q).rgb;
    if (gSqS < 0.9 && uFastFilled > 0) {
        int i = int(clamp(floor(gSqS * uFastRate + 0.5), 0.0, float(max(uFastFilled - 1, 0))));
        return historySlice(uFast, uFastSlices, uFastHead, q, i);
    }
    if (uSlowFilled > 0) {
        int i = int(clamp(floor(gSqS * uSlowRate + 0.5), 0.0, float(max(uSlowFilled - 1, 0))));
        return historySlice(uSlow, uSlowSlices, uSlowHead, q, i);
    }
    return texture(uPicture, q).rgb;
}

vec3 squintEtch(vec3 d, float gain) {
    float m = abs(lum(d));
    vec3 e = d * (1.0 + (gain - 1.0) * smoothstep(0.01, 0.04, m));
    return 0.73 * tanh(e / 0.73);
}

vec3 runEffect(vec2 uv) {
    vec3 c = texture(uPicture, uv).rgb;
    float a = uAmount;
    if (a <= 0.0) return c;
    // (1) Sizes.
    float sigma = 0.004 * pow(7.5, uKnob.x);
    int other = clamp(uChoice.y, 0, 3);
    float s = 16.0 * pow(uKnob.z, 3.0);
    if (other <= 1) s = max(s, 0.1);
    gSqS = s;
    // (3) Where the other picture is read.
    vec2 q = uv;
    if (other == 2) q = vec2(uv.x, 1.0 - uv.y);
    // (2, 4) The live soft layer and the far soft layer: 8 spiral taps each on one shared spiral.
    // Neighbouring pixels share one spiral, turned only a little from pixel to pixel, so the reads
    // stay close together and quick on the card.
    float ang = 0.6 * cellRandom(ivec2(gl_FragCoord.xy), 0x535155u);
    vec3 Lo = vec3(0.0), Lf = vec3(0.0);
    float wsum = 0.0;
    for (int i = 0; i < 8; ++i) {
        float r = 2.0 * sigma * sqrt((float(i) + 0.5) / 8.0);
        float th = ang + 2.39996 * float(i);
        vec2 o = r * vec2(cos(th) / uAspect, sin(th));
        float w = exp(-2.0 * (float(i) + 0.5) / 8.0);  // the same as exp(-r*r / (2 sigma^2))
        Lo += w * texture(uPicture, clamp(uv + o, 0.0, 1.0)).rgb;
        vec2 qo = q + o;
        if (other == 3) qo = 1.0 - abs(1.0 - mod(qo + vec2(0.5, 0.0), 2.0));
        Lf += w * squintOther(qo);
        wsum += w;
    }
    float wfar = wsum;
    Lo /= wsum; Lf /= wfar;
    // (5, 6) Etch and the hybrid.
    float fine = uKnob.w;
    vec3 o;
    if (other == 1) {
        vec3 src = squintOther(q);
        o = Lo + squintEtch(src - Lf, mix(1.3, 2.6, fine));
    } else {
        o = Lf + squintEtch(c - Lo, mix(1.0, 2.2, fine));
    }
    o = max(o, vec3(0.0));
    // (7) Colour.
    vec3 labO = linearToLab(o), labC = linearToLab(max(c, vec3(0.0)));
    vec2 liveAb = labC.yz * min(1.0, (labO.x + 0.02) / (labC.x + 0.02));
    labO.yz = mix(labO.yz, liveAb, uDetail);
    o = max(labToLinear(labO), vec3(0.0));
    // (8) Soft clamp.
    o = min(o, vec3(maxChannel(c) + 0.2));
    return fadeIn(c, o, a);
}
