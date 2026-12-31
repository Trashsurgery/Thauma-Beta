// Lance's and Shafts' passes, all at half size (Engine::runLance, Engine::runShafts), chosen by
// uStep:
//   0 one step of Lance's streaks: the bright parts carried a little further along the line,
//   1 Shafts' mask: the bright parts, halved (a 4 by 4 box, as Veil's blur halves),
//   2 Shafts' rays: the mask gathered on the way to the sun.
// Knobs as the effects' own: Lance A threshold, B length; Shafts C length, D threshold.
uniform int uStep;
uniform vec2 uSourceTexel;  // one pixel of the picture being read
uniform vec2 uSpread;       // Lance: one tap spacing along the streak, in picture coordinates
uniform int uFirst;         // Lance: 1 on the first step, which reads the picture itself
uniform vec2 uSun;          // Shafts: where the light comes from, in picture coordinates
out vec4 fragColor;

const float kLightMost = 4.0;  // the brightest light the streaks and rays carry

// Lance's light: the bright parts of the picture at this point, black outside it.
vec3 lanceLight(vec2 uv) {
    vec3 c = fetch(uPicture, uv).rgb;
    return min(brightPart(c, mix(0.1, 0.9, uKnob.x)), vec3(kLightMost));
}

vec3 lanceRead(vec2 uv) { return uFirst == 1 ? lanceLight(uv) : fetch(uExtra, uv).rgb; }

// From Kino (Streak.shader: FragmentDownsample's six taps and FragmentUpsample's mix by stretch),
// Unlicense, Keijiro Takahashi. Changed for Thauma: the taps are spread twice as far each step at
// half size instead of halving the picture each step, so the steps run widest first, and the line
// may lie at any angle.
vec3 lanceStep(vec2 uv) {
    float stretch = mix(0.55, 0.94, uKnob.y);
    vec2 d = uSpread;
    vec3 along = lanceRead(uv - 5.0 * d) + 2.0 * lanceRead(uv - 3.0 * d) + 3.0 * lanceRead(uv - d) +
                 3.0 * lanceRead(uv + d) + 2.0 * lanceRead(uv + 3.0 * d) + lanceRead(uv + 5.0 * d);
    return mix(lanceLight(uv), along / 12.0, stretch);
}

vec3 shaftsMask(vec2 uv) {
    vec2 h = uSourceTexel;
    vec3 c = 0.25 * (texture(uPicture, uv + vec2(-h.x, -h.y)).rgb + texture(uPicture, uv + vec2(h.x, -h.y)).rgb +
                     texture(uPicture, uv + vec2(-h.x, h.y)).rgb + texture(uPicture, uv + vec2(h.x, h.y)).rgb);
    return min(brightPart(c, mix(0.1, 0.9, uKnob.w)), vec3(kLightMost));
}

// From WebGL-Fluid-Simulation (script.js, the sunrays shader), MIT, Copyright (c) 2017 Pavel
// Dobryakov. Changed for Thauma: the bright parts shine (the mask is the light, in colour), the
// sun sits where the knobs put it, the reach is a knob, the first step is set back by a fixed 4 by
// 4 pattern so the steps blend instead of showing, and the sum is evened out.
vec3 shaftsRays(vec2 uv) {
    const int kSteps = 24;
    const float kDecay = 0.9663;  // Pavel's 0.95 a step over 16 steps, spread over 24
    float density = mix(0.15, 1.0, uKnob.z);
    vec2 dir = (uv - uSun) * density / float(kSteps);
    vec2 coord = uv + dir * (pattern4(gl_FragCoord.xy) - 0.5);
    vec3 sum = fetch(uPicture, coord).rgb;
    float weight = 1.0, total = 1.0;
    for (int i = 0; i < kSteps; ++i) {
        coord -= dir;
        sum += fetch(uPicture, coord).rgb * weight;
        total += weight;
        weight *= kDecay;
    }
    return sum / total;
}

void main() {
    vec3 c = uStep == 0 ? lanceStep(vUV) : (uStep == 1 ? shaftsMask(vUV) : shaftsRays(vUV));
    fragColor = vec4(c, 1.0);
}
