// Webcam silhouette: learns the webcam's background slowly and marks where the picture differs
// from it (someone moving in front of the camera); the trails' last pass paints that mark in.
// It works on a small picture (a sixth of the size) and a blurred read of the camera, and the
// mark grows and fades over a few frames, so camera noise never flickers.
// Output: r = the learned background's brightness, g = the silhouette 0..1.
out vec4 fragColor;

uniform sampler2D uCamera;    // the webcam picture, upright, with smaller copies
uniform sampler2D uPrevious;  // last pass's background and silhouette
uniform float uCamAspect;     // the camera picture's width / height
uniform float uLearn;         // share of the picture the background takes in this pass
uniform float uFollow;        // share of the new mark the silhouette takes in this pass
uniform float uKey;           // 0..1: how different from the background a part must be
uniform int uStart;           // first pass: the background is the picture as it is now

void main() {
    // The camera as a mirror (raise your left hand, the left side moves), covering the screen.
    vec2 p = (vUV - 0.5) * vec2(uAspect, 1.0);
    float h = max(uAspect / uCamAspect, 1.0);
    vec2 uv = vec2(-p.x, p.y) / vec2(uCamAspect * h, h) + 0.5;
    float now = dot(clamp(textureLod(uCamera, uv, 2.0).rgb, 0.0, 1.0), kLuma);
    vec4 prev = texture(uPrevious, vUV);
    if (uStart != 0) {
        fragColor = vec4(now, 0.0, 0.0, 1.0);
        return;
    }
    float level = mix(0.03, 0.4, uKey);
    float mark = smoothstep(level, level + 0.08, abs(now - prev.r));
    float silhouette = mix(prev.g, mark, uFollow);
    // Where someone is, the background learns ten times slower, so a person standing still
    // takes a while to fade into it.
    float background = mix(prev.r, now, uLearn * (1.0 - 0.9 * prev.g));
    fragColor = vec4(background, silhouette, 0.0, 1.0);
}
