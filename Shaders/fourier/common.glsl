// The Fourier transform's shared parts (src/fourier.h). The transform's own pass joins this file
// after shaders/common.glsl; so does a stage's pass that changes the spectrum between the forward
// and the inverse transform.
//
// A spectrum is two n x n pictures of 32-bit floats, read texel by texel with texelFetch:
//   red and green: red's (re, im) in .xy, green's (re, im) in .zw
//   blue:          blue's (re, im) in .xy (a two-channel picture)
// Texel (x, y) holds the wave of fourierFrequency(texel, n) cycles across and up the n x n
// picture (row 0 is the picture's bottom row, as in every texture). The constant part (DC) is in
// the corner, at texel (0, 0), not in the middle. The forward transform divides by n * n, so DC
// is the picture's mean colour and no bin of a 0..1 picture is bigger than 1.

// The frequency a texel holds, in cycles across (x) and up (y) the picture: 0 .. n/2 - 1 for the
// first half of each axis, -n/2 .. -1 for the second (the half-way texel stands for -n/2).
ivec2 fourierFrequency(ivec2 texel, int n) {
    return texel - n * ivec2(greaterThanEqual(texel, ivec2(n / 2)));
}

// Complex numbers as vec2 (re, im).
vec2 complexTimes(vec2 a, vec2 b) { return vec2(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x); }
