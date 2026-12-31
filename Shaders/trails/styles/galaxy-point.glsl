// Galaxy, loop style 22 (src/styles/galaxy.inc), the carry: where the memory is read from. The
// memory's soft lightness round the pixel (the centre and eight points on a ring of 0.08 screen
// heights) gives its age against the trails' limit, as Iris measures it; the older, the further
// the point turns round the loop's centre this pass: up to 12 degrees a pass at full swirl (knob
// A, squared), raised to the age curve (knob B: 3 at low, so only the faintest turn; 0.5 at high,
// so all but the freshest turn). Arms (knob C, rests at 0) bunch the turn by angle round the
// centre, two to five times round, deeper with the knob, so the turning past piles into spiral
// arms where it turns slowest. Gravity (knob D, rests at 0) pulls the old past towards the centre,
// up to 3% of its distance a pass, so it falls into the core and piles up bright there. Why it
// cannot see-saw: the turn depends on a lightness that changes over at least 0.08 screen heights,
// and the read point moves at most 0.04 screen heights a pass (the cap on r times theta, and on
// the fall), half of that, so the move never folds over itself and a pixel cannot flip between two
// sources from pass to pass. Do not raise either cap. Written for Thauma.
//
// Galaxy rework (15 Nov 2026, 1.1, docs/design/carry-galaxy.md; Athron picked all three), knobs G
// and H, both resting at 0 where the lines below change nothing. Inner spin (G): the middle turns
// faster than the edges, as a real galaxy does: up to four times the turn at the centre, falling
// to less than half of it at the edges, but never past the turn full swirl gives (12 degrees a
// pass), so the cap above and the fold argument below hold as they are. Twist (H): the arms curve
// into spirals, the arm pattern turning with the log of the distance from the centre; with Arms
// at 0 it brings in two arms of its own, as deep as the twist. Fold: the turn only moves a point
// round its own circle, so the move folds only where the turn changes faster than one radian per
// radian round the circle; that rate is the turn times the arm count times the arm depth. Twist
// shifts the pattern along the radius, which does not raise it, and inner spin cannot lift the
// turn past full swirl's. With Arms at 0, twist's own arms (two, depth at most 1) reach a rate of
// 0.42 a pass of 1/60 s at full swirl: under what Arms alone already reached before (1.05 at its
// top), not a new worst case; at frame rates under about 25 a second that rate, like Arms', can pass
// 1. strobe-style-galaxy-every-knob-top plays every knob at its top.
vec2 styleGalaxyPoint(vec2 q) {
    const float ring = 0.08;
    vec2 at = q + uCentre;
    vec3 sum = fetch(uPrevious, toUV(at)).rgb;
    for (int i = 0; i < 8; ++i) {
        float a = float(i) * (kTurn / 8.0);
        sum += fetch(uPrevious, toUV(at + ring * vec2(cos(a), sin(a)))).rgb;
    }
    float age = 1.0 - clamp(lum(sum / 9.0) / max(uLimit, 1e-3), 0.0, 1.0);
    float curve = mix(3.0, 0.5, uStyleKnob.y);
    float old = pow(age, curve);
    float theta = radians(12.0) * uStyleKnob.x * uStyleKnob.x * old * uFrames;
    float r = max(length(q), 1e-3);
    float inner = uStyleKnobGHI.x;
    if (inner > 0.0) theta = min(theta * mix(1.0, 4.0 * exp(-6.0 * r), inner), radians(12.0) * uFrames);
    float arms = uStyleKnob.z;
    float twist = uStyleKnobGHI.y;
    if (arms > 0.0 || twist > 0.0) {
        float count = 2.0 + floor(arms * 3.99);
        float depth = max(min(1.0, 2.0 * arms), twist);
        theta *= 1.0 + depth * cos(count * (atan(q.y, q.x) + 4.0 * twist * log(r)));
    }
    theta = min(theta, 0.04 / r);
    float fall = min(0.03 * uStyleKnob.w * old * uFrames, min(0.5, 0.04 / r));
    return turn(q, -theta) * (1.0 + fall);  // read from farther out: the past falls inward
}
