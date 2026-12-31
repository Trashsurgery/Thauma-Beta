#version 330 core
// Outlines: turns a drawn shape into lines along its edges (where it crosses half brightness).
// It walks outwards along sixteen directions in rings of samples and finds where each first
// crosses half brightness, placing the edge between the two samples either side of it.
// That works for every shape type, soft or hard. Edge and coverage pass through unchanged.
in vec2 vUV;
out vec4 fragColor;

uniform sampler2D uShape;
uniform vec2 uTexel;      // one pixel, in texture units
uniform float uHalfWidth; // half the line width, pixels
uniform float uSoft;      // soft edge, pixels
uniform float uAmount;    // 0..1, eases the outline in over the first pixel of thickness
// The map of where an edge can be (outline_near.frag, docs/design/outline-skip.md): for each tile
// of 8 by 8 pixels, the lowest (r) and highest (g) brightness of every pixel the walk below could
// read from that tile. Where all of it is on one side of half brightness the walk can find no
// edge, so it is left out: `nearest` stays where a walk that found nothing leaves it, and the
// picture is the same to the last bit. The 0.002 keeps clear of a blended sample's rounding.
uniform sampler2D uNear;
uniform int uSkip;        // 1: use the map; 0: walk everywhere

const float kTurn = 6.28318530718;
const int kDirections = 16;

void main() {
    vec4 s = texture(uShape, vUV);
    float v0 = s.r;
    float reach = uHalfWidth + 1.0 + uSoft;
    float spacing = max(1.0, reach / 12.0);
    float nearest = reach + 1.0;
    float last[kDirections];
    for (int i = 0; i < kDirections; ++i) last[i] = v0;
    float inner = 0.0, ring = 0.0;
    bool walk = true;
    if (uSkip == 1) {
        vec2 span = texelFetch(uNear, ivec2(gl_FragCoord.xy) / 8, 0).rg;
        walk = !(span.r > 0.502 || span.g < 0.498);
    }
    if (walk) {  // the walk itself is as it was, line for line (so it is not moved in)
    for (int j = 0; j < 13; ++j) {
        ring += spacing;
        if (ring > reach + spacing) break;
        for (int i = 0; i < kDirections; ++i) {
            float a = float(i) * kTurn / float(kDirections);
            float vs = texture(uShape, vUV + vec2(cos(a), sin(a)) * ring * uTexel).r;
            float before = last[i];
            if ((vs - 0.5) * (before - 0.5) <= 0.0 && vs != before) {
                float t = clamp((before - 0.5) / (before - vs), 0.0, 1.0);
                nearest = min(nearest, mix(inner, ring, t));
            }
            last[i] = vs;
        }
        inner = ring;
        if (nearest <= ring) break;
    }
    }
    float line = 1.0 - smoothstep(uHalfWidth, uHalfWidth + 1.0 + uSoft, nearest);
    fragColor = vec4(mix(v0, line, uAmount), s.g, s.b, s.a);
}
