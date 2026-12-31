// Output, part 2 (after common.glsl): applies the master level and the master colour stage,
// converts linear light to standard 8-bit screen values and dithers so dark gradients do not band.
out vec4 fragColor;

uniform sampler2D uPicture;
uniform float uMaster;
uniform float uMasterContrast;

// The master colour stage (docs/design/output-stage.md). uFinish is 0 while every setting is at
// its start, and then the picture goes out exactly as before.
uniform int uFinish;
uniform vec3 uGain;          // brightness and white balance together, per channel
uniform float uContrast;     // around the middle of lightness
uniform float uBlack;        // -0.5 crushes the darks, 0.5 lifts black to grey
uniform float uGamma;        // above 1 lightens the middle
uniform float uSaturation;
uniform float uVibrance;     // like saturation, the dull colours moving most
uniform float uHue;          // radians
uniform float uKeepColour;   // 0: light past white clips each channel; 1: it keeps its hue

uniform float uSharpen;      // 0 none to 1 strong; works apart from uFinish

const float kVivid = 0.25;  // OkLab colourfulness of a strong colour: vibrance leaves it nearly alone

vec3 finish(vec3 c) {
    c = max(c * uGain, vec3(0.0));
    vec3 lab = linearToLab(c);
    // Lightness: contrast about the middle, then gamma. The colour axes follow the lightness in
    // proportion (as a change of exposure would move them), so a colour keeps its hue.
    float l = lab.x;
    float t = pow(max((l - 0.5) * uContrast + 0.5, 0.0), 1.0 / uGamma);
    lab.yz *= l > 1e-4 ? min(t / l, 4.0) : 0.0;
    // The black level: lifted, black becomes grey and every colour takes in that grey; crushed,
    // the darks go to black and their colour with them.
    if (uBlack >= 0.0) {
        lab.x = mix(t, 1.0, uBlack);
        lab.yz *= 1.0 - uBlack;
    } else {
        float d = max((t + uBlack) / (1.0 + uBlack), 0.0);
        lab.yz *= t > 1e-4 ? d / t : 0.0;
        lab.x = d;
    }
    // Colour: turned round the wheel, then made stronger or weaker.
    lab.yz = turn(lab.yz, uHue);
    float strength = length(lab.yz);
    float vibrance = 1.0 + uVibrance * (1.0 - min(strength / kVivid, 1.0));
    lab.yz *= max(uSaturation * vibrance, 0.0);
    c = labToLinear(lab);
    // Past white: clip each channel (as before), or bring the brightest down to white so the
    // colour keeps its hue.
    float peak = max(c.r, max(c.g, c.b));
    if (peak > 1.0 && uKeepColour > 0.0) c = mix(min(c, vec3(1.0)), c / peak, uKeepColour);
    return c;
}

// Sharpen: the lightness of each pixel is pushed away from a soft blur of its 3x3 neighbours, but
// never past the darkest or brightest of them, so edges get crisper without a bright or dark halo.
// The colour is scaled as a whole, so it keeps its hue.
float lightOf(vec3 c) { return pow(max(dot(c, vec3(0.2126, 0.7152, 0.0722)), 0.0), 1.0 / 3.0); }

vec3 sharpened() {
    ivec2 size = textureSize(uPicture, 0);
    ivec2 at = clamp(ivec2(vUV * vec2(size)), ivec2(0), size - 1);
    vec3 c = texelFetch(uPicture, at, 0).rgb;
    float l = lightOf(c), sum = 0.0, lo = l, hi = l;
    for (int y = -1; y <= 1; ++y)
        for (int x = -1; x <= 1; ++x) {
            float n = lightOf(texelFetch(uPicture, clamp(at + ivec2(x, y), ivec2(0), size - 1), 0).rgb);
            sum += n * float((x == 0 ? 2 : 1) * (y == 0 ? 2 : 1));
            lo = min(lo, n);
            hi = max(hi, n);
        }
    float t = clamp(l + 4.0 * uSharpen * (l - sum / 16.0), lo, hi);
    return l > 1e-4 ? c * pow(t / l, 3.0) : c;
}

void main() {
    vec3 linear = uSharpen > 0.0 ? sharpened() : texture(uPicture, vUV).rgb;
    if (uFinish != 0) linear = finish(linear);
    if (uMasterContrast != 1.0) {
        vec3 lab = linearToLab(max(linear,vec3(0.0)));
        float light = max((lab.x-0.5)*uMasterContrast+0.5,0.0);
        lab.yz *= lab.x > 1e-4 ? min(light/lab.x,4.0) : 0.0;
        lab.x = light;
        linear = labToLinear(lab);
    }
    // The global level is last, so zero brightness/Blackout remains black even
    // with lifted blacks, low contrast or other composition colour settings.
    linear *= uMaster;
    vec3 screen = toScreen(linear);
    // A fixed (never flickering) noise of up to one 8-bit step, faded out at true black.
    uvec2 px = uvec2(gl_FragCoord.xy);
    float a = float(mixBits(px.x + mixBits(px.y)) >> 8) / 16777216.0;
    float b = float(mixBits(px.y + mixBits(px.x + 0x632be5abu)) >> 8) / 16777216.0;
    screen += (a + b - 1.0) / 255.0 * min(screen * 255.0, vec3(1.0));
    fragColor = vec4(clamp(screen, 0.0, 1.0), 1.0);
}
