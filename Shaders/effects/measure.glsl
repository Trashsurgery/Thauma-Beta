// The Measures part's shrink (src/measures.h): each texel of the smaller picture is the mean of
// the part of the bigger one it covers, from uTaps by uTaps smooth reads spread evenly across it
// (each smooth read already the mean of two by two pixels), so nothing between the reads is lost
// at the sizes the engine uses. Two passes reach the small picture the numbers are taken from.
out vec4 fragColor;

uniform sampler2D uPicture;
uniform vec2 uCover;  // the part of the bigger picture one texel covers, in its 0..1 coordinates
uniform int uTaps;

void main() {
    vec3 sum = vec3(0.0);
    for (int j = 0; j < uTaps; ++j)
        for (int i = 0; i < uTaps; ++i) {
            vec2 at = vUV + ((vec2(i, j) + 0.5) / float(uTaps) - 0.5) * uCover;
            sum += max(texture(uPicture, at).rgb, vec3(0.0));
        }
    fragColor = vec4(sum / float(uTaps * uTaps), 1.0);
}
