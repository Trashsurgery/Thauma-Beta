// Caustic's light mesh, the cells' colour (with caustic.vert, joined after common.glsl): the
// picture the light came through (uSource: the memory, or for Glass the new picture), times how
// squeezed the light is; a is the light alone (1 where it is as even as it started), which the
// floor's colour takes in the stage pass (stage.glsl caustic).
flat in float vLight;
out vec4 fragColor;

uniform vec2 uKnobDE;  // the stage's knobs D and E, -2..2, 0 at rest (15 Nov 2026, docs/design/stage-rework.md)
uniform sampler2D uSource;

void main() {
    vec3 c = texture(uSource, clamp(vUV, 0.0, 1.0)).rgb;  // past the edge: the edge's own colour
    fragColor = vec4(c * vLight, vLight);
}
