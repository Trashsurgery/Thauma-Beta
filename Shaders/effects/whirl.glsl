// Whirl (twist): the middle of the picture is wound round like water down a drain, most at the
// centre and not at all at the rim. Knob A how wide the whirl is, knob B which way and how far it
// winds (the middle is still). The amount fades it in.
// The twist follows pixi-filters twist.frag (https://github.com/pixijs/filters), MIT, Copyright (c)
// 2013-2025 Mathew Groves, Chad Engler. Changed for Thauma: sizes in screen heights, the plane
// folded back at the edges.
vec2 whirl(vec2 p, float radius, float angle) {
    float dist = length(p);
    if (dist >= radius) return p;
    float ratio = (radius - dist) / radius;
    return turn(p, ratio * ratio * angle);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float radius = mix(0.2, 1.1, uKnob.x);
    float angle = (uKnob.y - 0.5) * 2.0 * 7.0;
    vec2 centre = (uKnob.zw - 0.5) * vec2(uAspect, 1.0);
    vec2 p = whirl(toPlane(uv) - centre, radius, angle) + centre;
    return fadeIn(base, mirrored(toUV(p)), uAmount);
}
