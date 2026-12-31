// Pupil (Light): the picture gets used to itself. Each region slowly adapts to its own average
// brightness and colour, so a bright area that stays bright fades towards neutral and a dark one
// comes up, while anything that changes stands out against the adapted field; a scene that stops
// changing slowly goes flat and grey, and a change wakes it up. The kept picture holds the adapted
// field: a slow running mean of the blurred picture (the blur's eighth to thirty-second size, by the
// region knob), which is its own leak (it always moves towards the picture and cannot run away).
// The picture is shown as its difference from the field, in screen values about mid-grey, times the
// gain, with a soft clip so nothing reaches black or white. Knob A adapt time (2 to 40 s), knob B
// region, knob C gain (1 to 3), knob D colour (the field's lightness only, to its full colour so
// casts cancel). Thauma's own (invented 25 Oct 2026): local light adaptation, a slow mean per region
// the picture is measured against, as the eye's retina does.

// The picture blurred to the region's size: between the blur's eighth (2) and thirty-second (4).
vec3 pupilRegion(vec2 uv) {
    float level = 2.0 + 2.0 * uKnob.y;
    vec3 a = level < 3.0 ? texture(uBlur2, uv).rgb : texture(uBlur3, uv).rgb;
    vec3 b = level < 3.0 ? texture(uBlur3, uv).rgb : texture(uBlur4, uv).rgb;
    return max(mix(a, b, fract(level) + (level >= 4.0 ? 1.0 : 0.0)), vec3(0.0));
}

// It starts half way from mid-grey (where the picture shows as it is, times the gain) to the
// picture's own field, and drains from there: started from the field itself, a still scene would
// be grey at once; from grey, the region would show nothing for seconds.
vec4 keepStart(vec2 uv) { return vec4(fromScreen(mix(vec3(0.5), toScreen(pupilRegion(uv)), 0.5)), 0.0); }

vec4 keepStep(vec2 uv) {
    vec3 field = texture(uKeep, uv).rgb;
    float adapt = mix(2.0, 40.0, uKnob.x);
    return vec4(mix(field, pupilRegion(uv), 1.0 - exp(-uKeepDt / adapt)), 0.0);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec3 field = max(smoothRead(uKeep, uv), vec3(0.0));
    field = mix(vec3(lum(field)), field, uKnob.w);
    float gain = mix(1.0, 3.0, uKnob.z);
    vec3 d = (toScreen(base) - toScreen(field)) * gain;
    vec3 c = fromScreen(clamp(mix(0.35, 0.65, uDetail) + 0.45 * tanh(2.0 * d / 0.9), 0.0, 1.0));  // never quite black or white
    return fadeIn(base, c, uAmount);
}
