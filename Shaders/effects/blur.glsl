// Veil's and Tilt's blur passes (Engine::runBlur), chosen by uStep:
//   0 halve: a 4 by 4 box as four smooth reads (as Halation's chain halves),
//   1 blur along uSpread with the Gaussian taps below (across, then down).
// The engine halves the picture until the blur fits the taps' reach, so a wide blur costs no
// more than a narrow one.
uniform int uStep;
uniform vec2 uSourceTexel;  // one pixel of the picture being read
uniform vec2 uSpread;       // one tap spacing, in picture coordinates
out vec4 fragColor;

vec3 halve(vec2 uv) {
    vec2 h = uSourceTexel;
    return 0.25 * (texture(uPicture, uv + vec2(-h.x, -h.y)).rgb + texture(uPicture, uv + vec2(h.x, -h.y)).rgb +
                   texture(uPicture, uv + vec2(-h.x, h.y)).rgb + texture(uPicture, uv + vec2(h.x, h.y)).rgb);
}

// From glsl-fast-gaussian-blur (13.glsl), MIT, Copyright (c) 2015 Jam3. Changed for Thauma: the
// spacing arrives in picture coordinates and stretches with the width (the engine keeps it near one
// texel of the picture read), colour only.
vec3 gaussian13(vec2 uv, vec2 spread) {
    vec2 off1 = 1.411764705882353 * spread;
    vec2 off2 = 3.2941176470588234 * spread;
    vec2 off3 = 5.176470588235294 * spread;
    vec3 c = texture(uPicture, uv).rgb * 0.1964825501511404;
    c += texture(uPicture, uv + off1).rgb * 0.2969069646728344;
    c += texture(uPicture, uv - off1).rgb * 0.2969069646728344;
    c += texture(uPicture, uv + off2).rgb * 0.09447039785044732;
    c += texture(uPicture, uv - off2).rgb * 0.09447039785044732;
    c += texture(uPicture, uv + off3).rgb * 0.010381362401148057;
    c += texture(uPicture, uv - off3).rgb * 0.010381362401148057;
    return c;
}

void main() {
    vec3 c = uStep == 0 ? halve(vUV) : gaussian13(vUV, uSpread);
    fragColor = vec4(clamp(c, vec3(0.0), vec3(64.0)), 1.0);
}
