// Undertow (time dilation): the middle of the screen lags behind the edges, as if time ran
// slower there. Knob A how far the middle lags (0.1 to 1 second), knob B how far out the slow
// part reaches. The amount lays the lagging picture over the present in OkLab, like most
// effects, so 10% looks a tenth of the way.
vec3 runEffect(vec2 uv) {
    float lag = mix(0.1, 1.0, uKnob.x);
    float reach = mix(0.15, 0.9, uKnob.y);
    float slow = 1.0 - smoothstep(0.0, reach, length(toPlane(uv)));
    return fadeIn(texture(uPicture, uv).rgb, pastFast(uv, lag * slow), uAmount);
}
