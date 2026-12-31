// Lava: soft blobs that merge when they meet and split as they part.
// Knob A sets how many (2 to 12, each new one grows from nothing); knob B how soft their edges are.
// Travel swims them round their paths; their own clock adds a slow sway.
// Knob C (gMore.x), rim: the blobs empty until only their outline is left. Knob D (gMore.y), echoes: up to five
// more outlines ripple out round them, each fading in after the one before (27 Dec 2026). All of these lines
// follow levels of the blobs' summed field, evenly spaced in its logarithm. They keep one width on
// screen, and go finer where they stand close, as round a blob that is still growing in.

// How far away in q a line is that lies `off` levels from here, where the field climbs `slope` levels a unit. The
// field bends too: counting that in (30 levels a unit squared, about what it does between two blobs) keeps a line
// whole where two of them meet and the slope is nothing.
float lavaAway(float off, float slope) { return 2.0 * off / (slope + sqrt(slope * slope + 60.0 * off)); }

// How fast the blobs' sum climbs across q: the loop of shapeLava once more, for the lines only, so the plain blobs
// pay nothing for it. A change to the blobs' paths or sizes goes in both.
float lavaClimb(vec2 q, float count, float travel, float clock) {
    vec2 grad = vec2(0.0);
    for (int i = 0; i < 12; ++i) {
        float w = clamp(count - float(i), 0.0, 1.0);
        if (w <= 0.0) break;
        ivec2 id = ivec2(i, 7);
        float h1 = cellHash(id, 61), h2 = cellHash(id, 62), h3 = cellHash(id, 63), h4 = cellHash(id, 64);
        float fx = 1.0 + floor(h1 * 3.0), fy = 1.0 + floor(h2 * 3.0);
        vec2 c = vec2(1.4 * sin(kTurn * (travel * fx + h3)), 0.85 * sin(kTurn * (travel * fy + h4)));
        c += 0.15 * vec2(loopWave(clock, 23 + i, h1 * kTurn), loopWave(clock, 29 + i, h2 * kTurn));
        float radius = (0.22 + 0.14 * cellHash(id, 65)) * w;
        vec2 d = q - c;
        float d2 = dot(d, d) + 1e-4;
        grad -= 2.0 * radius * radius * d / (d2 * d2);
    }
    return length(grad);
}

float lavaLines(float sum, float soft, float climb, float softness, float aa) {
    float solid = smoothstep(1.0 - soft, 1.0 + soft, sum);
    // Levels: 0 on the blobs' edge, one lower at each echo outwards.
    const float perLevel = 2.3083;  // 1.6 / ln 2: 1.6 levels each time the sum halves
    float held = max(sum, 1e-6);
    float level = perLevel * log(held);
    float slope = max(perLevel * climb / held, 1e-4);
    // Never wider than two fifths of the way to the next line, so round a blob that is just growing in they
    // start as fine as the blob, not as a dot.
    float room = 0.4 / slope;
    float width = min(mix(0.03, 0.012, gMore.x), room);
    float blur = aa + min(0.03 * softness * softness * softness, room);  // softness still softens the lines
    float rim = lineOf(lavaAway(abs(level), slope), width, blur);
    float v = mix(solid, rim, gMore.x);
    for (int echo = 1; echo <= 5; ++echo) {
        float n = float(echo);
        float here = clamp(5.0 * gMore.y - (n - 1.0), 0.0, 1.0) / (1.0 + 0.45 * n);  // the outer ones dimmer
        if (here <= 0.0) break;
        v = max(v, here * lineOf(lavaAway(abs(level + n), slope), width, blur));
    }
    return clamp(v, 0.0, 1.0);
}

float shapeLava(vec2 q, vec2 k, float travel, float clock, float aa) {
    float count = 2.0 + 10.0 * k.x;
    float soft = mix(0.03, 0.7, k.y);
    float sum = 0.0;
    for (int i = 0; i < 12; ++i) {
        float w = clamp(count - float(i), 0.0, 1.0);
        if (w <= 0.0) break;
        ivec2 id = ivec2(i, 7);
        float h1 = cellHash(id, 61), h2 = cellHash(id, 62), h3 = cellHash(id, 63), h4 = cellHash(id, 64);
        float fx = 1.0 + floor(h1 * 3.0), fy = 1.0 + floor(h2 * 3.0);
        vec2 c = vec2(1.4 * sin(kTurn * (travel * fx + h3)), 0.85 * sin(kTurn * (travel * fy + h4)));
        c += 0.15 * vec2(loopWave(clock, 23 + i, h1 * kTurn), loopWave(clock, 29 + i, h2 * kTurn));
        float radius = (0.22 + 0.14 * cellHash(id, 65)) * w;
        vec2 d = q - c;
        sum += radius * radius / (dot(d, d) + 1e-4);
    }
    if (gMore.x > 0.0 || gMore.y > 0.0) return lavaLines(sum, soft, lavaClimb(q, count, travel, clock), k.y, aa);
    return smoothstep(1.0 - soft, 1.0 + soft, sum);
}
