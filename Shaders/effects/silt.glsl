// Silt (Colour): every hue has a weight. Heavy hues (reds and browns, by default) sink and light ones
// (blues, yellows) float, so over seconds the picture's colours settle into soft layers by weight,
// like sediment in a jar, its shapes smeared along the fall as their colours part company. Where
// things move the jar is stirred and the picture shows as it is. The kept picture holds the settled
// picture (keepStore's values, red to blue: the screen's curve, carried on past white). Each frame a pixel takes the colour from where the colour
// landing on it came from: up the fall by its weight (the cosine of its hue's angle from the heavy
// hue, times its colourfulness, so grey neither sinks nor floats) times the speed, the weights here
// and there averaged. A colour heavier than the one past it by 0.3 stops, so layers pack instead of
// passing through each other. The fifth knob tilts the fall up to a diagonal either side of the
// gravity, straight in the middle. Then the live picture stirs it back, at least 1% of the way a frame
// and much more where things move, the leak. Shown with the live picture's fine detail, the colour
// from the keep by the settle knob. Knob A speed (0.05 to 1.5 kept pixels a frame), knob B heavy hue
// (all the way round, from red), knob C settle, knob D gravity: down, up, left, right. Thauma's own
// (invented 25 Oct 2026): sedimentation, each hue falling at a speed set by its weight.

vec3 siltWant(vec2 uv) { return keepStore(texture(uBlur0, uv).rgb); }

// The colour's weight, -1 (floats) to 1 (sinks). Knob 6 Weigh By (effect upgrades train H, 13 Nov
// 2026), a list of three: 0 lightness (the dark sinks, the light floats), 1 hue (the heavy hue
// sinks, its opposite floats: the old rule, the middle of the knob), 2 colourfulness (the vivid
// sinks, the grey floats).
float siltWeight(vec3 stored) {
    vec3 lab = linearToLab(keepLight(stored));
    vec2 ab = lab.yz;
    float chroma = length(ab);
    if (uChoice2.x == 0) return clamp((0.5 - lab.x) * 2.0, -1.0, 1.0);
    if (uChoice2.x == 2) return clamp(chroma / 0.15, 0.0, 1.0) * 2.0 - 1.0;
    if (chroma < 1e-4) return 0.0;
    float heavy = uKnob.y * kTurn + 0.5;  // OkLab's red sits about half a radian round
    return dot(ab / chroma, vec2(cos(heavy), sin(heavy))) * min(1.0, chroma / 0.15);
}

vec4 keepStart(vec2 uv) { return vec4(siltWant(uv), 0.0); }

vec4 keepStep(vec2 uv) {
    const vec2 kFalls[4] = vec2[4](vec2(0.0, -1.0), vec2(0.0, 1.0), vec2(-1.0, 0.0), vec2(1.0, 0.0));
    // The tilt (the fifth knob): the fall leans up to an eighth of a turn either side of the gravity.
    float tilt = (uDetail - 0.5) * 0.5 * kHalfTurn;
    vec2 f0 = kFalls[clamp(uChoice.w, 0, 3)];
    vec2 fall = vec2(f0.x * cos(tilt) - f0.y * sin(tilt), f0.x * sin(tilt) + f0.y * cos(tilt)) * uKeepTexel;
    vec3 here = texture(uKeep, uv).rgb;
    float w = siltWeight(here);
    float speed = mix(0.05, 1.5, uKnob.x) * uPixelScale;  // in a 1080-line picture's kept pixels
    vec3 s = here;
    // Packing: a colour heavier than the one past it stops where it is.
    if (w <= siltWeight(texture(uKeep, uv + fall).rgb) + 0.3) {
        vec2 from = uv - fall * w * speed;
        float wFrom = siltWeight(texture(uKeep, from).rgb);
        s = texture(uKeep, uv - fall * 0.5 * (w + wFrom) * speed).rgb;
    }
    vec2 lt = historyLumNowThen(uv, 0.1);
    float moved = smoothstep(0.03, 0.1, abs(lt.x - lt.y));
    s = mix(s, siltWant(uv), 0.01 + 0.4 * moved);  // the leak: the stir
    return vec4(s, 0.0);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec3 c = max(base + (keepLightAt(uv, false) - texture(uBlur0, uv).rgb) * uKnob.z, vec3(0.0));
    return fadeIn(base, keepHeld(c), uAmount);
}
