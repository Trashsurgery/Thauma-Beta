// Decoy: on the downbeat the picture leaves an ink copy of itself behind, made from the dark parts
// and edges of that moment, laid down only where the picture has changed since. It stands dead
// still for a moment, then billows into smoke, rises and clears before the next one lands. Over the
// dark parts of the live picture its lines show as pale smoke, so it reads on any picture.
// The inputs are listed at the top of shaders/effects/common.glsl.
// Knob A hold: uKnob.x, billows almost at once, to standing frozen over half its life.
// Knob B plume: uKnob.y, a soft spread with no curls, to wild tearing smoke rising an eighth of
// the frame.
// Knob C ink: uKnob.z, a faint sepia wash to full black.
// Knob D every: uChoice.w, a copy every 1, 2 or 4 bars (at least 1.2 s, at most 12 s apart).
// The fifth control, Soak: uDetail, a few dark veins to a near blackout where things moved.
// Knob 6 ink type: uChoice2.x, smoke, neon, black ink (the middle), milk, oil slick. Knob 7 hue:
// uKnob2.y, the ink turned round the wheel (set B, 15 Nov 2026).
// The copy is the slow-ring slice held at the copy's first beat, a true still. The change gate
// compares it with the mean of the four newest slow slices (half a second), so a wobble faster
// than about three times a second can never switch the ink. 15 reads a pixel. Follows the bar.
// Thauma's own maths.

// Which slow-ring slice holds each beat (Engine::noteBeatSlices), as in Daub.
uniform int uBeatSlice[64];

