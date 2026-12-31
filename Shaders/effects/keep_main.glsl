// Effects, last part of a keeping effect's keep pass (docs/design/effect-keep.md), in place of
// effects/main.glsl. The effect's file defines `vec4 keepStart(vec2 uv)`, its kept picture made from
// the live one (drawn on the first frame after a clear), and `vec4 keepStep(vec2 uv)`, this frame's
// kept picture from last frame's (uKeep) and the live one (uPicture). Every keepStep has a leak, a
// term that pulls it towards the live picture or towards nothing, so it can never lock up or run
// away; this part also stops a value that is not a number or is far out of range from staying in.
out vec4 fragColor;

uniform int uKeepStart;  // 1: the first frame after a clear (drawn as last frame's, then stepped)

void main() {
    vec4 k = uKeepStart != 0 ? keepStart(vUV) : keepStep(vUV);
    k = mix(vec4(0.0), k, equal(k, k));  // not a number: nothing
    fragColor = clamp(k, vec4(-64.0), vec4(64.0));
}
