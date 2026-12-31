#version 330 core
// Mould's deposits: one point per agent (gl_VertexID counts them along the agents' picture's rows),
// at the agent's place on the trail map; mould_points.frag writes the deposit and the adding blend
// sums it into the map. No vertex data: the agents' picture holds every place.
uniform vec2 uKnobDE;  // the stage's knobs D and E, -2..2, 0 at rest (15 Nov 2026, docs/design/stage-rework.md)
uniform sampler2D uAgents;
uniform vec2 uGrid;
uniform int uAgentsWide;

void main() {
    ivec2 c = ivec2(gl_VertexID % uAgentsWide, gl_VertexID / uAgentsWide);
    vec2 pos = texelFetch(uAgents, c, 0).xy;
    gl_Position = vec4(pos / uGrid * 2.0 - 1.0, 0.0, 1.0);
    gl_PointSize = 1.0;
}
