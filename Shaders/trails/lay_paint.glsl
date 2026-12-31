// The paint laid over a picture that is already on its way (after common.glsl; docs/design/paint.md), as the
// loop's own join lays it on the mix (join.glsl, newPicture).
out vec4 fragColor;
uniform sampler2D uPicture;
uniform sampler2D uPaint;  // premultiplied, a = coverage

void main() {
    vec4 paint = texture(uPaint, vUV);
    fragColor = finiteOr(vec4(texture(uPicture, vUV).rgb * (1.0 - paint.a) + paint.rgb, 1.0), vec4(0.0, 0.0, 0.0, 1.0));
}
