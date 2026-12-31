// Contour (edges): glowing outlines where the picture's lightness changes. Knob A width (1 to 8
// pixels at 1080p), knob B colour (the picture's own colours, made vivid, to white), knob C how
// much of the picture stays under the outlines. Knobs 6 to 8: hard line, contrast, whites.
float lightAt(vec2 uv) { return pow(lum(texture(uPicture, uv).rgb), 1.0 / 3.0); }

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float width = mix(1.0, 8.0, uKnob.x) / 1080.0;
    vec2 h = width / vec2(uAspect, 1.0);
    float tl = lightAt(uv + vec2(-h.x, h.y)), tc = lightAt(uv + vec2(0.0, h.y)), tr = lightAt(uv + h);
    float ml = lightAt(uv - vec2(h.x, 0.0)), mr = lightAt(uv + vec2(h.x, 0.0));
    float bl = lightAt(uv - h), bc = lightAt(uv - vec2(0.0, h.y)), br = lightAt(uv + vec2(h.x, -h.y));
    float gx = (tr + 2.0 * mr + br) - (tl + 2.0 * ml + bl);
    float gy = (tl + 2.0 * tc + tr) - (bl + 2.0 * bc + br);
    float edge = clamp(length(vec2(gx, gy)) * 1.5 * exp2((uDetail - 0.5) * 4.0), 0.0, 1.0);
    vec3 vivid = base / max(maxChannel(base), 0.02);
    vec3 ink = mix(min(vivid, vec3(1.0)), vec3(1.0), uKnob.y);
    // Contrast (knob 7, knobs set A, 15 Nov 2026): to the right the lines punch harder (faint edges
    // pulled up toward full and the line's light up to twice as bright); to the left they fade to a
    // fifth. As before at the middle.
    if (abs(uKnob2.y - 0.5) > 1e-4) {
        float t = abs(uKnob2.y - 0.5) * 2.0;
        if (uKnob2.y > 0.5) {
            edge = 1.0 - pow(1.0 - edge, 1.0 + 3.0 * t);
            ink *= 1.0 + t;
        } else {
            edge *= 1.0 - 0.8 * t;
        }
    }
    vec3 full = base * uKnob.z + ink * edge;
    // Hard Line (knob 6, effect upgrades train E, 13 Nov 2026): to the right the glow hardens to a
    // crisp line (the soft edge measure cut at its middle); to the left the outlines are black ink
    // drawn on the whole picture instead of light on a dimmed one. The glow at the middle, as before.
    if (abs(uKnob2.x - 0.5) > 1e-4) {
        if (uKnob2.x > 0.5) {
            float hard = smoothstep(0.3, 0.5, edge);
            full = base * uKnob.z + ink * mix(edge, hard, (uKnob2.x - 0.5) * 2.0);
        } else {
            full = mix(full, base * (1.0 - edge), (0.5 - uKnob2.x) * 2.0);
        }
    }
    // Whites (knob 8, knobs set A, 15 Nov 2026): the lines are added on top of the picture, so its
    // bright parts clip to white. To the right the picture under is rolled off toward a soft top of
    // 0.6 and the lines laid over it instead of added, so they sit on bright parts without blowing
    // out; to the left the picture's own whites shine through at up to one and a half times their light,
    // whatever Picture Under says. As before at the middle.
    if (abs(uKnob2.z - 0.5) > 1e-4) {
        float t = abs(uKnob2.z - 0.5) * 2.0;
        vec3 under = base * uKnob.z;
        if (uKnob2.z > 0.5) {
            vec3 rolled = 0.6 * under / (0.6 + max(under, vec3(0.0)));
            full = max(full + (rolled * (1.0 - edge) - under) * t, vec3(0.0));
        } else {
            full += base * 1.5 * t * smoothstep(0.35, 0.9, lum(base));
        }
    }
    return fadeIn(base, full, uAmount);
}
