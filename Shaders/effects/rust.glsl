// Rust (Time): anything that stays still slowly oxidises, browning, darkening and pitting the
// longer it sits unchanged; movement scrubs the rust off, so a moving thing is always clean against
// a corroded background, and when it stops the rust creeps back, edges first. The kept picture
// holds each pixel's age (red, 0..1): it grows by the frame's time over the age time where nothing
// moves (twice as fast on edges), movement scrubs it away (up to 24 times its age a second), and a
// small leak (a quarter of the age over the age time, a second's share) keeps it bounded and
// recoverable while full rust still comes in about the age time (rust-1). The rust comes in as blotches of a
// fixed mottle, each spot turning once the age passes it, coloured from orange-brown to dark brown
// and pitted by a finer noise. Knob A age time
// (5 to 60 s), knob B scrub, knob C strength, knob D roughness. Thauma's own (invented 25 Oct 2026):
// an exposure clock per pixel with a motion reset.

// How much this pixel moved in the last tenth of a second (0..1), both moments from the fast
// history (historyLumNowThen), so a still edge is still.
float rustMotion(vec2 uv) {
    vec2 lt = historyLumNowThen(uv, 0.1);
    return smoothstep(0.02, 0.1, abs(lt.x - lt.y) / (0.25 + 0.75 * max(lt.x, lt.y)));
}

// The picture's edges at the blur's eighth size, 0..1.
float rustEdge(vec2 uv) {
    vec2 e = 1.0 / vec2(textureSize(uBlur2, 0));
    float dx = lum(texture(uBlur2, uv + vec2(e.x, 0.0)).rgb) - lum(texture(uBlur2, uv - vec2(e.x, 0.0)).rgb);
    float dy = lum(texture(uBlur2, uv + vec2(0.0, e.y)).rgb) - lum(texture(uBlur2, uv - vec2(0.0, e.y)).rgb);
    float l = lum(texture(uBlur2, uv).rgb);
    return clamp(4.0 * length(vec2(dx, dy)) / (0.1 + l), 0.0, 1.0);
}

// The fixed mottle the rust comes in by, 0..1, in 1080p pixels so the blotches are the same at any
// size. Worked out once, when the keep starts, and carried in its green.
float rustMottle(vec2 uv) {
    vec2 pixel = uv * vec2(textureSize(uPicture, 0)) / uPixelScale;
    return 0.5 * softNoise(pixel / 40.0, 0x52757374u) + 0.3 * softNoise(pixel / 13.0, 0x6f786964u) +
           0.2 * softNoise(pixel / 4.0, 0x70697473u);
}

vec4 keepStart(vec2 uv) { return vec4(0.0, rustMottle(uv), 0.0, 0.0); }

vec4 keepStep(vec2 uv) {
    vec2 k = texture(uKeep, uv).rg;
    float age = k.r;
    float m = rustMotion(uv);
    // Since Athron's test notes (15 Nov 2026; look format 19 moves old looks): ageing down to a second
    // (five before), the scrub twice as strong at the top.
    float ageTime = mix(1.0, 60.0, uKnob.x);
    float grow = uKeepDt / ageTime * (1.0 - m) * (0.5 + 0.5 * rustEdge(uv)) * 2.0;
    float scrub = 60.0 * uKnob.y * uKnob.y;  // a share a second: 0.6 at a tenth, 48.6 at nine tenths (half that before 15 Nov 2026)
    age = age + grow - age * min(1.0, m * scrub * uKeepDt) - age * uKeepDt / (4.0 * ageTime);  // the leak, a share a second
    return vec4(clamp(age, 0.0, 1.0), k.g, 0.0, 0.0);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec2 k = texture(uKeep, uv).rg;
    float age = k.r, n = k.g;
    vec2 pixel = uv * vec2(textureSize(uPicture, 0)) / uPixelScale;  // in 1080p pixels, so the pits are the same at any size
    // Knob 7 Blotch Size (effect upgrades train H, 13 Nov 2026): the mottle the rust comes in by,
    // blotches four times as big at the left to a quarter at the right; in the middle the one the keep holds.
    if (abs(uKnob2.y - 0.5) > 1e-4) {
        vec2 q = pixel * exp2((uKnob2.y - 0.5) * 4.0);  // four times either way since 15 Nov 2026 (twice before)
        n = 0.5 * softNoise(q / 40.0, 0x52757374u) + 0.3 * softNoise(q / 13.0, 0x6f786964u) + 0.2 * softNoise(q / 4.0, 0x70697473u);
    }
    float fine = softNoise(pixel / 2.5, 0x666c616bu);
    // Since 15 Nov 2026: strength reaches full cover sooner, roughness 1.6 times rougher, and the pits
    // (the fifth control) deeper past the middle; the old tops at 2/3, 0.625 and 0.833 of the knobs.
    float rough = 1.6 * uKnob.w;
    float strength = 1.5 * uKnob.z;
    float pits = uDetail <= 0.5 ? 1.6 * uDetail : 0.8 + 2.4 * (uDetail - 0.5);
    // The rust comes in as blotches: each spot of the fixed mottle turns once the age passes it.
    // Roughness frays the blotches' edges by the fine grain, so rough rust reaches further, in specks.
    float cover = smoothstep(0.75 * n, 0.75 * n + 0.3, 1.15 * sqrt(age) + 0.3 * rough * (fine - 0.3));
    vec3 rust = mix(vec3(0.62, 0.27, 0.07), vec3(0.28, 0.11, 0.04), smoothstep(0.3, 0.7, n));
    // Knob 6 Metal: which metal corrodes. Iron's orange-brown rust in the middle; to the left
    // copper's green-blue verdigris; to the right dark tarnish, the grey-black of old silver or lead.
    if (uKnob2.x < 0.5 - 1e-4)
        rust = mix(rust, mix(vec3(0.2, 0.58, 0.46), vec3(0.08, 0.3, 0.28), smoothstep(0.3, 0.7, n)), (0.5 - uKnob2.x) * 2.0);
    else if (uKnob2.x > 0.5 + 1e-4)
        rust = mix(rust, mix(vec3(0.38, 0.37, 0.4), vec3(0.09, 0.09, 0.11), smoothstep(0.3, 0.7, n)), (uKnob2.x - 0.5) * 2.0);
    float l = lum(base);
    vec3 corroded = rust * (0.06 + 1.5 * l);
    vec3 c = mix(base, corroded, clamp(cover * strength, 0.0, 1.0));
    c *= 1.0 - cover * rough * pits * smoothstep(0.4, 0.8, fine);  // pits
    return fadeIn(base, max(c, vec3(0.0)), uAmount);
}
