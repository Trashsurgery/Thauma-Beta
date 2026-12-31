// Halation's glow, made over a chain of ever smaller pictures (each half the last), then
// gathered back up. Three steps, chosen by uStep:
//   0 keep the bright parts (a soft threshold) and halve,
//   1 halve again (a 4 by 4 box, as four smooth reads),
//   2 double back up: this level at its weight plus a soft 3 by 3 tent of the smaller picture
//     (uExtra), whose own weights are already in it (the engine's glowWeights sets them).
// Knob A size (how much the wider levels add, through the weights), knob B threshold.
uniform int uStep;
uniform vec2 uSourceTexel;  // one pixel of the picture being read
uniform float uFine;        // step 0: how finely the bright parts are kept, 0 (1080 lines) to 2 (270)
uniform float uOwnWeight;   // step 2: this level's weight
uniform float uTentWeight;  // step 2: the smaller picture's weight (1 but on the deepest pass)
out vec4 fragColor;

vec3 box(sampler2D t, vec2 uv) {
    vec2 h = uSourceTexel;
    return 0.25 * (texture(t, uv + vec2(-h.x, -h.y)).rgb + texture(t, uv + vec2(h.x, -h.y)).rgb +
                   texture(t, uv + vec2(-h.x, h.y)).rgb + texture(t, uv + vec2(h.x, h.y)).rgb);
}

// Step 0 below 1080 lines (basics-second-1). At 1080 lines the bright parts are kept from 4 by 4
// averages two pixels apart; on a 270-line picture such an average is one pixel, half a pixel
// apart. Taking the threshold after the 4 by 4 average there made a thin bright line, spread over
// it, fall under the threshold and lose its glow. So below 1080 lines the threshold is taken over
// the windows a 1080-line picture would use: 2 by 2 windows a pixel apart on a 540-line picture,
// single pixels and the half-way windows between them on a 270-line picture; the windows' kept
// parts are averaged, and the three ways are blended by uFine.
vec3 keptFinely(float level) {
    ivec2 last = textureSize(uPicture, 0) - 1;
    ivec2 at = 2 * ivec2(gl_FragCoord.xy) - 1;
    vec3 c[16];
    vec3 whole = vec3(0.0);
    for (int y = 0; y < 4; ++y)
        for (int x = 0; x < 4; ++x) {
            c[y * 4 + x] = texelFetch(uPicture, clamp(at + ivec2(x, y), ivec2(0), last), 0).rgb;
            whole += c[y * 4 + x];
        }
    vec3 r0 = brightPart(whole / 16.0, level);
    // The windows whose middles lie across this pixel's share (two pixels each way), the two at its
    // edges shared with the next pixel at half weight, so every window counts once in all.
    vec3 r1 = vec3(0.0);  // 2 by 2 windows, a pixel apart
    for (int y = 0; y < 3; ++y)
        for (int x = 0; x < 3; ++x) {
            float w = (y == 1 ? 1.0 : 0.5) * (x == 1 ? 1.0 : 0.5);
            r1 += w * brightPart(0.25 * (c[y * 4 + x] + c[y * 4 + x + 1] + c[y * 4 + x + 4] + c[y * 4 + x + 5]), level);
        }
    r1 /= 4.0;
    vec3 r2 = vec3(0.0);  // single pixels and the windows half way between them
    for (int y = 1; y < 6; ++y)
        for (int x = 1; x < 6; ++x) {
            int y0 = y / 2, y1 = (y + 1) / 2, x0 = x / 2, x1 = (x + 1) / 2;
            float w = (y == 1 || y == 5 ? 0.5 : 1.0) * (x == 1 || x == 5 ? 0.5 : 1.0);
            r2 += w * brightPart(0.25 * (c[y0 * 4 + x0] + c[y0 * 4 + x1] + c[y1 * 4 + x0] + c[y1 * 4 + x1]), level);
        }
    r2 /= 16.0;
    return uFine <= 1.0 ? mix(r0, r1, uFine) : mix(r1, r2, uFine - 1.0);
}

void main() {
    if (uStep == 0) {
        float level = mix(0.05, 0.9, uKnob.y);
        vec3 kept = uFine <= 0.0 ? brightPart(box(uPicture, vUV), level) : keptFinely(level);
        fragColor = vec4(min(kept, vec3(8.0)), 1.0);
    } else if (uStep == 1) {
        fragColor = vec4(box(uPicture, vUV), 1.0);
    } else {
        vec2 h = uSourceTexel;
        vec3 tent = 4.0 * texture(uExtra, vUV).rgb;
        tent += 2.0 * (texture(uExtra, vUV + vec2(h.x, 0.0)).rgb + texture(uExtra, vUV - vec2(h.x, 0.0)).rgb +
                       texture(uExtra, vUV + vec2(0.0, h.y)).rgb + texture(uExtra, vUV - vec2(0.0, h.y)).rgb);
        tent += texture(uExtra, vUV + h).rgb + texture(uExtra, vUV - h).rgb + texture(uExtra, vUV + vec2(h.x, -h.y)).rgb +
                texture(uExtra, vUV + vec2(-h.x, h.y)).rgb;
        fragColor = vec4(uOwnWeight * texture(uPicture, vUV).rgb + uTentWeight * tent / 16.0, 1.0);
    }
}
