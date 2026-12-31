#version 330 core
// Mould's deposit: what one agent adds to the trail map where it lands (see mould_points.vert).
uniform float uDeposit;
out vec4 fragColor;

void main() { fragColor = vec4(uDeposit, 0.0, 0.0, 0.0); }
