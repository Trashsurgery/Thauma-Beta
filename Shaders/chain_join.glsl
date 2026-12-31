// A channel's chain (routing core PR 2): the chain's last picture with the layer's own coverage,
// so the stacked layer keeps the shape's edges whatever the effects drew outside them.
// The chain starts from the layer coloured on black, its colour already weighed by its coverage,
// and the mixer weighs the joined picture by the coverage again: so the colour is divided back by
// the coverage here, and a soft edge or see-through part is as bright as with the box empty
// (effects review repair 12, chain-9, 12 Nov 2026: it was weighed twice, so darkened).
out vec4 fragColor;

uniform sampler2D uChain;  // the chain's output, rgb
uniform sampler2D uLayer;  // the layer the chain started from, a = its coverage

const float kLeastCover = 1.0 / 1024.0;  // under this nothing of the layer shows: no division

void main() {
    vec3 c = texture(uChain, vUV).rgb;
    float a = clamp(texture(uLayer, vUV).a, 0.0, 1.0);
    // Held under 7.5 (or what the chain gave), as the effects hold their light, so light an effect
    // threw just past a hard edge cannot grow into a hot rim where the coverage is nearly nothing.
    c = a > kLeastCover ? min(c / a, vec3(max(7.5, max(c.r, max(c.g, c.b))))) : vec3(0.0);
    fragColor = finiteOr(vec4(c, a), vec4(0.0));
}
