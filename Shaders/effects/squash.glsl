// Squash (radio microphone compander): the picture pushed through a radio microphone's squash and
// stretch, read along each line of the screen like a signal running left to right. The squash
// follows the level just behind each point (an average of the lightness to its left, the nearest
// part counting most), so short times make halos hug every edge, longer ones smear light off to the
// right of bright things and the longest drag on into the next lines down. The detail band is
// lifted before the squash and only partly lowered after, as a mismatched pair does. Compress alone
// goes flat and bright; expand alone goes contrasty and dead; equal amounts nearly cancel, as a
// working radio microphone does. Knob A compress (up to 2:1), knob B expand (up to 1:2), knob C
// time (from a pixel to a whole line, even by ratio), knob D emphasis (up to 12 dB of lift on the
// detail), knob 6 colour pump (see below). Works on lightness (the square root of luminance) and keeps each colour's hue. The
// amount fades it in. Maths after Compander by Stoatworks Labs (MIT); Thauma's own shader.
const int kSquashTaps = 12;
// Tap k reads tau (k + 0.5)^2 / 32 pixels back and weighs exp(-distance / tau) times the gap to the
// next tap; tau falls out once they are summed to one, so the weights are fixed (taps past the
// twelfth would add under 1%, so there are twelve). The first four are the detail band's own
// envelope.
const float kSquashWeight[12] = float[12](0.05402, 0.10149, 0.13435, 0.14851, 0.14457, 0.12693, 0.10177, 0.07510, 0.05124, 0.03244, 0.01910, 0.01048);
const float kSquashShortWeight = 0.43837;
// The share of the emphasis left after de-emphasis: none at the left, 0.3 at the middle (as it always
// was), and above the middle the de-emphasis turns to more emphasis, up to three times the lift, so
// the ring at every edge shows (effect upgrades, 12 Nov 2026: the top half used to reach only 0.6
// and moved the picture under a third of one percent).
#define kSquashKeep (uDetail <= 0.5 ? 0.3 * (2.0 * uDetail) : 0.3 + (uDetail - 0.5) * 5.4)
const float kSquashMost = 4.0;   // the most the light may be raised, so black never blows up

// The lightness `back` pixels before this one along the scan, wrapping to the end of the line
// above when it runs off the left edge.
float squashY(vec2 px, vec2 size, float back) {
    float x = px.x - back;
    float lines = floor(x / size.x);
    vec2 at = vec2(x - lines * size.x, px.y - lines);  // y counts up the screen, so the line above is +1
    if (at.y >= size.y) return sqrt(lum(texture(uPicture, (px + 0.5) / size).rgb));
    return sqrt(lum(texture(uPicture, (at + 0.5) / size).rgb));
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec2 size = vec2(textureSize(uPicture, 0));
    vec2 px = floor(uv * size);
    float y = sqrt(lum(base));
    // From one pixel of a 1080-line picture to a whole line, so the smear is the same width
    // against the picture at every size (each tap still reads at least one real pixel back).
    float tau = exp(mix(log(uPixelScale), log(size.x), uKnob.z));  // pixels
    // The envelope: an average of the level behind, near taps dense and counting most.
    float env = 0.0, envShort = 0.0;
    for (int k = 0; k < kSquashTaps; ++k) {
        float v = squashY(px, size, max(tau * (float(k) + 0.5) * (float(k) + 0.5) / 32.0, 1.0));
        env += kSquashWeight[k] * v;
        if (k < 4) envShort += kSquashWeight[k] * v;
    }
    envShort /= kSquashShortWeight;
    float lift = uKnob.w * (pow(10.0, 12.0 / 20.0) - 1.0);
    float detail = lift * (y - envShort);
    float ye = y + detail;
    float gc = pow(max(env, 0.02) / 0.5, -0.5 * uKnob.x);
    float gx = pow(max(env * gc, 0.02) / 0.5, 0.5 * uKnob.y);
    float yo = max(ye * gc * gx - (1.0 - kSquashKeep) * detail * gc * gx, 0.0);
    float ratio = min(yo / max(y, 1e-4), sqrt(kSquashMost));
    // Light past white stays under what arrived or 7.5 (the guard checks' 8), capped on the
    // ratio so the colour's hue is kept.
    float peak = maxChannel(base);
    ratio = min(ratio, sqrt(max(7.5, peak) / max(peak, 1e-4)));
    vec3 c = base * ratio * ratio;
    // Colour Pump, knob 6 (effect upgrades, 12 Nov 2026): nothing at its middle. To the right the
    // colour pumps with the light (what the compander lifts goes richer, what it holds down goes
    // greyer), to the left the other way round. The brightest channel never rises past what the
    // squash alone gave, so the light cap above still holds.
    float pump = (uKnob2.x - 0.5) * 2.0;
    if (abs(pump) > 1e-4) {
        float l = lum(c);
        vec3 pumped = max(vec3(l) + (c - vec3(l)) * pow(max(ratio * ratio, 1e-3), pump), vec3(0.0));
        c = pumped * min(1.0, maxChannel(c) / max(maxChannel(pumped), 1e-4));
    }
    return fadeIn(base, c, uAmount);
}
