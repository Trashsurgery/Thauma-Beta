// Timefield (a field of times): every part of the screen shows the picture as it was a moment
// ago, and a pattern says how long ago for each part, so moving things smear and lag where the
// pattern reaches back. Knob C the pattern: lines (time runs across the screen, as Timeslice
// did), rings (the middle lags behind the edges, as Undertow did), rings out (the edges lag, the
// middle is live), ribbon (lines reaching back up to eight seconds, so a slow pan or a turn smears
// into a long ribbon; past a second it reads the soft history, eight pictures a second), and
// colour lines, colour rings and colour rings out (the same, with red, green and blue from three
// moments: red as far back as the pattern says, green two thirds of that, blue a third, so
// anything moving leaves fringes of colour and anything still stays as it is). Knob A the
// direction time runs across the screen (lines, ribbon, colour lines). Knob B reach: the longest
// delay, 0.1 to 1 second from the fast history (ribbon: 1 to 8 seconds). Knob D size: for lines how
// much of the screen the step through time takes (the middle: the whole screen, as Timeslice
// did); for rings how far out the slow part reaches. The amount lays the delayed picture over the
// present in OkLab, like most effects, so 10% looks a tenth of the way. With knob D in the middle,
// lines is Timeslice's maths exactly, and rings is Undertow's, so old looks play as they did.
// Thauma's own maths (study notes effect-delay-map.md and effect-fringe.md: words and formulas only).
const int kTimefieldRibbon = 3;

float timefieldLines(vec2 p) {
    float angle = uKnob.x * kTurn;
    vec2 dir = vec2(cos(angle), sin(angle));
    float extent = (abs(dir.x) * 0.5 * uAspect + abs(dir.y) * 0.5) * exp2(2.0 * (uKnob.w - 0.5));
    return clamp(0.5 + 0.5 * dot(p, dir) / extent, 0.0, 1.0);
}

vec3 runEffect(vec2 uv) {
    vec2 p = toPlane(uv);
    int pattern = uChoice.z;
    if (pattern == kTimefieldRibbon) {
        float lag = timefieldLines(p);
        if (abs(uKnob2.x - 0.5) > 1e-4) lag = clamp(lag + (uKnob2.x - 0.5) * 0.5 * sin(p.y * 20.0 + p.x * 7.0), 0.0, 1.0);  // Waves, as below
        return fadeIn(texture(uPicture, uv).rgb, pastAny(uv, mix(1.0, 8.0, uKnob.y) * pow(lag, exp2((uDetail - 0.5) * 4.0))), uAmount);
    }
    bool colour = pattern > kTimefieldRibbon;
    int shape = colour ? pattern - kTimefieldRibbon - 1 : pattern;  // 0 lines, 1 rings, 2 rings out
    float reach = mix(0.1, 1.0, uKnob.y);
    float lag;  // 0 = the present .. 1 = the full reach
    if (shape == 0) {
        lag = timefieldLines(p);
    } else {
        float edge = smoothstep(0.0, mix(0.15, 0.9, uKnob.w), length(p));
        lag = shape == 1 ? 1.0 - edge : edge;
    }
    // Knob 6 Waves (effect upgrades train H, 13 Nov 2026): the time map ripples, so the ribbon
    // breathes: a wave across the map a quarter of the reach deep at either end, one way at the
    // left and the other at the right, flat in the middle.
    if (abs(uKnob2.x - 0.5) > 1e-4) lag = clamp(lag + (uKnob2.x - 0.5) * 0.5 * sin(p.y * 20.0 + p.x * 7.0), 0.0, 1.0);
    float d = reach * pow(lag, exp2((uDetail - 0.5) * 4.0));
    vec3 delayed = pastFast(uv, d);
    if (colour) delayed = vec3(delayed.r, pastFast(uv, d * (2.0 / 3.0)).g, pastFast(uv, d * (1.0 / 3.0)).b);
    return fadeIn(texture(uPicture, uv).rgb, delayed, uAmount);
}
