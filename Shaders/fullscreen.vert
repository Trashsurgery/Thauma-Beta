#version 330 core
// One triangle that covers the whole target; vUV runs 0..1 across the visible part.
out vec2 vUV;

const vec2 kCorners[3] = vec2[3](vec2(-1.0, -1.0), vec2(3.0, -1.0), vec2(-1.0, 3.0));

void main() {
    vec2 corner = kCorners[gl_VertexID];
    vUV = corner * 0.5 + 0.5;
    gl_Position = vec4(corner, 0.0, 1.0);
}
