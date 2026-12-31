// Mould's trail map, one step: as in Jones 2010, the trail spreads (the mean of the 3 x 3 texels
// around, the map wrapping at its edges) and a share of it decays; and food is projected into it
// where the memory is bright, as the paper projects nutrient sources, so the agents gather on the
// picture's bright parts and draw veins between them. The agents' deposits are added after this
// pass, by mould_points.vert drawing one point per agent with adding blend. Uniforms: uTrail (the
// map's previous step), uMemory (the carried memory), uTexel (one texel of the map), uKeep (the
// share left after decay), uFood (trail added per step at full brightness).
out vec4 fragColor;

uniform vec2 uKnobDE;  // the stage's knobs D and E, -2..2, 0 at rest (15 Nov 2026, docs/design/stage-rework.md)
uniform sampler2D uTrail;
uniform sampler2D uMemory;
uniform vec2 uTexel;
uniform float uKeep;
uniform float uFood;
uniform int uStart;

void main() {
    if (uStart == 1) {
        fragColor = vec4(0.0, 0.0, 0.0, 1.0);
        return;
    }
    float sum = 0.0;
    for (int y = -1; y <= 1; ++y)
        for (int x = -1; x <= 1; ++x) sum += texture(uTrail, vUV + vec2(x, y) * uTexel).r;
    float food = uFood * smoothstep(0.2, 0.7, lum(texture(uMemory, vUV).rgb));
    fragColor = finiteOr(vec4(uKeep * sum / 9.0 + food, 0.0, 0.0, 1.0), vec4(0.0, 0.0, 0.0, 1.0));
    if (uKnobDE.y != 0.0) {
        // Knob E "food pull" (15 Nov 2026, docs/design/stage-rework/mould.md). Down: less food, none from
        // -100% on, so the network grows over the whole picture on its own (and the agents roam wild,
        // mould_agents.glsl). Up: the dark ground starves: where the memory gives no food (under 0.2;
        // the veins' own dim ink, about 0.3, gives a tenth) a share more of the trail is lost a step (the
        // share kept falls by 6% at +100%, 12% at +200%), so veins left in the dark wither while the
        // hungry agents move to the light (mould_agents.glsl). The darkness is read off the food, not a
        // second read of the memory: a second read let the compiler lay out the rest path differently.
        float f = clamp(uKnobDE.y, -2.0, 2.0);
        float fed = food * max(1.0 + min(f, 0.0), 0.0);
        float dark = uFood > 0.0 ? 1.0 - food / uFood : 1.0;
        float keep = uKeep * (1.0 - 0.06 * max(f, 0.0) * dark);
        fragColor = finiteOr(vec4(keep * sum / 9.0 + fed, 0.0, 0.0, 1.0), vec4(0.0, 0.0, 0.0, 1.0));
    }
}
