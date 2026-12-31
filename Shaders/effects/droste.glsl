// Droste (picture inside itself): the picture curled into endless copies of itself, each one a
// fixed share smaller, round the middle of the screen. Distance from the middle is measured as
// its logarithm, where a copy that is `size` times smaller is a fixed step further in, so the
// copies repeat forever towards the middle (the log-polar picture of the Droste effect, de Smit
// and Lenstra 2003, "The mathematical structure of Escher's Print Gallery"). Knob A form: rings
// (copies nested in circles), spiral (the copies winding inwards as one spiral arm, as in Escher's
// print), tunnel (the picture wrapped round the inside of an endless tunnel, mirrored so it has no
// seam) or planet (the picture's bottom edge rolled into a small round world). Knob B size (each
// copy 1.6 to 8 times smaller; the tunnel's repeat; the planet's size), knob C turn (the whole
// thing turned, once round across the knob), knob D speed (its own clock, from still to a copy
// sliding inwards every two seconds; the planet turns instead). Where one copy meets the next the
// two are crossfaded, so the seam is a soft ring. Reads off the picture fold back at its edges.
// The amount fades it in. Thauma's own maths from the published construction.
const float kDrosteOuter = 1.0;  // the outer copy's edge, in screen heights from the middle (the corners)
const float kDrosteSeam = 0.15;  // the share of each copy crossfaded into the next (the fifth control's middle before 12 Nov 2026)
// The fifth control (Twist, droste-1, 12 Nov 2026; as Copy Seam it did nothing in tunnel and
// planet): none at its middle, either way from it, on all four forms. Each copy further in is
// turned a little more, by up to a radian for each e-fold of distance, so the copies swirl.
float drosteTwist() { return (uDetail - 0.5) * 2.0; }

vec3 drosteRead(vec2 p) { return mirrored(toUV(p)); }

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec2 p = toPlane(uv);
    float r = max(length(p), 1e-5);
    float angle = atan(p.y, p.x) + uKnob.z * kTurn + drosteTwist() * log(r / kDrosteOuter);
    float ratio = mix(1.6, 8.0, uKnob.y * uKnob.y);
    float stepLog = log(ratio);
    int form = uChoice.x;
    vec3 full;
    if (form <= 1) {
        // Rings and spiral: s counts copies outwards from the outer copy's inner edge; going once
        // round shifts the spiral by a whole copy, so it closes on itself with no seam.
        float s = log(r / kDrosteOuter) / stepLog + 1.0 + uPhase;
        if (form == 1) s += atan(p.y, p.x) / kTurn;
        float f = fract(s);
        vec2 dir = vec2(cos(angle), sin(angle));
        float here = kDrosteOuter * pow(ratio, f - 1.0);
        full = drosteRead(dir * here);
        float w = smoothstep(1.0 - kDrosteSeam, 1.0, f);
        if (w > 0.0) full = mix(full, drosteRead(dir * here / ratio), w);
    } else if (form == 2) {
        // Tunnel: round the tunnel is across the picture (twice, the second time mirrored), along
        // it is up the picture, repeating every copy's step.
        float along = log(r / kDrosteOuter) / stepLog * 0.5 + uPhase;
        vec2 t = vec2(angle / kTurn * 2.0, along * 2.0);
        // The far end, where the copies get too small to see, fades to the picture's own middle.
        full = mix(texture(uPicture, vec2(0.5)).rgb, mirrored(t), smoothstep(0.0, 0.1, r));
    } else {
        // Planet: the picture's bottom edge at the middle, its top at the planet's rim and beyond,
        // round the world twice (the second time mirrored); the clock turns the world.
        float rim = mix(0.2, 0.9, uKnob.y);
        vec2 t = vec2((angle / kTurn + uPhase) * 2.0, r / rim);
        full = mirrored(t);
    }
    return fadeIn(base, full, uAmount);
}
