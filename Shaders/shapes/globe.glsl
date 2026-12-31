// Globe: a wireframe sphere with lines of latitude and longitude, its far side showing faintly.
// Knob A sets how many lines (each new one slides out of its neighbour); knob B tilts the
// sphere towards the viewer. Travel spins it.
// Knob C (gMore.x), weight: heavier lines. Knob D (gMore.y), far side: hidden at the bottom, faint as today in
// the middle, as bright as the near side at the top (27 Dec 2026).
float globeLines(vec3 n, float count, float width, float aa, float radius) {
    float lat = asin(clamp(n.y, -1.0, 1.0));
    float lon = atan(n.z, n.x) + kHalfTurn;  // 0..one turn
    float meridians = count;
    float parallels = 0.5 * count;
    float best = 1e9, weight = 0.0;
    // Longitude: lines at even steps of a turn / count; the last one grows in.
    for (int j = 0; j < 17; ++j) {
        float w = clamp(meridians - float(j), 0.0, 1.0);
        if (w <= 0.0) break;
        float at = kTurn * float(j) / meridians;
        float d = abs(mod(lon - at + kHalfTurn, kTurn) - kHalfTurn) * cos(lat) * radius;
        float v = w * lineOf(d, width, aa);
        if (v > weight) weight = v;
    }
    // Latitude: from pole to pole, the equator always there.
    float latStep = kHalfTurn / max(parallels, 1.0);
    float d = abs(mod(lat + 0.5 * latStep, latStep) - 0.5 * latStep) * radius;
    return max(weight, lineOf(d, width, aa));
}

float shapeGlobe(vec2 q, vec2 k, float travel, float clock, float aa) {
    const float radius = 0.8;
    float r2 = dot(q, q);
    float width = 0.006;
    if (gMore.x > 0.0) width = mix(0.006, 0.035, gMore.x);
    float rim = lineOf(abs(sqrt(r2) - radius), width, aa);
    if (r2 >= radius * radius) return rim;
    float depth = sqrt(radius * radius - r2);
    float tilt = radians(60.0) * (k.y - 0.5);
    float spin = kTurn * travel;
    float count = 4.0 + 12.0 * k.x;
    float farSide = 0.35;
    if (gMore.y != 0.5) farSide = gMore.y < 0.5 ? 0.7 * gMore.y : mix(0.35, 1.0, 2.0 * gMore.y - 1.0);
    float v = 0.0;
    for (int side = 0; side < 2; ++side) {
        vec3 n = vec3(q, side == 0 ? depth : -depth) / radius;
        n.yz = turn(n.yz, tilt);
        n.xz = turn(n.xz, spin);
        // Lines squeeze to nothing at the outline; they fade there rather than fizz.
        float facing = smoothstep(0.0, 0.25, depth / radius);
        v = max(v, (side == 0 ? 1.0 : farSide) * facing * globeLines(n, count, width, aa, radius));
    }
    return max(v, rim);
}
