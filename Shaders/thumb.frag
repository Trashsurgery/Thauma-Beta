// Panel thumbnails, part 3 (after common.glsl and colour.glsl): a small picture of one stage of
// the chain (a shape, the mix, the trails, the effects, the output) as the screen would show it.
out vec4 fragColor;

uniform sampler2D uPicture;
uniform int uMode;         // 0 a picture in linear light, 1 a shape, 2 a picture already in screen values
uniform float uHue;        // a shape's hue, radians
uniform float uSat;        // a shape's saturation, 0..1
uniform float uBright;     // a shape's brightness, 0..1
uniform float uDim;        // 1 = as it is, less to show it is not drawn now
uniform sampler2D uPaint;  // with uPaintOn: the paint on its way into the main loop, laid on a picture in linear light
uniform int uPaintOn;

void main() {
    vec4 t = texture(uPicture, vUV);
    vec3 screen;
    if (uMode == 1) {
        float v = clamp(t.r, 0.0, 1.0) * clamp(t.b, 0.0, 1.0);
        screen = toScreen(shapeColour(v, uHue, uSat, uBright));
    } else if (uMode == 2) {
        screen = clamp(t.rgb, 0.0, 1.0);
    } else {
        vec3 c = t.rgb;
        if (uPaintOn != 0) {  // as the loop's join lays it (join.glsl, newPicture)
            vec4 paint = texture(uPaint, vUV);
            c = c * (1.0 - paint.a) + paint.rgb;
        }
        screen = toScreen(c);
    }
    fragColor = vec4(screen * uDim, 1.0);
}
