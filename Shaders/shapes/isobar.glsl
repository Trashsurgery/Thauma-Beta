// Isobar: contour lines of a slowly changing field, like a weather map or water.
// Knob A sets how many lines (6 to 30); knob B (churn) how fast the field changes.
// Travel slides the field sideways. Lines keep the same thickness however steep the field,
// except where they crowd together: there they thin so a gap always shows between them.
// Each line has a solid core and a soft glow, every fifth line is a little bolder (as on a map),
// and the field itself shows faintly between the lines as lit hills (16 Nov 2026,
// docs/design/isobar.md). All of it comes from the same three looks at the field as before.
// Knob C, bands: every other gap between two lines fills with light and the rest go dark, up to plain zebra bands.
float isobarField(vec2 p, float z) {
    return 0.6 * smoothNoise3(vec3(p, z)) + 0.3 * smoothNoise3(vec3(p * 2.0 + 5.0, z * 2.0))
           + 0.1 * smoothNoise3(vec3(p * 4.0 + 11.0, z * 4.0));
}

float shapeIsobar(vec2 q, vec2 k, float travel, float clock, float aa) {
    vec2 p = q * 0.5 + vec2(travel, 0.0);
    float z = clock / 16.0;
    float e = 0.01;
    float f0 = isobarField(p, z);
    vec2 grad = vec2(isobarField(p + vec2(e, 0.0), z) - f0, isobarField(p + vec2(0.0, e), z) - f0) / e * 0.5;
    float count = mix(6.0, 30.0, k.x);
    float level = f0 * count;
    // How fast the levels change across the screen; 1 / slope is the gap from one line to the next.
    float slope = max(count * length(grad), 1e-3);
    float dist = abs(fract(level + 0.5) - 0.5) / slope;
    // Every fifth line is the bold one. The count changes only halfway between two lines, where
    // neither line reaches, so a line never switches between bold and plain while it is drawn.
    float bold = 1.0 - step(0.5, mod(floor(level + 0.5), 5.0));
    // Core: 0.009 (0.013 bold), never more than a fifth of the gap, so crowded lines stay apart.
    float width = min(mix(0.009, 0.013, bold), 0.2 / slope);
    float core = lineOf(dist, width, aa) * mix(0.85, 1.0, bold);
    // Lines closer than about 4 pixels cannot be drawn apart and would shimmer as they move, so
    // there they fade to an even glow (full lines from a 5-pixel gap, an even 0.4 under 2.5).
    float gapPixels = 1.0 / (slope * max(aa, 1e-6));
    core = mix(0.4, core, smoothstep(2.5, 5.0, gapPixels));
    // Glow: falls away over about 0.02, or a quarter of the gap where lines crowd. The same for
    // bold and plain lines, so it meets itself without a seam halfway between two lines.
    float glow = 0.25 * exp(-dist * max(50.0, 4.0 * slope));
    // Hills: the field's height, lit from the upper left, kept dim so the lines lead.
    // The field mostly sits between 0.25 and 0.75, so that span is spread over the hills' range.
    float height = smoothstep(0.25, 0.75, f0);
    float lit = clamp(dot(grad, vec2(-0.6, 0.8)) * 1.5, -1.0, 1.0);
    float hills = 0.02 + 0.14 * height + 0.05 * lit;
    if (gMore.x > 0.0) {
        // Light and dark meet on the lines, over about three pixels; bands too narrow to draw go to an even
        // grey as the lines do.
        float side = mod(floor(level), 2.0) < 0.5 ? -0.5 : 0.5;
        float band = 0.5 + side * clamp(dist / (1.5 * aa), 0.0, 1.0) * smoothstep(2.5, 5.0, gapPixels);
        return clamp(mix(max(core, hills + glow), band, gMore.x), 0.0, 1.0);
    }
    return clamp(max(core, hills + glow), 0.0, 1.0);
}
