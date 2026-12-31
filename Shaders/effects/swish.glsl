// Swish (spin and slide blur): the picture smeared as if the camera swung while the shutter was
// open: turned about a point and slid along a line, together. Knob A spin (none to a sixth of a
// turn), knob B slide (none to 0.4 screen heights), knob C the slide's angle (the middle level,
// both ends upright), knob D where the spin turns about (left to right). Spin alone smears round
// the point, slide alone along the line, both together along curves. The amount fades the smeared
// picture in. Zooming streaks are Rush's.
// Knob 6 Ghosts and knob 7 Lights (effect upgrades train F, 13 Nov 2026). Ghosts: the taps thin
// out to a few whole copies, two (the smear's ends) at the left and four at the right, an even
// smear in the middle. Lights: to the right only what is brighter than the picture under it is
// kept of the smear (the bright parts streak over a sharp picture), to the left only what is
// darker; the whole smear in the middle.
const int kSwishTaps = 24;

// From pixi-filters radial-blur.frag and motion-blur.frag (https://github.com/pixijs/filters), MIT,
// Copyright (c) 2013-2025 Mathew Groves, Chad Engler. Changed for Thauma: the turn and the slide in
// one sum of equal taps centred on the pixel (so the picture stays where it is), each pixel's taps
// started from a fixed 4 by 4 pattern so a still picture never shimmers, sizes in screen heights,
// the plane folded back at the edges.
vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float spin = kTurn / 6.0 * uKnob.x * uKnob.x;
    float slide = 0.4 * uKnob.y * uKnob.y;
    float angle = (uKnob.z - 0.5) * kHalfTurn;
    vec2 along = slide * vec2(cos(angle), sin(angle));
    vec2 centre = vec2((0.2 + 0.6 * uKnob.w - 0.5) * uAspect, uDetail - 0.5);
    vec2 p = toPlane(uv) - centre;
    // The first tap's turn, then one fixed turn a tap (pixi's rotation matrix), so no tap needs a
    // sine of its own.
    float start = pattern4(gl_FragCoord.xy);
    float t = start / float(kSwishTaps) - 0.5;
    vec2 q = turn(p, spin * t);
    float a = spin / float(kSwishTaps);
    mat2 step = mat2(cos(a), sin(a), -sin(a), cos(a));
    float ghostAmt = abs(uKnob2.x - 0.5) * 2.0;
    float ghostN = uKnob2.x < 0.5 ? 2.0 : 4.0;
    vec3 sum = vec3(0.0);
    float weight = 0.0;
    for (int i = 0; i < kSwishTaps; ++i) {
        float w = 1.0;
        if (ghostAmt > 1e-4) {
            // A comb with ghostN teeth over the taps' span (t runs -0.5 to 0.5), eighth power so each copy is sharp.
            float comb = 0.5 + 0.5 * cos(kTurn * (t + 0.5) * (ghostN - 1.0));
            comb *= comb;
            comb *= comb;
            comb *= comb;
            w = mix(1.0, comb, ghostAmt);
        }
        sum += w * mirrored(toUV(q + along * t + centre));
        weight += w;
        q = step * q;
        t += 1.0 / float(kSwishTaps);
    }
    vec3 smear = sum / max(weight, 1e-4);
    if (uKnob2.y > 0.5 + 1e-4) smear = mix(smear, max(smear, base), (uKnob2.y - 0.5) * 2.0);
    else if (uKnob2.y < 0.5 - 1e-4) smear = mix(smear, min(smear, base), (0.5 - uKnob2.y) * 2.0);
    return fadeIn(base, smear, uAmount);
}
