// Quartet (26 Oct 2026, docs/design/feedback-modes.md): the loops in the network pass their
// memories to each other, as the delay lines of a reverb pass sound. Joined after common.glsl.
// Member i's new memory is sum over j of uMix[i * 4 + j] x member j's memory. The engine makes
// uMix doubly stochastic (no share below zero, each row and each column adding to one), so no
// light goes below black and none is made or lost overall. Drawn each frame by
// engine_trails.cpp exchangeNetwork, into every member's other memory at once (2 to 4 members,
// a missing one black and unwritten).
layout(location = 0) out vec4 out0;
layout(location = 1) out vec4 out1;
layout(location = 2) out vec4 out2;
layout(location = 3) out vec4 out3;

uniform sampler2D uMemory0;
uniform sampler2D uMemory1;
uniform sampler2D uMemory2;
uniform sampler2D uMemory3;
uniform float uMix[16];

void main() {
    vec4 m[4];
    m[0] = texture(uMemory0, vUV);
    m[1] = texture(uMemory1, vUV);
    m[2] = texture(uMemory2, vUV);
    m[3] = texture(uMemory3, vUV);
    vec4 o[4];
    for (int i = 0; i < 4; ++i) {
        o[i] = vec4(0.0);
        for (int j = 0; j < 4; ++j) o[i] += uMix[i * 4 + j] * m[j];
    }
    out0 = o[0];
    out1 = o[1];
    out2 = o[2];
    out3 = o[3];
}
