// Picture history, recording: copies a picture into one slice of a history ring, at that ring's
// size. uFromRing 0 reads the picture (uPicture); 1 reads a slice of the fast ring (uFast at
// uLayer), which the slow ring takes its slices from.
uniform int uFromRing;
uniform float uLayer;
out vec4 fragColor;

void main() {
    vec3 c = uFromRing == 0 ? texture(uPicture, vUV).rgb : texture(uFast, vec3(vUV, uLayer)).rgb;
    fragColor = vec4(c, 1.0);
}
