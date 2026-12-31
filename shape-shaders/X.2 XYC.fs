/*{
    "CREDIT": "by darosh",
    "CATEGORIES": ["Audio Visualizer"],
    "INPUTS": [{"NAME": "xycImage", "TYPE": "audio", "MAX": "1024"}],
    "PASSES": [{"TARGET": "phosphor", "PERSISTENT": true}, {}],
    "ISFVSN": "2",
    "DESCRIPTION": "XY Oscilloscope, all connected lines"
}*/
// From darosh px-stream (https://github.com/darosh/px-stream), MIT, Copyright (c) 2025 Jan Forst.
// Changed for Thauma (calmed under the flash limit before 1.0, Athron's 1A, 8 Nov 2026): the
// original reads a ready-made XY picture, but the app's sound is one channel (the red of a
// one-row picture), so it showed a white field that strobed with the sound. It now draws the XY
// scope itself, as X.6 does: the wave against itself a moment later (x is the wave 1/32 of the
// row on), every point joined to the next by a straight line, over the first quarter of the row.
// The lines glow on a phosphor (a picture kept from frame to frame) that follows the beam a
// third of the way each frame, so the scope moves smoothly instead of flashing.

vec2 waveAt(float h) {
    h *= 0.25;
    return vec2(IMG_NORM_PIXEL(xycImage, vec2(h + 1.0 / 32.0, 0.)).r,
                IMG_NORM_PIXEL(xycImage, vec2(h, 0.)).r);
}

float segmentDistance(vec2 p, vec2 a, vec2 b) {
    vec2 ab = b - a;
    float t = clamp(dot(p - a, ab) / max(dot(ab, ab), 1e-6), 0.0, 1.0);
    return length(p - a - ab * t);
}

void main() {
    vec2 uv = isf_FragNormCoord;
    if (PASSINDEX == 0) {
        vec2 p = (2.0 * gl_FragCoord.xy - RENDERSIZE.xy) / RENDERSIZE.y;
        p *= 1.25;
        const int samples = 64;
        float d = 10.0;
        vec2 last = (waveAt(0.0) - 0.5) * 6.0;
        for (int i = 1; i < samples; i++) {
            vec2 next = (waveAt(float(i) / float(samples - 1)) - 0.5) * 6.0;
            d = min(d, segmentDistance(p, last, next));
            last = next;
        }
        float beam = 1.0 - smoothstep(0.012, 0.03, d);
        float was = IMG_NORM_PIXEL(phosphor, uv).r;
        gl_FragColor = vec4(vec3(mix(was, beam, 0.33)), 1.0);
    } else {
        gl_FragColor = vec4(vec3(IMG_NORM_PIXEL(phosphor, uv).r), 1.0);
    }
}
