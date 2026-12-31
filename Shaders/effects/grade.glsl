// Grade (colour grade): the picture's gamma, contrast, colour strength and brightness, as a
// colourist would set them. Each knob's middle leaves its part alone; it starts a little
// punchier than plain (more contrast and colour). The amount fades the graded picture in.
// The grade follows pixi-filters adjustment.frag (https://github.com/pixijs/filters), MIT,
// Copyright (c) 2013-2025 Mathew Groves, Chad Engler. Changed for Thauma: worked in screen
// values, every knob centred on no change.
vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec3 s = toScreen(max(base, vec3(0.0)));
    float gamma = pow(2.0, (uKnob.x - 0.5) * 2.0);  // 0.5 to 2
    float contrast = 2.0 * uKnob.y;                // 0 to 2
    float saturation = 2.0 * uKnob.z;              // 0 to 2
    float brightness = pow(2.0, (uKnob.w - 0.5) * 2.0);
    s = max(s - vec3((uDetail - 0.5) * 0.5), vec3(0.0));
    s = pow(s, vec3(1.0 / gamma));
    float grey = dot(vec3(0.2126, 0.7152, 0.0722), s);
    s = mix(vec3(0.5), mix(vec3(grey), s, saturation), contrast) * brightness;
    // Warmth (knob 6, effect upgrades train D, 13 Nov 2026): a one-knob colour temperature, cool
    // (more blue, less red) at the left, warm at the right, untouched at the middle.
    if (abs(uKnob2.x - 0.5) > 1e-4) {
        float warm = (uKnob2.x - 0.5) * 2.0;
        s *= vec3(1.0 + 0.3 * warm, 1.0 + 0.06 * warm, 1.0 - 0.3 * warm);
    }
    return fadeIn(base, fromScreen(max(s, vec3(0.0))), uAmount);
}
