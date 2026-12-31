// Bypass feedback: the mix passes on with no loop at all. The picture the trails would take, with
// the crisp (dry) part laid on top as the join lays it, so a bypassed look shows its whole mix.
out vec4 fragColor;

uniform sampler2D uMix;  // what goes into the trails
uniform sampler2D uDry;  // the crisp part, a = how much it covers
uniform float uDryMix;

void main() {
    vec3 wet = texture(uMix, vUV).rgb;
    vec4 dry = texture(uDry, vUV);
    fragColor = finiteOr(vec4(wet * (1.0 - clamp(dry.a * uDryMix, 0.0, 1.0)) + dry.rgb * uDryMix, 1.0), vec4(0.0, 0.0, 0.0, 1.0));
}