vec3 runEffect(vec2 uv) {
    vec3 live = texture(uPicture, uv).rgb;
    float amt = uAmount;
    if (amt <= 0.0) return live;
    vec2 p = toPlane(uv);
    float hold = uKnob.x, plume = uKnob.y, ink = uKnob.z, soak = uDetail;
    // (1) Life.
    float bs = max(uBarSeconds, 0.05);
    float N = exp2(float(clamp(uChoice.w, 0, 2)));
    while (N * bs < 1.2 && N < 8.0) N *= 2.0;
    while (N * bs > 12.0 && N > 1.0) N *= 0.5;
    float tb = uBarCount + uBarPhase;
    float age = mod(tb, N) * bs, C = N * bs, u = age / C;
    float m = floor(tb / N);
    // (2) The held moment.
    int L = uBeatSlice[(4 * int(N * m)) & 63];
    if (L < 0 || L >= uSlowSlices) return live;
    // (3) Hold, then billow.
    float uh = mix(0.02, 0.55, hold);
    float b = smoothstep(uh, 0.95, u);
    float att = smoothstep(0.0, max(0.12 * bs, 0.15), age);
    float fe = 1.0 - smoothstep(0.85, 1.0, u);
    // (4) Warp, rise and spread.
    uint sm = 0x4445u + 2u * uint(m);
    vec2 c = swirl(3.0 * p, 0.5 * age, sm) + 0.5 * swirl(7.0 * p + vec2(31.7, 12.9), 0.9 * age, sm + 1u);
    vec2 s = p - b * plume * 0.15 * c - vec2(0.0, (0.03 + 0.09 * plume) * b * u);
    float r = 0.012 + b * (0.015 + 0.06 * plume);  // a wide read, so the ink copy's lines are thick
    // (5) Ten taps of the held moment.
    float ang = kTurn * cellRandom(ivec2(gl_FragCoord.xy), 0x44454Fu);
    vec3 t0 = vec3(0.0), dk = vec3(0.0);
    float Lm = 0.0, L2 = 0.0;
    for (int k = 0; k < 10; ++k) {
        vec2 pos = s;
        if (k > 0) {
            float th = ang + float(k) * 2.39996;
            pos += r * sqrt((float(k) - 0.5) / 9.0) * vec2(cos(th), sin(th));
        }
        vec3 tk = texture(uSlow, vec3(clamp(toUV(pos), 0.0, 1.0), float(L))).rgb;
        if (k == 0) t0 = tk;
        dk += tk / 10.0;
        float l = lum(toScreen(tk));
        Lm += l / 10.0; L2 += l * l / 10.0;
    }
    float sd = sqrt(max(L2 - Lm * Lm, 0.0));
    // (6) Soak.
    float th = mix(0.75, -0.1, soak);
    float T = max(smoothstep(th - 0.15, th + 0.15, 1.0 - Lm), 0.9 * mix(0.5, 1.0, soak) * smoothstep(0.015, 0.09, sd));
    // (7) The change gate, against half a second of the slow ring.
    vec2 g0 = clamp(toUV(s), 0.0, 1.0);
    vec3 n = vec3(0.0);
    for (int i = 0; i < 4; ++i) n += historySlice(uSlow, uSlowSlices, uSlowHead, g0, i) / 4.0;
    vec3 dd = abs(toScreen(t0) - toScreen(n));
    // Full ink where the picture changed since the copy; a third of it on the still parts too, so
    // the copy reads on any picture (the mean of half a second keeps fast wobble from switching it).
    float G = max(smoothstep(0.012, 0.08, max(dd.r, max(dd.g, dd.b))), 0.35);
    // (8) Ink, subtractive in linear light.
    float life = G * att * exp(-1.2 * b) * fe;
    float D = clamp(T * life, 0.0, 1.0);
    if (D <= 0.0) return live;
    vec3 sepia = vec3(0.62, 0.45, 0.28);
    vec3 inkC = mix(sepia, vec3(0.10, 0.07, 0.06), smoothstep(0.15, 0.85, ink));
    inkC = mix(inkC, sepia, 0.5 * (1.0 - D));
    float inkS = mix(0.12, 1.0, ink);
    // Knob 6 ink type and knob 7 hue (set B, 15 Nov 2026). Black ink (the middle choice) is the old
    // ink; hue turns its colour half a turn either way (as before at the middle). Coloured smoke is
    // the same subtractive ink in a deep violet; neon lays the copy on as light; milk washes it pale
    // over the picture; the oil slick is a thin film of rainbow light that runs with the copy's own
    // lightness. Ink (knob C) sets how strong each one is.
    int kind = clamp(uChoice2.x, 0, 4);
    float hueTurn = (uKnob2.y - 0.5) * kTurn;
    if (kind == 0) inkC = mix(vec3(0.75, 0.55, 0.95), vec3(0.32, 0.08, 0.45), smoothstep(0.15, 0.85, ink));
    if (hueTurn != 0.0 && (kind == 0 || kind == 2)) inkC = clamp(turnHue(inkC, hueTurn), 0.0, 1.0);
    // Black ink is too dark for a turn of its hue to show, so off its middle Hue also brings in a
    // coloured ink (a rust red turned round the wheel), fully a sixth of a turn out (15 Nov gallery).
    if (hueTurn != 0.0 && kind == 2)
        inkC = mix(inkC, clamp(turnHue(vec3(0.62, 0.30, 0.12), hueTurn), 0.0, 1.0), smoothstep(0.0, kTurn / 6.0, abs(hueTurn)));
    // Ink cannot darken what is already dark, so over the dark parts of the live picture the copy's
    // lines show as pale smoke instead (its outlines only, never a veil over the dark).
    float dark = 1.0 - smoothstep(0.04, 0.25, lum(toScreen(live)));
    // The copy's own lines: where its middle read stands out from the ring round it.
    float line = smoothstep(0.06, 0.22, abs(lum(toScreen(t0)) - Lm));
    // The light inks (neon, milk, oil slick) lay light on: over the dark parts only the copy's lines
    // take it, or a dark picture would be washed over whole (first built so; 15 Nov gallery).
    float Dl = D * mix(1.0, line, dark);
    vec3 full;
    if (kind == 1) {
        vec3 neon = turnHue(vec3(0.15, 0.9, 1.0), hueTurn);
        full = addLight(live, Dl * mix(0.15, 0.5, ink) * neon);  // soft enough not to flash on each copy (strobe line)
    } else if (kind == 3) {
        full = mix(live, vec3(0.9, 0.88, 0.84) * (0.6 + 0.4 * lum(live)) + 0.15, Dl * mix(0.2, 0.6, ink));  // soft, as neon (strobe line)
    } else if (kind == 4) {
        vec3 film = 0.5 + 0.5 * cos(kTurn * (2.5 * Lm + 0.6 * p.x + u + hueTurn / kTurn + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0)));
        full = addLight(live * (1.0 - 0.3 * Dl * ink), Dl * mix(0.3, 1.0, ink) * film * film);
    } else {
        full = live * pow(max(1.0 - D * inkS * (1.0 - inkC), vec3(0.0)), vec3(2.2));
    }
    float Ds = clamp(line * life, 0.0, 1.0) * dark * mix(0.5, 1.0, ink);
    vec3 smokeCol = mix(vec3(0.22, 0.18, 0.13), vec3(0.16, 0.16, 0.18), ink);
    // Hue on black ink (1.1): the pale smoke over the dark takes the coloured ink's hue too, so the
    // knob shows on a dark picture.
    if (hueTurn != 0.0 && kind == 2)
        smokeCol = mix(smokeCol, 0.4 * clamp(turnHue(vec3(0.62, 0.30, 0.12), hueTurn), 0.0, 1.0) + 0.04, smoothstep(0.0, kTurn / 6.0, abs(hueTurn)));
    full = mix(full, smokeCol, 0.6 * Ds);
    return fadeIn(live, full, amt);
}
