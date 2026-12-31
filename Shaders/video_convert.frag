#version 330 core
// Turns one decoded video frame into an upright picture as on a screen (sRGB values, alpha) for
// the Reel type. 8-bit colour frames arrive as one RGBA texture (blue-first frames are reordered as
// they are sent). Planar frames arrive as a brightness plane, two colour-difference planes and
// maybe an alpha plane, each a red-only texture of 8 or 16 bits. HAP frames arrive block-compressed
// as RGBA (Hap, Hap Alpha) or as scaled YCoCg (Hap Q: Co, Cg, scale and Y in the four channels),
// with Hap Q Alpha's transparency as a second, red-only texture.
in vec2 vUV;
out vec4 fragColor;

uniform int uPlanar;
uniform int uSwapRB;    // an 8-bit frame that was red-first: swap red and blue back
uniform sampler2D uPlane0;
uniform sampler2D uPlane1;
uniform sampler2D uPlane2;
uniform sampler2D uPlane3;
uniform int uYCoCg;
uniform int uAlphaPlane;
uniform float uScale;   // turns a plane's stored value into 0..1 of the video's bit depth
uniform float uBlack;   // brightness of black, 0..1 (0 for full range)
uniform float uWhite;   // brightness of white
uniform float uMid;     // the colour-difference planes' middle
uniform float uSpan;    // their half range
uniform vec2 uK;        // the colour maths' red and blue weights (601, 709 or 2020)
uniform int uOpaque;    // the frame's alpha means nothing

void main() {
    vec2 uv = vec2(vUV.x, 1.0 - vUV.y);  // a frame's first row is its top
    if (uPlanar == 0) {
        vec4 c = texture(uPlane0, uv);
        if (uSwapRB != 0) c = c.bgra;
        if (uYCoCg != 0) {
            float s = 1.0 / ((255.0 / 8.0) * c.b + 1.0);
            float co = (c.r - 128.0 / 255.0) * s, cg = (c.g - 128.0 / 255.0) * s;
            c = vec4(clamp(vec3(c.a + co - cg, c.a + cg, c.a - co - cg), 0.0, 1.0),
                     uAlphaPlane != 0 ? texture(uPlane1, uv).r : 1.0);
        }
        fragColor = vec4(c.rgb, uOpaque != 0 ? 1.0 : c.a);
        return;
    }
    float y = (texture(uPlane0, uv).r * uScale - uBlack) / (uWhite - uBlack);
    float cb = (texture(uPlane1, uv).r * uScale - uMid) / uSpan * 0.5;
    float cr = (texture(uPlane2, uv).r * uScale - uMid) / uSpan * 0.5;
    float kr = uK.x, kb = uK.y, kg = 1.0 - kr - kb;
    float r = y + 2.0 * (1.0 - kr) * cr;
    float b = y + 2.0 * (1.0 - kb) * cb;
    float g = (y - kr * r - kb * b) / kg;
    float a = uAlphaPlane != 0 ? clamp(texture(uPlane3, uv).r * uScale, 0.0, 1.0) : 1.0;
    fragColor = vec4(clamp(vec3(r, g, b), 0.0, 1.0), a);
}
