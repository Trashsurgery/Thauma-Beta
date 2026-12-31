// Paint (after common.glsl and colour.glsl): fades the paint picture and draws this frame's brush strokes into it.
// The paint picture is premultiplied colour with coverage in a; the trails join lays it over
// the new picture, so paint is carried by the trails like anything else.
out vec4 fragColor;

const int kMaxStrokes = 32;  // must match Engine::kMaxStrokes
uniform sampler2D uPrevious;
uniform float uFade;              // share that survives this pass
uniform int uCount;
uniform vec4 uStroke[kMaxStrokes];  // from x, y, to x, y in screen heights from the centre
uniform vec2 uStrokeHue[kMaxStrokes];  // hue at each end, radians
uniform float uRadius;            // screen heights
uniform float uSoft;              // screen heights
uniform float uSaturation;
uniform float uBrightness;
uniform int uHoldOn;              // paint waits before it fades: uHeld has the moment it may, on the paint's own clock
uniform sampler2D uHeld;
uniform float uClock;
uniform vec2 uDrip;               // how far wet paint runs down in this frame at most, and how far in all (screen heights); 0 none
uniform vec4 uSpread;             // where a point's four neighbours are (uv): plus and minus xy, plus and minus zw
uniform float uSpreadShare;       // how much of each point they make up; 0 none

float drop(float x) {  // 0..1, the same for the same column (engine_paint.cpp, chance)
    uint n = uint(int(x));
    n = (n ^ (n >> 15)) * 2654435769u + 1u;
    n = (n ^ (n >> 15)) * 2654435769u + 1u;
    return float((n ^ (n >> 16)) & 0xffffffu) / 16777216.0;
}
// How fast paint runs at this place across the picture: most of it stays, here and there a drop goes, round at its middle.
float runs(float x) {
    float cell = x * 1080.0 / 26.0, c = floor(cell);
    float middle = 0.3 + 0.4 * drop(c + 11.0), r = 0.10 + 0.13 * drop(c + 23.0), d = (cell - c - middle) / r;
    return drop(c + 5.0) < 0.5 ? 0.0 : sqrt(max(1.0 - d * d, 0.0)) * (0.25 + 0.75 * drop(c + 37.0));
}

void main() {
    float fade = uFade;
    if (uHoldOn != 0 && texelFetch(uHeld, ivec2(gl_FragCoord.xy), 0).r > uClock) fade = 1.0;
    vec4 paint = texture(uPrevious, vUV);
    if (uSpreadShare > 0.0)
        paint = mix(paint, 0.25 * (texture(uPrevious, vUV + uSpread.xy) + texture(uPrevious, vUV - uSpread.xy) + texture(uPrevious, vUV + uSpread.zw) + texture(uPrevious, vUV - uSpread.zw)), uSpreadShare);
    vec2 p = toPlane(vUV);
    if (uDrip.x > 0.0) {
        float by = uDrip.x * runs(p.x);
        if (by > 0.0) {
            vec4 above = texture(uPrevious, vUV + vec2(0.0, by)) * exp(-uDrip.x / uDrip.y);
            if (above.a > paint.a) paint = above;
        }
    }
    paint *= fade;
    for (int i = 0; i < uCount; ++i) {
        vec2 a = uStroke[i].xy, b = uStroke[i].zw;
        vec2 ab = b - a;
        float t = clamp(dot(p - a, ab) / max(dot(ab, ab), 1e-12), 0.0, 1.0);
        float d = length(p - a - ab * t);
        float cover = 1.0 - smoothstep(uRadius - uSoft, uRadius, d);
        if (cover <= 0.0) continue;
        float hue = mix(uStrokeHue[i].x, uStrokeHue[i].y, t);
        vec3 colour = shapeColour(1.0, hue, uSaturation, uBrightness);
        paint = paint * (1.0 - cover) + vec4(colour, 1.0) * cover;
    }
    fragColor = finiteOr(paint, vec4(0.0));  // a loop: nothing that is not a number gets in
}
