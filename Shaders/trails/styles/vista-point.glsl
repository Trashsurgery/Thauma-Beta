// Vista, loop style 21 (src/styles/vista.inc), the carry: where the memory is read from. A camera
// moving back over a floor (and a ceiling) whose horizon is the line at height h: a point d below
// the line next shows at d / (1 + k d), so the past recedes fast near you and slowly far away, and
// shrinks sideways in the same measure. Travel (knob A) is two-way about its middle, squared for
// fine control near still, and held under 0.08 a pass at low frame rates; the divisor then never
// falls below 0.9 on screen for a point within a screen height of the line. Below the middle the same
// map runs the other way: the past rushes out of the horizon at you. Sky (knob C, rests at 0) mirrors
// the floor above the line: a band above it, growing with the knob to the whole ceiling, reads the
// floor as far below the line as it is above, so the past slides into a corridor of its own
// reflection. Bend (knob D, rests at 0) bows the horizon up at the sides (a bowl): h grows with x
// squared, so the trails curve as they travel. Tilt (knob G, rests at 0; 15 Nov 2026) turns the whole
// floor about the loop's centre, half a turn at the top: the map runs in the turned frame and the
// point is turned back. Steer (knob H, rests at 0) slides the read point sideways along the line by
// up to 0.01 screen heights a pass at 60 (held under 0.04 at low frame rates), a camera turning: the
// past drifts off to one side, and with travel it curves into the horizon. Neither folds or wraps
// the memory. Written for Thauma.
vec2 styleVistaPoint(vec2 q) {
    float tilt = 3.14159265 * uStyleKnobGHI.x;
    if (tilt > 0.0) q = turn(q, -tilt);
    float s = 2.0 * uStyleKnob.x - 1.0;
    float k = clamp(0.05 * s * abs(s) * uFrames, -0.08, 0.08);
    float h = mix(-0.45, 0.45, uStyleKnob.y) + 0.6 * uStyleKnob.w * q.x * q.x;
    float d = h - q.y;  // how far below the line; negative above it (the ceiling)
    if (d < 0.0 && -d < 1.5 * uStyleKnob.z) d = -d;  // the sky: the floor's mirror
    float f = 1.0 / (1.0 - k * abs(d));
    vec2 r = vec2(q.x * f, h - d * f);
    if (uStyleKnobGHI.y > 0.0) r.x += min(0.01 * uStyleKnobGHI.y * uFrames, 0.04);
    if (tilt > 0.0) r = turn(r, tilt);
    return r;
}
