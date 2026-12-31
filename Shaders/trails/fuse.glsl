// Fuse (26 Oct 2026, docs/design/feedback-modes.md): how long a spark takes to reach each place
// from the live shapes, so the stage pass can light a band moving out along the trails. The time
// (red, in screen heights of travel through bright trails) is worked out afresh each pass at a
// quarter of the memory's size: the new picture's lit parts (uNew) are seeded (its bright parts at
// nothing, dimmer ones up to 0.4 later) and everywhere else far off (uJump 0), then each jump pass (uJump: 16, 8, 4, 2 and 1 texels, then 1
// twice more) lets every texel take the quickest way in from its eight neighbours that far away,
// the way costing its length times the mean of its two ends' costs: 1 through the memory's
// bright parts, up to 1 + uCost through its dark ones (the eikonal equation |grad T| = cost,
// solved roughly by jump flooding). Joined after common.glsl; drawn by engine_trails.cpp fuseSide.
// Uniforms: uSide (the map so far), uMemory, uNew, uJump, uTexel (one map texel), uCost, uAspect.
out vec4 fragColor;

uniform vec2 uKnobDE;  // the stage's knobs D and E, -2..2, 0 at rest (15 Nov 2026, docs/design/stage-rework.md)
uniform sampler2D uSide;
uniform sampler2D uMemory;
uniform sampler2D uNew;
uniform int uJump;
uniform vec2 uTexel;
uniform float uCost;

const float kFar = 1000.0;

float costAt(vec2 uv) { return 1.0 + uCost * (1.0 - smoothstep(0.03, 0.35, lum(texture(uMemory, uv).rgb))); }

void main() {
    if (uJump == 0) {
        // Lit parts of the new picture start the sparks: its brightest at once, dimmer ones a
        // little later (a dim look's shapes still spark; only the near black stays out).
        float l = lum(texture(uNew, vUV).rgb);
        fragColor = vec4(l > 0.04 ? 0.4 * (1.0 - smoothstep(0.04, 0.3, l)) : kFar, 0.0, 0.0, 1.0);
        return;
    }
    float best = texture(uSide, vUV).r;
    float here = costAt(vUV);
    for (int j = -1; j <= 1; ++j)
        for (int i = -1; i <= 1; ++i) {
            if (i == 0 && j == 0) continue;
            vec2 d = vec2(float(i), float(j)) * float(uJump);
            vec2 uv = vUV + d * uTexel;
            if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) continue;
            float there = texture(uSide, uv).r;
            if (there >= kFar) continue;
            // The way's length in screen heights (a texel is uTexel.y of the height across and down).
            float len = length(d * vec2(uTexel.x * uAspect, uTexel.y));
            best = min(best, there + len * 0.5 * (here + costAt(uv)));
        }
    fragColor = vec4(min(best, kFar), 0.0, 0.0, 1.0);
}
