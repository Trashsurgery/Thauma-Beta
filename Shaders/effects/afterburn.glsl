// Phosphor persistence with channel-separated temporal edges; no recursive gain.
vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float hold = mix(0.025, 0.8, extendedReach(uKnob.x,1.23));
    float split = 0.012 * extendedReach(uKnob.z,3.0);
    vec3 trail = vec3(0.0);
    for (int i=1;i<=4;++i) {
        float age = hold * float(i) / 4.0;
        vec3 c = vec3(pastFast(uv+vec2(split,0.0),age).r,
                      pastFast(uv,age*0.8).g,
                      pastFast(uv-vec2(split,0.0),age*0.6).b);
        trail += max(c-base,vec3(0.0)) * (0.28-0.045*float(i));
    }
    trail = max(turnHue(trail,(uDetail-0.5)*kTurn),vec3(0.0));
    // The lines never get finer than two real rows a line (half the picture's rows), so a small
    // picture draws lines, not fat bars; at 1080 lines and above the cap is past the knob's top.
    float rows = min(mix(80.0,500.0,uKnob.y), 540.0*uPixelScale);
    // Line Depth (knob 6, Athron's test notes, 15 Nov 2026): from the old faint soft lines (a dip of 0.24 on
    // a cosine) at 0 to dark crisp ones (a dip of 0.9 with a hard edge) at the top.
    float dip = 0.5-0.5*cos(kTurn*(uv.y*rows-uPhase));
    float beam = 1.0-mix(0.24,0.9,uKnob2.x)*mix(dip,smoothstep(0.35,0.65,dip),uKnob2.x);
    // A soft bright bar, a sixth of the picture high, rolls up once each turn of the clock with
    // the lines; with Speed at nothing (the clock stopped) there is none, as before.
    float bar = fract(uv.y-uPhase)-0.5;
    beam *= 1.0+0.18*exp(-36.0*bar*bar)*smoothstep(0.0,0.05,uKnob.w);
    return fadeIn(base,(base+trail*(1.0-min(base,vec3(1.0))))*beam,uAmount);
}
