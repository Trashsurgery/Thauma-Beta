#version 330 core
// The outline pass's map of where an edge can be (docs/design/outline-skip.md).
// The picture is cut into tiles of 8 by 8 pixels. Each tile ends up holding the lowest (r) and
// the highest (g) shape brightness found anywhere within uReach tiles of it, in three small steps:
//   0  gather: the lowest and highest brightness inside each tile of the shape picture
//   1  spread sideways over uReach tiles
//   2  spread up and down over uReach tiles
// outline.frag reads the result: where the whole neighbourhood is on one side of half brightness
// no edge can be within its walk, so it need not walk there. Only whole pixels are read here
// (texelFetch), so the lowest and highest are exact.
out vec4 fragColor;

uniform sampler2D uIn; // step 0: the shape picture; steps 1 and 2: the map so far
uniform int uStep;
uniform int uReach;    // tiles to spread over

const int kTile = 8;   // outline.frag divides by the same number

void main() {
    ivec2 at = ivec2(gl_FragCoord.xy);
    ivec2 end = textureSize(uIn, 0) - 1;
    float low, high;
    if (uStep == 0) {
        ivec2 corner = at * kTile;
        low = high = texelFetch(uIn, min(corner, end), 0).r;
        for (int y = 0; y < kTile; ++y) {
            for (int x = 0; x < kTile; ++x) {
                float v = texelFetch(uIn, min(corner + ivec2(x, y), end), 0).r;
                low = min(low, v);
                high = max(high, v);
            }
        }
    } else {
        ivec2 along = uStep == 1 ? ivec2(1, 0) : ivec2(0, 1);
        vec2 here = texelFetch(uIn, at, 0).rg;
        low = here.r;
        high = here.g;
        for (int k = 1; k <= uReach; ++k) {
            vec2 a = texelFetch(uIn, clamp(at + along * k, ivec2(0), end), 0).rg;
            vec2 b = texelFetch(uIn, clamp(at - along * k, ivec2(0), end), 0).rg;
            low = min(low, min(a.r, b.r));
            high = max(high, max(a.g, b.g));
        }
    }
    fragColor = vec4(low, high, 0.0, 1.0);
}
