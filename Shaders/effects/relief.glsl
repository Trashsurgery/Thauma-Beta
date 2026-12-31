// Relief (pressed into metal): the picture's lightness becomes the height of a surface, lit from
// one side, so it looks embossed into metal, clay or wet paint. The surface's slope at each pixel
// gives it a tilt (bump lighting, Blinn 1978); a tilt towards the light brightens, away from it
// darkens, and a flat part keeps its own brightness, because the light is measured against how a
// flat surface would be lit. A shine (Blinn-Phong highlight) glints on the slopes that face the
// light. Knob A height (a faint press, to deep), knob B light (where the light comes from, once
// round across the knob), knob C shine (none, to a bright glint on every slope facing the light),
// knob D metal (the picture's own colours lit, to a grey metal surface lit in the picture's light).
// The amount fades the lit surface in. Thauma's own maths from the published method.
#define kReliefLightUp (0.6 * exp2((uDetail - 0.5) * 3.0))   // the light's height above the surface (a little over 30 degrees)
const float kReliefMostLift = 3.0;  // the most a slope facing the light is brightened

float reliefHeight(vec2 uv) { return sqrt(lum(texture(uPicture, uv).rgb)); }

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    // The slope over a pixel and a half of a 1080-line picture either side.
    // Breadth (knob 6, effect upgrades train D, 13 Nov 2026): how far either side the slope is
    // read, half a pixel at the left (the finest grain) to six at the right (broad forms, so the
    // relief reads on a soft picture); a pixel and a half at the middle, as before.
    vec2 d = 1.5 * exp2((uKnob2.x - 0.5) * 4.0) * uPixelScale / vec2(textureSize(uPicture, 0));
    vec2 slope = vec2(reliefHeight(uv + vec2(d.x, 0.0)) - reliefHeight(uv - vec2(d.x, 0.0)),
                      reliefHeight(uv + vec2(0.0, d.y)) - reliefHeight(uv - vec2(0.0, d.y)));
    float height = mix(2.0, 40.0, uKnob.x * uKnob.x);
    vec3 normal = normalize(vec3(-slope * height, 1.0));
    float a = uKnob.y * kTurn;
    vec3 light = normalize(vec3(cos(a), sin(a), kReliefLightUp));
    const vec3 level = vec3(0.0, 0.0, 1.0);
    float lit = max(dot(normal, light), 0.0) / dot(level, light);
    lit = min(lit, kReliefMostLift);
    // The glint: what a slope catches beyond what the flat surface does, viewed from straight above.
    vec3 halfway = normalize(light + level);
    float sharpness = 12.0;
    float glint = max(pow(max(dot(normal, halfway), 0.0), sharpness) - pow(dot(level, halfway), sharpness), 0.0);
    // The surface: the picture's colour, or its brightness alone on a cool grey metal.
    float l = lum(base);
    vec3 surface = mix(base, l * vec3(0.92, 0.96, 1.04), uKnob.w);
    vec3 full = surface * lit + uKnob.z * 4.0 * glint * max(l, 0.05) * mix(vec3(1.0), min(base / max(l, 1e-4), vec3(4.0)), 0.3 * (1.0 - uKnob.w));
    return fadeIn(base, min(full, vec3(max(7.5, maxChannel(base)))), uAmount);
}
