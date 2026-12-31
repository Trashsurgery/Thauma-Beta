// Effects, last part: writes the effect's result, laid over the arriving picture by the entry's
// blend and depth. At mix and full depth (as every effect was before blends) it is the result as is.
out vec4 fragColor;

uniform int uBlendMode;  // blendPictures' list
uniform float uDepth;    // 0..1: how much of the blended picture shows

uniform float uDrySignal; // blend back the picture entering this effect

void main() {
    vec3 c = max(runEffect(vUV), vec3(0.0));
    if (uBlendMode != 0 || uDepth < 1.0) {
        vec3 base = texture(uPicture, vUV).rgb;
        c = max(composeBlend(base, c, uBlendMode, uDepth), vec3(0.0));
    }
    c = mix(c, texture(uPicture, vUV).rgb, uDrySignal);
    fragColor = vec4(c, 1.0);
}
