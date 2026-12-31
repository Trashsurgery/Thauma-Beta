// Vault: a flight down a corridor through an endless field of boxes.
// Knob A sets how much of each cell a box fills; knob B stretches the boxes from thin
// plates (left) through cubes (centre) to beams that join into rails (right).
// Travel flies forward; rotation and spin roll the camera.
// Its own knobs (docs/design/shape-vault.md): C (gMore.x) wire, the faces go dark, the edges stay. D (gMore.y) lens,
// wide at the bottom, long at the top. E (gMore.z) fog, clear at the bottom, thick at the top. D and E rest at 0.5.

// The first box a line of sight meets, cell by cell: where the line goes in and comes out of each cell's box is worked
// out, so none is ever missed. (No line crosses more than 133 cells: the clearest air under the longest lens shows 77
// units, and a line crosses at most 1.73 cells a unit.) `spread` is what a box grows by with distance, which keeps the
// far ones from flickering.
bool vaultMeet(vec3 from, vec3 dir, vec3 size, float spread, float far, out float t, out vec3 c) {
    // The field is its own mirror image, so every line can be taken to run up all three axes.
    vec3 along = max(abs(dir), 1e-6);
    vec3 p = mix(from, -from, vec3(lessThan(dir, vec3(0.0))));
    vec3 per = 1.0 / along;
    vec3 cell = floor(p);
    c = vec3(0.0);
    t = 0.05;
    for (int i = 0; i < 136; ++i) {
        vec3 middle = cell + 0.5 - p;
        vec3 grown = size + spread * (0.001 + 0.0015 * min(t, 14.0));
        vec3 enter = (middle - grown) * per, leave = (middle + grown) * per;
        float a = max(max(enter.x, enter.y), max(enter.z, t));
        if (a < min(leave.x, min(leave.y, leave.z))) {
            t = a;
            c = along * t - middle;
            return t <= far;
        }
        vec3 next = (cell + 1.0 - p) * per;
        t = max(t, min(next.x, min(next.y, next.z)));
        if (t > far) break;
        cell += vec3(lessThanEqual(next, vec3(t)));
    }
    return false;
}

// How bright the box is there: lit faces with bright edges, or with Wire up its edges alone. `px` is how wide a pixel is
// on it, so that the edges of far boxes blend into a grey and do not flicker.
float vaultLit(vec3 c, vec3 size, float px) {
    vec3 rel = abs(c) / size;
    vec3 n = (rel.x > rel.y && rel.x > rel.z) ? vec3(1.0, 0.0, 0.0)
                                               : (rel.y > rel.z ? vec3(0.0, 1.0, 0.0) : vec3(0.0, 0.0, 1.0));
    float light = 0.35 + 0.65 * abs(dot(n, normalize(vec3(0.4, 0.7, -0.6))));
    // Near a box edge two of the three distances are close to the surface at once.
    float middle = rel.x + rel.y + rel.z - max(rel.x, max(rel.y, rel.z)) - min(rel.x, min(rel.y, rel.z));
    float edge = smoothstep(0.84, 0.97, middle);
    float lit = 0.75 * light + 0.6 * edge;
    if (gMore.x > 0.0) {
        vec3 lines = smoothstep(0.80 - min(px / size, 1.0), vec3(0.93), rel) * (1.0 - n);
        lit = mix(lit, max(lines.x, max(lines.y, lines.z)), gMore.x);
    }
    return lit;
}

float shapeVault(vec2 q, vec2 k, float travel, float clock, float aa) {
    float h = mix(0.12, 0.42, k.x);
    float depth = k.y < 0.5 ? mix(0.03, h, k.y * 2.0) : mix(h, 0.5, k.y * 2.0 - 1.0);
    vec3 size = vec3(h, h, depth);
    vec3 from = vec3(0.0, 0.0, travel);
    float lens = 1.4 * exp2(3.4 * (gMore.y - 0.5));  // 0.43 to 4.5
    // The fog with its knob at rest. A long lens looks from further off, so the air it looks through is that much thinner.
    float usual = 0.22 * min(1.0, sqrt(1.4 / lens));
    float thick = usual * exp2((gMore.z < 0.5 ? 3.2 : 4.0) * (gMore.z - 0.5));  // a third of it to four times
    // Thicker fog takes the far boxes first; the nearest keep the brightness they have at rest.
    float kept = 1.2 * max(thick - usual, 0.0);
    // It looks as far as the fog lets anything be seen: the last boxes come out of the dark there, not out of nowhere.
    float far = (3.08 + kept) / thick, t;
    vec3 c;
    if (!vaultMeet(from, normalize(vec3(q, lens)), size, min(1.0, 1.4 / lens), far, t, c)) return 0.0;
    float fog = exp(kept - t * thick);
    if (kept > 0.0) fog = min(exp(-t * usual), fog);
    return clamp(vaultLit(c, size, aa * t / lens) * (fog - 0.046 * t / far), 0.0, 1.0);
}
