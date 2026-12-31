// Chorus (a chorus on the picture): three faint copies of the picture, each a little larger or
// smaller and a little off, each breathing on its own slow clock at a slightly different rate,
// added to the picture. Where the copies agree with it the picture stays solid; where they part
// (edges, fine detail) it thickens and swells softly, like a chorused pad. The three clocks are
// detuned, so the swell never quite repeats. Never a hard double image: flat parts are untouched.
// Double Vision is one still copy; Flange feeds one swept copy back; Chorus has three, unswept,
// with nothing fed back. Knob A rate (still, to a breath every 2 seconds), knob B drift (how far
// the copies swell and drift, up to 20% of the screen's height), knob C mix (a faint thickening,
// to the four averaged), knob D spread (one shared breath, to three strongly detuned). The amount
// fades it in. Thauma's own maths (a chorus: copies with their own slow, detuned wobble, summed).
//
// The detune is kept by the engine (effects review, finding chorus-1, 11 Nov 2026): the first copy
// breathes on the clock, and the second and third run ahead of it by leads the engine grows at
// the spread's rates (up to 1.5 and 0.6 of the first), so turning the spread changes how fast the
// copies part, never where they are. The spread also fans the two a little apart at once (kFan),
// so the knob shows on a still clock too.
uniform vec2 uChorusLead;  // copies two and three: breaths ahead of the first

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float drift = 0.2 * uKnob.y;
    vec3 lead = vec3(0.0, uChorusLead);
    const vec3 kStart = vec3(0.0, 2.1, 4.2);
    const vec3 kFan = vec3(0.0, 0.7, -0.7);
    vec3 sum = base;
    for (int i = 0; i < 3; ++i) {
        float t = (uPhase + lead[i]) * kTurn + kStart[i] + kFan[i] * uKnob.w;
        float scale = 1.0 + drift * sin(t);
        vec2 off = drift * uDetail * vec2(cos(t + 1.0), sin(t + 2.0)) / vec2(uAspect, 1.0);
        sum += mirrored((uv - 0.5) / scale + 0.5 - off);
    }
    return fadeIn(base, mix(base, 0.25 * sum, uKnob.z), uAmount);
}
