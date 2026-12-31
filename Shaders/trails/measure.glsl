// Measure (26 Oct 2026, docs/design/feedback-modes.md): the memory drawn into one step's cell of
// the step pictures (engine_trails.cpp measureSide sets the cell's viewport and blends it in by
// how much of the memory the step keeps this pass). A hit this frame stamps it brighter (uStamp),
// never past 1 where the memory was not.
out vec4 fragColor;

uniform vec2 uKnobDE;  // the stage's knobs D and E, -2..2, 0 at rest (15 Nov 2026, docs/design/stage-rework.md)
uniform sampler2D uMemory;
uniform float uStamp;

void main() {
    vec3 c = max(texture(uMemory, vUV).rgb, vec3(0.0));
    fragColor = vec4(min(c * uStamp, vec3(max(1.0, max(max(c.r, c.g), c.b)))), 1.0);
}
