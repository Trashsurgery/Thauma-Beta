// Loop blocks 2 to 4: a small feedback loop on one picture. Reads its own last pass and
// writes a separate picture (the engine swaps them). Two kinds of picture:
//   colour pictures (after the trails or the effects), and
//   shape pictures (r brightness, g edge colour, b coverage, a hue shift in turns).
out vec4 fragColor;

uniform sampler2D uIn;       // the picture arriving at the block
uniform sampler2D uMemory;   // the block's last pass
uniform int uShapeMode;
uniform int uStyle;          // 0 Wake, 1 Etch, 2 Twin, 3 Streak
uniform float uKeep;         // share that survives this pass
uniform float uZoom;         // size change this pass, 1 = none
uniform float uAngle;        // radians this pass
uniform vec2 uShift;         // screen heights this pass
uniform float uHueTurn;      // radians this pass
uniform float uSpinIn;       // Spin: the arriving picture is turned by this angle (radians, grows with time)
uniform float uPictureOnTop; // zero for the memory pass; the foreground amount for the shown pass
uniform float uBlendAmount;
uniform int uBlendExtended;
uniform int uBlendMode;
uniform int uShowBlend;  // the memory keeps Echo's stable accumulation; its picture uses every blend

void main() {
    vec2 p = toPlane(vUV) - uShift;
    p = turn(p, -uAngle) / uZoom;
    if (uStyle == 2) p.x = abs(p.x);  // Twin: left and right mirror each other
    vec4 m = sharpFetch(uMemory, toUV(p));  // echoes stay crisp pass after pass
    vec4 n = texture(uIn, toUV(turn(toPlane(vUV), -uSpinIn)));
    if (uShapeMode == 0) {
        vec3 echo = turnHue(m.rgb, uHueTurn);
        vec3 kept = uStyle == 1 ? uKeep * abs(echo - n.rgb) : uKeep * echo;
        vec3 c = uStyle == 3 ? max(n.rgb, kept) : n.rgb + kept;
        if (uShowBlend != 0) c = blendTrails(uBlendMode, kept, n.rgb);
        c = limitBrightness(c, 1.0);
        float first = uBlendExtended != 0 ? min(2.0 * uBlendAmount, 1.0) : uBlendAmount;
        if (first < 1.0) c = mix(limitBrightness(kept, 1.0), c, first);
        if (uBlendExtended != 0 && uBlendAmount > 0.5) c = mix(c, limitBrightness(n.rgb, 1.0), 2.0 * uBlendAmount - 1.0);
        if (uPictureOnTop > 0.0) {
            float cover = smoothstep(0.0, 0.1, linearToLab(max(n.rgb, vec3(0.0))).x);
            c = mix(c, limitBrightness(n.rgb, 1.0), uPictureOnTop * cover);
        }
        fragColor = finiteOr(vec4(c, 1.0), vec4(0.0, 0.0, 0.0, 1.0));  // a loop: nothing that is not a number gets in
        return;
    }
    float kept = uStyle == 1 ? uKeep * abs(m.r - n.r) : uKeep * m.r;
    float v = uStyle == 3 ? max(n.r, kept) : n.r + kept;
    if (uShowBlend != 0) v = blendTrails(uBlendMode, vec3(kept), vec3(n.r)).r;
    v = limitBrightness(vec3(v), 1.0).r;
    float fresh = n.r * n.b, old = kept * m.b;
    float shift = (fresh * n.a + old * (m.a + uHueTurn / kTurn)) / max(fresh + old, 1e-4);
    shift -= 4.0 * floor(shift / 4.0 + 0.5);  // whole turns are invisible; keep the number small
    vec4 picture = vec4(v, max(n.g, uKeep * m.g), max(n.b, uKeep * m.b), shift);
    int mode = uBlendMode % 23;
    if (uShowBlend != 0) {
        if (mode == 13 || mode == 20) picture.a = fresh > 1e-5 ? n.a : m.a + uHueTurn / kTurn;
        else if (mode == 14) picture.a = m.a + uHueTurn / kTurn;
    }
    vec4 underneath = vec4(limitBrightness(vec3(kept), 1.0).r, uKeep * m.g, uKeep * m.b, m.a + uHueTurn / kTurn);
    float coverage = clamp(n.b, 0.0, 1.0), combined = underneath.b + (1.0 - underneath.b) * coverage;
    vec4 normal = n;
    normal.rg = (underneath.rg * underneath.b * (1.0 - coverage) + n.rg * coverage) / max(combined, 1e-5);
    normal.b = combined;
    float hueDelta = n.a - underneath.a;
    hueDelta -= floor(hueDelta + 0.5);
    normal.a = underneath.a + hueDelta * fresh / max(fresh + old * (1.0 - coverage), 1e-5);
    if (uShowBlend != 0 && (mode == 18 || mode == 22)) picture = normal;
    float first = uBlendExtended != 0 ? min(2.0 * uBlendAmount, 1.0) : uBlendAmount;
    if (first < 1.0) picture = mix(underneath, picture, first);
    if (uBlendExtended != 0 && uBlendAmount > 0.5) picture = mix(picture, normal, 2.0 * uBlendAmount - 1.0);
    if (uPictureOnTop > 0.0) {
        // Shape pictures store perceptual brightness and coverage, not RGB.
        float cover = smoothstep(0.0, 0.1, max(n.r, 0.0) * clamp(n.b, 0.0, 1.0));
        picture = mix(picture, n, uPictureOnTop * cover);
    }
    fragColor = finiteOr(picture, vec4(0.0));
}
