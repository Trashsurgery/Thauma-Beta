#version 330 core
// A delayed webcam picture: two pictures from the webcam's recent past, blended by how far the
// wanted moment lies between them, so a delay glides instead of stepping.
in vec2 vUV;
out vec4 fragColor;

uniform sampler2DArray uHistory;
uniform float uA;    // the older picture's layer
uniform float uB;    // the newer one's
uniform float uMix;  // 0..1 from the older towards the newer

void main() {
    fragColor = mix(texture(uHistory, vec3(vUV, uA)), texture(uHistory, vec3(vUV, uB)), uMix);
}
