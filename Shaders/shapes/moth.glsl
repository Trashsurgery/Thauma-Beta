// Moth: one flight of Lorenz's butterfly, the path of
//
//     dx/dt = sigma (y - x),   dy/dt = x (rho - z) - y,   dz/dt = x y - beta z
//
// with sigma 10, rho 28 and beta 8/3 (E. N. Lorenz, "Deterministic Nonperiodic Flow", Journal of the
// Atmospheric Sciences 20, 1963), drawn as a glowing wire in 3D. The engine works the path out once,
// on the processor, and hands it over as a picture (engine.cpp, shapes.cpp mothPath): row 0 holds
// the points (turned so the butterfly faces the viewer, then x across, z up, y into the screen,
// centred and scaled to sit inside a ball of radius 0.95), row 1 a ball round each run of eight
// segments, so a pixel far from a run skips it. Knob A sets how much of the flight is drawn (the
// last segment grows in, so it never jumps); knob B leans it back from facing the viewer, 0 face
// on to 70 degrees at 1 (16 Nov 2026). Travel spins it round its upright axis. Near parts of the
// wire are brighter than far ones, so the spin reads as depth.
// Its own knob C (gMore.x, 27 Dec 2026), weight: a wider wire, its glow round it as before.
uniform sampler2D uMothPath;

const int kMothChunk = 8;     // segments a ball covers; must match shapes.cpp
const int kMothChunks = 128;  // balls, so kMothChunk * kMothChunks segments; must match shapes.cpp

float shapeMoth(vec2 q, vec2 k, float travel, float clock, float aa) {
    float spin = kTurn * travel;
    float lean = radians(70.0) * k.y;
    mat2 spinTurn = mat2(cos(spin), sin(spin), -sin(spin), cos(spin));
    mat2 leanTurn = mat2(cos(lean), sin(lean), -sin(lean), cos(lean));
    float shown = mix(0.12, 1.0, k.x) * float(kMothChunk * kMothChunks);  // segments drawn
    // The glow is gone this far from the wire, so a skipped run is dark. Since 16 Nov 2026 the
    // butterfly is drawn bigger (recipe scale 0.4, was 0.45), and the glow's reach and fall are
    // scaled with it (0.12 and 40 before), so on screen the glow is the size it always was.
    const float reach = 0.107;
    const float fall = 45.0;
    float edge = max(reach, 0.004 + 1.5 * aa);  // past this neither the line nor the glow is lit
    float grown = 0.0;
    if (gMore.x > 0.0) {
        grown = 0.026 * gMore.x;
        edge = max(reach + grown, 0.004 + grown + 1.5 * aa);
    }
    float best = 0.0;
    for (int c = 0; c < kMothChunks; ++c) {
        int first = c * kMothChunk;
        if (float(first) >= shown) break;
        vec4 ball = texelFetch(uMothPath, ivec2(c, 1), 0);
        vec3 centre = ball.xyz;
        centre.xz = spinTurn * centre.xz;
        centre.yz = leanTurn * centre.yz;
        if (length(q - centre.xy) > ball.w + edge) continue;
        vec3 a = texelFetch(uMothPath, ivec2(first, 0), 0).xyz;
        a.xz = spinTurn * a.xz;
        a.yz = leanTurn * a.yz;
        for (int i = 1; i <= kMothChunk; ++i) {
            float grow = clamp(shown - float(first + i - 1), 0.0, 1.0);
            if (grow <= 0.0) break;
            vec3 b = texelFetch(uMothPath, ivec2(first + i, 0), 0).xyz;
            b.xz = spinTurn * b.xz;
            b.yz = leanTurn * b.yz;
            vec2 ab = b.xy - a.xy;
            float t = clamp(dot(q - a.xy, ab) / max(dot(ab, ab), 1e-9), 0.0, 1.0);
            float d = length(q - a.xy - ab * t);
            if (d < edge) {  // further off, this segment adds nothing (16 Nov 2026: skips the work)
                float near = smoothstep(-0.9, 0.9, mix(a.z, b.z, t));
                float glow;
                if (grown > 0.0) glow = lineOf(d, 0.004 + grown, aa) + 0.3 * max(0.0, exp(-max(d - grown, 0.0) * fall) - exp(-reach * fall));
                else glow = lineOf(d, 0.004, aa) + 0.3 * max(0.0, exp(-d * fall) - exp(-reach * fall));
                best = max(best, grow * mix(0.4, 1.0, near) * glow);
            }
            a = b;
        }
    }
    return clamp(best, 0.0, 1.0);
}
