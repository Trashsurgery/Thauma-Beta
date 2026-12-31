#version 330 core
// The brush (docs/design/paint.md): one quad for each piece of a stroke, just big enough for it.
// Places are screen heights from the picture's centre, as everywhere in the paint.
// Its six corners all carry the piece's numbers; which corner it is comes from gl_VertexID.
layout(location = 0) in vec4 ends;    // from x, y, to x, y
layout(location = 1) in vec4 widths;  // radius at each end, flow at each end (a dab's first: what lies there already)
layout(location = 2) in vec4 feel;    // softness at each end; a dab's weight, or below 0 a line; its own number
layout(location = 3) in vec4 tip;     // the tip's turn (cos, sin), its roundness, how far the brush had come, in its radii
layout(location = 4) in vec4 paint;   // hue at each end (radians), brightness at each end

uniform float uAspect;
uniform sampler2D uMix;       // colours from the picture: the mix under the brush
uniform int uFromPicture;

out vec2 vUV;  // common.glsl names it; the brush goes by `at`
out vec2 at;
flat out vec4 vEnds;
flat out vec4 vWidths;
flat out vec4 vFeel;
flat out vec4 vTip;
flat out vec4 vPaint;
flat out vec3 vPicked;

void main() {
    int n = gl_VertexID % 6;
    vec2 corner = vec2(n == 1 || n == 2 || n == 4 ? 1.0 : -1.0, n == 2 || n == 4 || n == 5 ? 1.0 : -1.0);  // 0 1 2, 0 2 3 as two triangles
    vec2 a = ends.xy, b = ends.zw, along = b - a;
    float len = length(along);
    vec2 u = len > 1e-7 ? along / len : vec2(1.0, 0.0);
    float reach = max(widths.x, widths.y) * 1.4143;  // a square tip's corner, whichever way it is turned
    vec2 middle = 0.5 * (a + b);
    at = middle + u * corner.x * (0.5 * len + reach) + vec2(-u.y, u.x) * corner.y * reach;
    vEnds = ends;
    vWidths = widths;
    vFeel = feel;
    vTip = tip;
    vPaint = paint;
    vPicked = vec3(0.0);
    if (uFromPicture != 0) {  // five reads round the brush's middle, so one speck does not colour the stroke
        vec2 aside = 0.4 * vec2(widths.y) / vec2(uAspect, 1.0), uv = b / vec2(uAspect, 1.0) + 0.5;
        vPicked = (textureLod(uMix, uv, 0.0).rgb * 2.0 + textureLod(uMix, uv + vec2(aside.x, 0.0), 0.0).rgb + textureLod(uMix, uv - vec2(aside.x, 0.0), 0.0).rgb +
                   textureLod(uMix, uv + vec2(0.0, aside.y), 0.0).rgb + textureLod(uMix, uv - vec2(0.0, aside.y), 0.0).rgb) / 6.0;
        vPicked = max(vPicked, vec3(0.0));
    }
    vUV = at / vec2(uAspect, 1.0) + 0.5;
    gl_Position = vec4(at / vec2(uAspect, 1.0) * 2.0, 0.0, 1.0);
}
