// Nipkow (mechanical television, 1920s): a spinning disc with a spiral of holes scans the picture
// in about thirty upright lines, lit by a flat neon lamp. The picture shows in a small tall window
// in the middle of a dark frame, three wide by seven high, made of upright strips that bend a
// little (the holes travel on arcs of the disc); each strip is a column of the soft spot's light,
// brighter or darker as the picture is, in the lamp's single colour with the neon's steep
// response. The window wobbles and its arcs breathe as the disc runs a little out of true (0.7 a
// second), and the lamp flickers by at most 4%, three times a second. Phosphor is a full-colour
// picture tube; Nipkow is a narrow window of one-colour strips on black. Knob A lines (24 to 60),
// knob B spot size (a sharp spot, to a soft one that smears down each strip), knob C lamp (cold
// mercury blue at the left, orange neon in the middle, white at the right), knob D disc wobble.
// The amount fades it in, from the picture to the window. Thauma's own maths from the published
// principle of the scanning disc (one hole a line, on a spiral).
// The window's height, in screen heights: 0.9 at the middle of knob 6, window (effect upgrades,
// train 5, 12 Nov 2026), as it always was; half that at the left, twice at the right (past the screen).
#define kNipkowTall (0.9 * exp2((uKnob2.x - 0.5) * 2.0))
const float kNipkowWide = 3.0 / 7.0;    // its width, as a share of its height
#define kNipkowSag (0.05 * uDetail)         // how far the arcs bow, in screen heights
const float kNipkowWobble = 0.7;        // the disc's wobble, a second
const float kNipkowFlicker = 3.0;       // the lamp's flicker, a second

vec3 nipkowLamp(float k) {
    const vec3 mercury = vec3(0.55, 0.75, 1.0), neon = vec3(1.0, 0.45, 0.1), white = vec3(1.0, 0.95, 0.88);
    return k < 0.5 ? mix(mercury, neon, k * 2.0) : mix(neon, white, k * 2.0 - 1.0);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float t = uPhase;  // seconds
    float wob = sin(kTurn * kNipkowWobble * t);
    vec2 p = toPlane(uv);
    p.x -= uKnob.w * 0.006 * sin(kTurn * kNipkowWobble * t + 0.5);
    // Width and Height (knobs 8 and 9, set B, 15 Nov 2026): the window stretched on its own, at their
    // middle as before; four tenths as wide to nearly two and a half times as wide (a broad letterbox
    // of strips), half as tall to twice as tall.
    float tall = kNipkowTall * exp2((uKnob2.w - 0.5) * 2.0), wide = kNipkowTall * kNipkowWide * exp2((uKnob2.z - 0.5) * 2.6);
    float y = p.y / (0.5 * tall);  // -1 at the window's foot to 1 at its head
    float sag = kNipkowSag * (1.0 + 0.4 * uKnob.w * wob);
    float lines = floor(mix(24.0, 60.0, uKnob.x) + 0.5);
    float across = (p.x - sag * y * y + 0.5 * wide) / wide * lines;  // in lines from the window's left
    float k = floor(across), u = across - k - 0.5;
    // What the spot passed over: the picture at the line's middle, smeared down the line.
    vec2 at = toUV(vec2((k + 0.5) / lines * wide - 0.5 * wide, p.y));
    float smear = mix(2.0, 40.0, uKnob.y) * uPixelScale;
    float l = lum(blurredBy(smear, clamp(at, 0.0, 1.0), texture(uPicture, clamp(at, 0.0, 1.0)).rgb));
    float spot = 0.2 + 0.8 * (1.0 - smoothstep(mix(0.15, 0.35, uKnob.y), 0.5, abs(u)));  // a soft spot also fills more of its strip
    float lamp = pow(min(l, 2.0), 1.4) * 1.3 * (1.0 + 0.04 * sin(kTurn * kNipkowFlicker * t));
    // The window's edges, soft over a little of the screen.
    float inside = (1.0 - smoothstep(-0.004, 0.004, abs(p.y) - 0.5 * tall)) *
                   (1.0 - smoothstep(-0.004, 0.004, abs(p.x - sag * y * y) - 0.5 * wide));
    // Second Colour, knob 7 (train 5): nothing at its middle; every other line takes a second neon,
    // the lamp's colour turned half way round the hues to the right (two-tone), a quarter to the left.
    vec3 lampColour = nipkowLamp(uKnob.z);
    float two = (uKnob2.y - 0.5) * 2.0;
    if (abs(two) > 1e-4 && mod(k, 2.0) == 1.0) lampColour = mix(lampColour, turnHue(lampColour, two > 0.0 ? kHalfTurn : 0.25 * kTurn), abs(two));
    vec3 full = lampColour * lamp * spot * inside;
    return fadeIn(base, full, uAmount);
}
