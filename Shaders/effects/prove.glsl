// Prove: the picture rises like dough. Dark gas pockets open and squeeze it aside into thin walls,
// while the whole frame domes up a little. Then it is knocked back flat and rises again with holes
// in new places.
// The inputs are listed at the top of shaders/effects/common.glsl.
// Knob A pockets: uKnob.x, small holes about 9 px round to caverns a third of the screen across.
// Knob B open: uKnob.y, a tight crumb with a few holes to a wildly open crumb of thin walls.
// Knob C knock: uChoice.z, knocked back every 1, 2, 4, 8 or 16 bars (at least 2 s), or never (a
// fixed crumb that breathes).
// Knob D hollow: uKnob.w, shallow hollows with the picture dim inside, to black caverns.
// The fifth control, Dome: uDetail, a flat frame with round holes, to the top lifting a tenth and
// holes twice as tall.
// Within a rise the holes only open; a knock closes them over at least 0.6 s. 4 reads a pixel.
// Follows the bar.
// Thauma's own maths.

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float a = uAmount;
    if (a <= 0.0) return base;
    vec2 p = toPlane(uv);
    float aR = 1.0;  // the full effect; Amount is a straight mix at the end, so it fades in evenly
    float t = uBarCount + uBarPhase;
    float bs = max(uBarSeconds, 0.05);
    // Since Athron's test notes (15 Nov 2026; look format 19 moves old looks): holes up to a third of the
    // screen, a tighter crumb at the bottom of Open, and hollows brighter or blacker at the ends.
    float dome = uDetail, hollow = uKnob.w;
    float op = mix(0.05, 1.0, uKnob.y);
    float open = (op - 0.15) / 0.85;  // the old knob's place (under 0 below the old bottom)
    // (1) Knock.
    int ki = clamp(uChoice.z, 0, 5);
    float j, G;
    if (ki == 5) {
        j = 1023.0;  // its own fixed crumb, never one a knocking rise uses first
        G = 0.8 + 0.2 * cos(kTurn * t / 8.0);
    } else {
        float E = exp2(float(ki));
        while (E * bs < 2.0 && E < 16.0) E *= 2.0;
        float ns = clamp(E / 2.0, 1.0, 4.0);
        float tt = t + floor(0.5 * E);  // half-risen at the start, knocked back on a bar
        j = floor(tt / E);
        float u = (tt - j * E) / E;
        float kd = min(0.6 / (E * bs), 0.3 / ns);
        if (u < 1.0 - kd) {
            float v = u / (1.0 - kd);
            G = (floor(v * ns) + smoothstep(0.0, 0.85, fract(v * ns))) / ns;
        } else {
            G = 1.0 - smoothstep(0.0, 1.0, (u - (1.0 - kd)) / kd);
        }
    }
    // (2) Dome.
    float xn = clamp(p.x / (0.5 * uAspect), -1.0, 1.0);
    vec2 pd = p - vec2(0.0, 0.1 * dome * G * (1.0 - xn * xn) * (p.y + 0.5));
    // (3) Pockets.
    float s = mix(0.035, 0.52, pow(uKnob.x, 1.4));
    ivec2 c0 = ivec2(floor(pd / s));
    vec2 disp = vec2(0.0);
    float wsum = 0.0, squeeze = 0.0, ink = 0.0, deep = 0.0, rim = 0.0;
    vec2 holeC = vec2(0.0);
    float holeR = 0.0;
    uint salt = 0x50524Fu + uint(int(j) & 1023) * 16u;
    uint saltH = mixBits(salt + 0x6c8e9cf5u);
    for (int dy = -1; dy <= 1; ++dy)
        for (int dx = -1; dx <= 1; ++dx) {
            ivec2 cell = c0 + ivec2(dx, dy);
            // One hash a cell, its bytes for the six numbers a hole needs (for speed).
            uint h1 = mixBits(uint(cell.x) + mixBits(uint(cell.y) + saltH)), h2 = mixBits(h1 ^ 0x9e3779b9u);
            float b0 = float(h1 & 255u) / 255.0;
            float pres = 1.0 - smoothstep(op - 0.1, op, b0);
            if (pres <= 0.0) continue;
            vec2 c = (vec2(cell) + 0.2 + 0.6 * vec2(float((h1 >> 8) & 255u), float((h1 >> 16) & 255u)) / 255.0) * s;
            // (4) A log-normal size, soft-capped at 0.32 of a cell, opening one after another.
            float g1 = (float(h1 >> 24) + 0.5) / 256.0, g2 = float(h2 & 255u) / 255.0;
            float gauss = sqrt(-2.0 * log(max(g1, 1e-4))) * cos(kTurn * g2);
            float r = 0.32 * s * tanh(0.16 * exp(0.45 * gauss) / 0.32) * mix(0.85, 1.15, open);
            float beta = 0.4 * float((h2 >> 8) & 255u) / 255.0;
            float Gk = smoothstep(beta, beta + 0.55, G);
            float R = r * Gk * aR * pres;
            if (R <= 1e-5) continue;
            // Stretched upward from the hole's bottom.
            float st = 1.0 + dome * Gk;
            vec2 d = pd - c;
            vec2 e = vec2(d.x, (d.y + R) / st - R);
            float rho = length(e);
            if (rho < R) {
                ink = max(ink, 1.0 - smoothstep(R - 0.0015, R, rho));
                deep = 1.0 - rho / R; holeC = c; holeR = R;
                continue;
            }
            // (5) The push: the picture between holes keeps its area, squeezed into walls.
            float w = 0.4 * R + 0.06 * s;
            float fall = 1.0 - smoothstep(0.0, 2.0 * w, rho - R);
            if (fall <= 0.0) continue;
            float S = sqrt(rho * rho - R * R);
            vec2 dir = e / rho;
            disp += fall * (rho - S) * dir;
            wsum += fall;
            squeeze += fall * (rho - S) / max(R, 1e-4);
            rim = max(rim, exp(-pow(abs((rho - R) / (0.15 * R + 0.002)), 2.0)) * dot(dir, normalize(vec2(-0.6, 0.8))));
        }
    disp /= max(wsum, 1.0);
    vec3 wall = texture(uPicture, clamp(toUV(pd - disp), 0.0, 1.0)).rgb;
    vec3 lab = linearToLab(max(wall, vec3(0.0)));
    lab.yz *= 1.0 + 0.3 * clamp(squeeze, 0.0, 1.0);
    lab.x = max(lab.x + 0.04 * rim * aR, 0.0);
    vec3 walls = max(labToLinear(lab), vec3(0.0));
    vec3 full = walls;
    if (ink > 0.0) {
        // (6) Hollow: flat shaded colour from the hole's centre and floor, never lighter than the centre.
        vec3 cin = texture(uPicture, clamp(toUV(holeC), 0.0, 1.0)).rgb;
        vec3 cfl = texture(uPicture, clamp(toUV(holeC - vec2(0.0, 0.8 * holeR)), 0.0, 1.0)).rgb;
        float lip = 1.0 - smoothstep(0.0, 0.4, deep);
        float hl = exp2(1.6 - 4.8 * hollow);
        vec3 cav = min((cin * 0.15 * (1.0 - 0.55 * deep) + cfl * 0.35 * lip) * hl, cin);
        full = mix(walls, cav, ink * mix(0.55, 1.0, a));
    }
    return fadeIn(base, full, a);
}
