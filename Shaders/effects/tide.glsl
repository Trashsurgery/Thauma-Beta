// Tide (time by brightness): the bright parts of the picture are live and the dark parts seconds
// behind, on a smooth ramp between, so movement comes in like a tide, light first: a lit cheek
// turns now, the shadowed side a moment later, stretched between. Each pixel's delay is set by its
// own lightness (OkLab, softened over a few pixels so the seams between times are soft) and read
// from the picture history, the fast ring while it reaches and the slow one beyond. Where the
// delay changes steeply (a hard edge between light and dark) a second read half as far back is
// blended in, so an edge never tears the picture into two times. Knob A reach (the darkest part's
// delay, 0 to 4 seconds), knob B curve (0.5: everything but the brightest lags; 3: only the darkest
// does), knob C lead (light leads, or dark leads), knob D tint (the late parts turn a cool blue,
// their colour lifted, up to 45% at the top, so the eye reads the ramp). A still picture is
// untouched, its fine detail kept. The amount fades it in.
// Thauma's own maths (a per-pixel time offset chosen by the picture's brightness).
// Flagship lift (12 Nov 2026). Knob 6 steps: at 0 the ramp of delays is smooth as before; above it
// the delays are cut into even steps, twelve just off the bottom down to two at the top, so the
// picture moves as a few distinct times, like a stepped tide. Knob 7 direction: at 0 the lead knob
// has its way as before; turned up, the ramp swings the other way round, through its middle where
// every part of the picture is equally late (one plain delay), to the full opposite at the top. Put a
// mover on it and the tide turns. The seam between times is judged from the softened lightness's
// own slope, pixel by pixel (it was read from the delay's screen derivative, which is one number per
// two-by-two block of pixels, and that drew a zigzag along every hard bright-to-dark edge on a pan).
#define kTideMostReach (4.0 * exp2((uDetail - 0.5) * 2.0))

// The softened lightness, and its slope across one pixel of a 1080-line picture (from the same
// four reads, three such pixels out on each diagonal).
float tideLight(vec2 uv, out float slope) {
    vec2 o = 3.0 * uPixelScale / vec2(textureSize(uPicture, 0));
    float l0 = linearToLab(texture(uPicture, uv).rgb).x;
    float lpp = linearToLab(texture(uPicture, uv + vec2(o.x, o.y)).rgb).x;
    float lmp = linearToLab(texture(uPicture, uv + vec2(-o.x, o.y)).rgb).x;
    float lpm = linearToLab(texture(uPicture, uv + vec2(o.x, -o.y)).rgb).x;
    float lmm = linearToLab(texture(uPicture, uv - o).rgb).x;
    vec2 g = vec2((lpp + lpm) - (lmp + lmm), (lpp + lmp) - (lpm + lmm)) / 12.0;
    slope = length(g);
    return clamp(0.4 * l0 + 0.15 * (lpp + lmp + lpm + lmm), 0.0, 1.0);
}

// The picture `seconds` ago from the rings alone: newer than the fast ring's newest slice, that
// slice (pastAny blends the sharp live picture in there, which the still test below must not see).
vec3 tidePast(vec2 uv, float seconds) { return seconds < uFastSince ? nowAsAny(uv, seconds) : pastAny(uv, seconds); }

// One read of the past. Where nothing has changed since then, the past is the present as the
// rings hold it, smaller and softer than the live picture: the live picture's own detail is given
// back there, so a still part stays sharp instead of going soft and grey (tide-1), and a part with
// no delay is the live picture. Where the picture moved, the past shows as before. Each read is
// told against the present in its own ring, since the two reads at a seam can come from two rings.
vec3 tideRead(vec2 uv, float seconds, vec3 live) {
    vec3 then = tidePast(uv, seconds), now = nowAsAny(uv, seconds);
    float still = 1.0 - smoothstep(0.01, 0.05, length(then - now));
    return then + still * (live - now);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float reach = kTideMostReach * uKnob.x;
    float curve = mix(0.5, 3.0, uKnob.y);
    float slope;
    float l = tideLight(uv, slope);
    float lead = uChoice.z == 0 ? 1.0 - l : l;
    float direction = uKnob2.y;
    if (direction > 0.0) lead = mix(lead, 1.0 - lead, direction);  // the ramp swung the other way, through one plain delay
    float late = pow(lead, curve);  // 0 live .. 1 the full reach
    float steps = uKnob2.x;
    if (steps > 0.0) {
        float n = floor(mix(12.0, 2.0, steps) + 0.5) - 1.0;  // steps between the live and the full reach
        late = floor(late * n + 0.5) / n;
    }
    float d = reach * late;
    vec3 c = tideRead(uv, d, base);
    // Seams: how many seconds the delay changes across a pixel of a 1080-line picture; past a
    // tenth of a second, blend in a read half as far back. Counted from the softened lightness's
    // slope through the ramp's own slope, so it is smooth pixel by pixel (see the top). A step's
    // edge is left as the jump it is: distinct times are what the steps are for.
    float ramp = curve * pow(max(lead, 1e-3), curve - 1.0) * abs(1.0 - 2.0 * direction);
    float steep = reach * ramp * slope;
    float seam = smoothstep(0.03, 0.15, steep);
    if (seam > 0.0) c = mix(c, tideRead(uv, 0.5 * d, base), 0.5 * seam);
    // Tint: the late parts turn towards a cool blue and their colour lifts, up to 45% at the top
    // (tide-2: at most a tenth before, too faint to see). Nothing at 0; blacks stay black.
    float cool = 0.45 * uKnob.w * late;
    if (cool > 0.0) {
        vec3 lab = linearToLab(max(c, vec3(0.0)));
        // Tint Hue and Hue Shift (knobs 8 and 9, set B, 15 Nov 2026): the cool blue turned round the
        // wheel, half a turn either way from the middle; and the later a part, the further it turns,
        // up to a whole turn at the full reach either way (a rainbow of delay). Both at their middle:
        // the blue as before.
        vec2 toward = vec2(-0.05, -0.18);
        float spin = (uKnob2.z - 0.5) * kTurn + (uKnob2.w - 0.5) * 2.0 * kTurn * late;
        if (spin != 0.0) toward = turn(toward, spin);
        lab.yz = mix(lab.yz, 1.3 * lab.yz + toward * smoothstep(0.0, 0.4, lab.x), cool);
        c = labToLinear(lab);
    }
    return fadeIn(base, c, uAmount);
}
