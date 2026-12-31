// Tincture (colour map): the picture's colours looked up in a map, a cube of colours that sends
// every colour somewhere new. Knob A which map (print, bleach, cross, infrared, night, split,
// thermal; src/colour_maps.cpp), knob B exposure (the picture a stop darker to a stop brighter
// before it is looked up; the middle leaves it), knob C keep light (none: the map's own lightness,
// to all: the map's colour on the picture's own lightness). The amount fades the mapped picture in.
// The maps are one small picture made when the effects start (Engine::makeColourMaps), one band
// per map; light past white keeps its hue and stays brighter than white.
// Knob A slides (15 Nov 2026, Athron's test notes; it picked one map): each map is pure at its own
// seventh of the knob (an old look's choice opens there, look format 19), and between two maps their
// colours blend, so the look glides from one stock to the next.
uniform sampler2D uMaps;

// From pixi-filters color-map.frag (https://github.com/pixijs/filters), MIT, Copyright (c)
// 2013-2025 Mathew Groves, Chad Engler. Changed for Thauma: a strip of several maps one above the
// other, the map chosen by a knob, sizes read from the strip itself.
vec3 mapLook(vec3 s, int map) {
    vec2 strip = vec2(textureSize(uMaps, 0));
    float size = floor(sqrt(strip.x) + 0.5);
    float inner = size - 1.0;
    float z0 = min(floor(s.b * inner), inner);
    float z1 = min(z0 + 1.0, inner);
    float x = 0.5 + s.r * inner;
    float y = float(map) * size + 0.5 + s.g * inner;
    vec3 c0 = texture(uMaps, vec2(z0 * size + x, y) / strip).rgb;
    vec3 c1 = texture(uMaps, vec2(z1 * size + x, y) / strip).rgb;
    return mix(c0, c1, s.b * inner - z0);
}

// Light over 7.4 eased so it stays under 7.9, under the guard checks' 8; anything at or under 7.4
// passes untouched. Keep light and Map Hue come after the map's own easing, and either could lift
// bright light far past the limit.
vec3 tinctureUnderLimit(vec3 c) {
    float peak = maxChannel(c);
    if (peak <= 7.4) return c;
    return c * ((7.4 + 0.5 * tanh((peak - 7.4) / 0.5)) / peak);
}

// The look at a place on the map strip: whole places are one map, between two the pair blends
// (eased); places wrap round the strip.
vec3 tinctureSlide(vec3 c, float pos, int maps) {
    pos = mod(pos, float(maps));
    int m0 = min(int(floor(pos)), maps - 1);
    float b = smoothstep(0.0, 1.0, pos - float(m0));
    vec3 r = mapLook(c, m0);
    if (b > 0.0) r = mix(r, mapLook(c, (m0 + 1) % maps), b);
    return r;
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec3 lit = max(base, vec3(0.0)) * exp2(2.0 * uKnob.y - 1.0);
    // Light past white is looked up at its own hue, then made as much brighter again, eased so it
    // stays under 7.5.
    float over = max(maxChannel(lit), 1.0);
    int maps = max(int(floor(vec2(textureSize(uMaps, 0)).y / floor(sqrt(vec2(textureSize(uMaps, 0)).x) + 0.5) + 0.5)), 1);
    float at = clamp(uKnob.x * float(maps) - 0.5, 0.0, float(maps - 1));
    vec3 mapped = tinctureSlide(toScreen(lit / over), at, maps);
    // Knob 6 Morph (effect upgrades train J, 13 Nov 2026): the map breathes toward its neighbour on
    // the effect's clock (a whole-turn sine, so the wrap never jumps), as far as the knob says: the
    // next map on the strip to the right, the one before to the left, this map alone in the middle.
    if (abs(uKnob2.x - 0.5) > 1e-4) {
        // It breathes toward the slide one whole map along (wrapping round the strip), so it never
        // jumps when the Map knob passes half way between two maps.
        float other = at + (uKnob2.x > 0.5 ? 1.0 : -1.0);
        float w = abs(uKnob2.x - 0.5) * 2.0 * (0.5 + 0.5 * sin(kTurn * uPhase));
        mapped = mix(mapped, tinctureSlide(toScreen(lit / over), other, maps), w);
    }
    mapped *= 1.0 + 6.5 * tanh((over - 1.0) / 6.5);
    if (uKnob.z > 0.0) {
        vec3 m = linearToLab(mapped);
        float light = mix(m.x, linearToLab(base).x, uKnob.z);
        // The map's colour, as colourful for the new lightness as it was for its own (at most half
        // as colourful again).
        mapped = labToLinear(vec3(light, m.yz * clamp(light / max(m.x, 1e-4), 0.0, 1.5)));
    }
    return fadeIn(base, tinctureUnderLimit(turnHue(mapped, (uDetail - 0.5) * kTurn)), uAmount);
}
