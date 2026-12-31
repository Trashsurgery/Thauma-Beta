// Feather (marbled paper): the picture combed like the colours floating on a marbler's bath. Rows
// of tines are drawn through it, dragging it along the tines; what lies near a tine is pulled the
// full way, what lies between two tines only a little, so every outline is pulled into sharp
// feathered points. Patterns: feather (one comb downward), chevron (down, then back up with the
// tines half a spacing over: rows of arrowheads), bouquet (chevron, then a wave drawn across the
// rows) and spiral (the tines run round circles about the middle). The drift slides the tines
// sideways, so the feathers flow without changing shape. Knob A tine spacing (0.03 to 0.2 screen
// heights), knob B pull (0 to 0.2 screen heights), knob C pattern, knob D drift (its own clock: from
// still to one tine a second). The amount fades it in. Thauma's own maths from the textbook: a tine
// stroke as a closed-form displacement, z l / (d + l) at a distance d from the tine (mathematical
// marbling, Lu, Jaffer, Jin, Zhao and Mao, 2012). Every stroke moves points along its tines only,
// so it is undone exactly by moving back by the stroke at the same place.
// l, the stroke's sharpness, a share of the spacing, by the fifth control (Stroke Sharpness): from
// hair-thin drags at the left (0.02) through 0.12 at its middle, as before, to broad soft waves at
// the right (0.68). Its two ends looked alike when it ran only 0.06 to 0.24 (12 Nov 2026).
#define kFeatherSharp (0.12 * exp2((uDetail - 0.5) * 5.0))
const float kFeatherCore = 0.05;    // the spiral's innermost radius, screen heights (the middle never tears)

// How far a stroke moves a point whose place across the tines is `t` (in spacings, tines at the
// half spacings), for spacing s and pull z.
float featherStroke(float t, float s, float z) {
    float d = abs(fract(t) - 0.5) * s;
    float l = kFeatherSharp * s;
    return z * l / (d + l);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float s = mix(0.03, 0.2, uKnob.x);
    float z = mix(0.0, 0.2, uKnob.y);
    float drift = uPhase;  // in tines, wrapping at one (engine_effects.cpp)
    // Angle (knob 6, effect upgrades train D, 13 Nov 2026): the comb's direction, up to a quarter
    // turn either way from downward; the strokes are worked on the turned plane and turned back.
    float combAngle = (uKnob2.x - 0.5) * kHalfTurn;
    vec2 p = turn(toPlane(uv), combAngle);
    int pattern = uChoice.z;
    if (pattern == 3) {
        // Spiral: tines on circles round the middle; each stroke turns the picture along its circle.
        float r = length(p);
        float t = r / s + drift;
        float a = featherStroke(t, s, z) / max(r, kFeatherCore);
        p = turn(p, -a);
    } else {
        // Undone in reverse order: the wave across first, then the strokes along the tines.
        if (pattern == 2) p.x -= 0.25 * s * sin(p.y * kTurn / (2.0 * s) + kTurn * drift);
        float t = p.x / s + drift;
        float move = featherStroke(t, s, z);  // down
        if (pattern >= 1) move -= featherStroke(t + 0.5, s, z);  // back up, half a spacing over
        p.y += move;
    }
    // Cross (knob 7): a second comb drawn across the first, its tines along the first's rows,
    // pulling one way at the left and the other at the right; none at the middle.
    if (abs(uKnob2.y - 0.5) > 1e-4) p.x += (uKnob2.y - 0.5) * 2.0 * featherStroke(p.y / s + drift, s, z);
    p = turn(p, -combAngle);
    vec3 full = mirrored(toUV(p));
    return fadeIn(base, full, uAmount);
}
