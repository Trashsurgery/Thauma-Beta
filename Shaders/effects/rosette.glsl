// Rosette (kaleidoscope): the picture is cut into mirrored slices round the middle. Knob A the
// number of slices (2..16), knob B turning (centre = still), knob C zoom, knob D an orb: the
// middle bulges like a glass ball. Points slide into place over the lower half of the amount.
// Knob 6 Centre (effect upgrades train F, 13 Nov 2026): where the slices meet, up to 40% of the
// screen's width either way from the middle, which is the middle of the knob.
vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec2 centre = vec2((uKnob2.x - 0.5) * 0.8 * uAspect, 0.0);
    vec2 p = toPlane(uv) - centre;
    float slices = float(2 + uChoice.x);
    float zoom = exp2((uKnob.z - 0.5) * 2.0);
    float r = length(p) / zoom;
    float a = atan(p.y, p.x) + uPhase;
    float wedge = kTurn / slices;
    a -= wedge * floor(a / wedge);
    a = abs(a - 0.5 * wedge);  // every other slice mirrored, so slices meet without a seam
    float ball = 0.32 * exp2((uDetail - 0.5) * 4.0);
    if (uKnob.w > 0.0 && r < ball) {
        float x = r / ball;
        r = mix(r, ball * (1.0 - sqrt(max(0.0, 1.0 - x * x))), uKnob.w);
    }
    vec2 q = r * vec2(cos(a), sin(a));
    // The slide finishes half way up the amount, so from there the slices are whole and the amount
    // only fades them in (rosette-1, 12 Nov 2026: at the starting 0.6 it was a smeared double picture).
    vec2 s = mix(p, q, smoothstep(0.0, 0.5, uAmount)) + centre;
    return fadeIn(base, mirrored(toUV(s)), uAmount);
}
