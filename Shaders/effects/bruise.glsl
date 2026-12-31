// Bruise (Time): a sudden change at a pixel (a flash, a cut, a fast edge passing) leaves a bruise
// that heals through its colours over seconds, dark purple, then blue, green and yellow, then gone;
// slow, gentle change leaves no mark. The kept picture holds the time since the last blow as a share
// of the heal time (red, 1 healed) and the blow's strength (green). A blow is a jump in lightness
// over a twentieth of a second (measured on the square root of lightness, so a dark picture bruises
// too) past the threshold, spread a few pixels to soften its edge; a blow stronger than what is left
// of the last one starts the clock again. The leak: the clock always runs on to healed, and the
// strength is only ever set by a blow, so with no blows the keep heals to nothing. The stain is
// multiplied into the picture, so it sits under it; a fresh one also swells a little lighter. The
// fifth knob, bleed: in the middle a mark stays where the blow fell; above it the mark creeps
// outward as it heals, fainter as it goes, like ink in wet paper; below it the mark's edge draws
// in. Knob A heal time (2 to 30 s), knob B threshold, knob C stain, knob D swell. Thauma's own
// (invented 25 Oct 2026): an impulse-started timer per pixel driving the healing colours of a bruise.

// How hard this point was hit in the last twentieth of a second (0..1), both moments from the fast
// history (historyLumNowThen), so still fine detail is still.
float bruiseHit(vec2 uv, float threshold) {
    vec2 lt = sqrt(historyLumNowThen(uv, 0.05));
    return smoothstep(threshold, threshold + 0.15, abs(lt.x - lt.y));
}

vec4 keepStart(vec2 uv) { return vec4(1.0, 0.0, 0.0, 0.0); }

vec4 keepStep(vec2 uv) {
    vec2 k = texture(uKeep, uv).rg;
    float threshold = mix(0.05, 0.5, uKnob.y);
    vec2 e = 2.0 * uKeepTexel;
    float hit = bruiseHit(uv, threshold);
    float near = max(max(bruiseHit(uv + vec2(e.x, 0.0), threshold), bruiseHit(uv - vec2(e.x, 0.0), threshold)),
                     max(bruiseHit(uv + vec2(0.0, e.y), threshold), bruiseHit(uv - vec2(0.0, e.y), threshold)));
    hit = max(hit, 0.6 * near);  // a blow spreads a few pixels, softly
    float left = k.g * (1.0 - k.r);  // what is left of the last blow
    float healTime = mix(2.0, 30.0, uKnob.x);
    if (hit > left + 0.05) return vec4(0.0, max(left, hit), 0.0, 0.0);
    k.r = min(1.0, k.r + uKeepDt / healTime);
    // The bleed (the fifth knob): each frame, by its chance, a pixel takes the mark of one
    // neighbour a kept pixel away, picked at random. Above the middle it takes a stronger
    // neighbour's, a little fainter, so the mark creeps outward as it heals; below the middle it
    // takes a weaker one's, so the mark's edge draws in. At full, about 16 kept pixels a second.
    float bleed = (uDetail - 0.5) * 2.0;
    if (bleed != 0.0) {
        ivec2 cell = ivec2(uv / uKeepTexel);
        uint frame = uint(uFrame);
        if (cellRandom(cell, frame * 2u + 0x42727573u) < min(1.0, abs(bleed) * 16.0 * uKeepDt)) {
            int side = int(cellRandom(cell, frame * 2u + 0x6c656564u) * 4.0);
            vec2 d = side == 0 ? vec2(uKeepTexel.x, 0.0) : side == 1 ? vec2(-uKeepTexel.x, 0.0) : side == 2 ? vec2(0.0, uKeepTexel.y) : vec2(0.0, -uKeepTexel.y);
            vec2 n = texture(uKeep, uv + d).rg;
            float theirs = n.g * (1.0 - n.r);
            if (bleed > 0.0 && theirs > left + 0.02) k = vec2(n.r, n.g * 0.97);
            if (bleed < 0.0 && theirs < left - 0.02) k = n;
        }
    }
    return vec4(k, 0.0, 0.0);
}

// The healing colours by age (0 fresh, 1 healed), as factors the picture is multiplied by.
// Knob 6 Colours (effect upgrades train H, 13 Nov 2026): the palette. The bruise's own (purple,
// blue, green, yellow) in the middle; to the left a cold one (black and blue to grey, frostbite);
// to the right a hot one (red through orange to yellow, a burn).
vec3 bruiseColour(float a) {
    vec3 c0 = vec3(0.25, 0.05, 0.3), c1 = vec3(0.15, 0.2, 0.5), c2 = vec3(0.25, 0.45, 0.2), c3 = vec3(0.7, 0.65, 0.2);
    if (uKnob2.x < 0.5 - 1e-4) {
        float t = (0.5 - uKnob2.x) * 2.0;
        c0 = mix(c0, vec3(0.1, 0.1, 0.22), t);
        c1 = mix(c1, vec3(0.18, 0.22, 0.42), t);
        c2 = mix(c2, vec3(0.4, 0.44, 0.5), t);
        c3 = mix(c3, vec3(0.72, 0.72, 0.72), t);
    } else if (uKnob2.x > 0.5 + 1e-4) {
        float t = (uKnob2.x - 0.5) * 2.0;
        c0 = mix(c0, vec3(0.55, 0.04, 0.04), t);
        c1 = mix(c1, vec3(0.8, 0.22, 0.05), t);
        c2 = mix(c2, vec3(0.9, 0.55, 0.1), t);
        c3 = mix(c3, vec3(0.92, 0.85, 0.4), t);
    }
    if (a < 0.3) return mix(c0, c1, a / 0.3);
    if (a < 0.6) return mix(c1, c2, (a - 0.3) / 0.3);
    if (a < 0.85) return mix(c2, c3, (a - 0.6) / 0.25);
    return mix(c3, vec3(1.0), (a - 0.85) / 0.15);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec2 k = texture(uKeep, uv).rg;
    float a = clamp(k.r, 0.0, 1.0), s = clamp(k.g, 0.0, 1.0);
    vec3 c = base * mix(vec3(1.0), bruiseColour(a), s * (1.0 - a) * uKnob.z);
    c += 0.1 * s * max(0.0, 1.0 - 3.0 * a) * uKnob.w * vec3(0.6, 0.5, 0.7);
    return fadeIn(base, c, uAmount);
}
