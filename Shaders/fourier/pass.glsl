// One radix-2 pass of the Fourier transform along the rows or the columns (src/fourier.cpp).
// Stockham's ordering of the Cooley-Tukey butterfly: every pass reads its input and writes its
// output in natural order, so after log2(n) passes along an axis that axis is transformed and no
// bit-reversal pass is needed. Pass p has finished transforms of span = 2^p texels; output texel
// i (with k = i mod span) is the butterfly of input texels j = (i / (2 span)) span + k and
// j + n/2, the second turned by the twiddle exp(-2 pi i k / (2 span)), added in the lower half of
// each group of 2 span and taken away in the upper half.
//
// Draws two pictures at once: 0 red and green, 1 blue (layout in fourier/common.glsl). The first
// forward pass reads an RGB picture instead of a spectrum; the last inverse pass writes the real
// parts as a picture to 0 alone.
layout(location = 0) out vec4 outRG;
layout(location = 1) out vec4 outB;

uniform sampler2D uSpectrumRG;
uniform sampler2D uSpectrumB;
uniform sampler2D uPicture;  // the first forward pass's input, read smoothly at the n x n texel centres
uniform sampler2D uTwiddle;  // n/2 x 1: texel m holds exp(-2 pi i m / n), worked out in doubles
uniform int uN;              // the transform's size
uniform int uSpan;           // 2^p: the span of the transforms finished before this pass
uniform int uAxis;           // 0 along the rows (x), 1 along the columns (y)
uniform int uFromPicture;    // 1: read uPicture (imaginary parts 0) instead of the spectrum
uniform int uToPicture;      // 1: write the real parts to 0 as a picture
uniform int uInverse;        // 1: the twiddles turn the other way
uniform float uScale;        // 0.5 a forward pass (1 / (n * n) over all of them), 1 an inverse one

void readAt(ivec2 at, out vec4 rg, out vec2 b) {
    if (uFromPicture != 0) {
        vec3 c = texture(uPicture, (vec2(at) + 0.5) / float(uN)).rgb;
        rg = vec4(c.r, 0.0, c.g, 0.0);
        b = vec2(c.b, 0.0);
    } else {
        rg = texelFetch(uSpectrumRG, at, 0);
        b = texelFetch(uSpectrumB, at, 0).xy;
    }
}

void main() {
    ivec2 here = ivec2(gl_FragCoord.xy);
    int i = uAxis == 0 ? here.x : here.y;
    int k = i % uSpan;
    int j = (i / (2 * uSpan)) * uSpan + k;
    float side = (i % (2 * uSpan)) < uSpan ? 1.0 : -1.0;
    vec2 w = texelFetch(uTwiddle, ivec2(k * (uN / (2 * uSpan)), 0), 0).xy;
    if (uInverse != 0) w.y = -w.y;

    ivec2 along = uAxis == 0 ? ivec2(1, 0) : ivec2(0, 1);
    ivec2 at = uAxis == 0 ? ivec2(j, here.y) : ivec2(here.x, j);
    vec4 rg0, rg1;
    vec2 b0, b1;
    readAt(at, rg0, b0);
    readAt(at + along * (uN / 2), rg1, b1);

    vec4 rg = uScale * (rg0 + side * vec4(complexTimes(w, rg1.xy), complexTimes(w, rg1.zw)));
    vec2 b = uScale * (b0 + side * complexTimes(w, b1));
    if (uToPicture != 0) {
        // The picture a stage reads: something that is not a number (a spectrum divided by a bin
        // of nothing) becomes black there rather than reaching a loop.
        outRG = finiteOr(vec4(rg.x, rg.z, b.x, 1.0), vec4(0.0, 0.0, 0.0, 1.0));
        outB = vec4(0.0);
    } else {
        outRG = rg;
        outB = vec4(b, 0.0, 0.0);
    }
}
