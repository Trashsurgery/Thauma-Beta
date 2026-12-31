// Mosaic (pixelate): flat blocks, each the average of the picture under it. Knob A block size
// (2 to 96 pixels at 1080p at full amount), knob B block shape (tall at 0, square in the middle,
// wide at 1). The amount drives the blocks themselves: below about 40% they fade in over the
// picture, above it they are fully there and grow from a third of the knob's size to all of it
// at full, so a middle amount is plainly blocks, not a haze of half-mixed blocks.
vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float angle = (uKnob.z - 0.5) * 6.2831853;
    vec2 p = turn(toPlane(uv), angle);
    float size = mix(2.0, 96.0, uKnob.x * uKnob.x) * driven(uAmount, 0.3) / 1080.0;
    float stretch = exp2((uKnob.y - 0.5) * 4.0);
    vec2 block = size * vec2(sqrt(stretch), 1.0 / sqrt(stretch));
    vec2 centre = (floor(p / block) + 0.5) * block;
    vec3 sum = vec3(0.0);
    for (int j = 0; j < 4; ++j)
        for (int i = 0; i < 4; ++i) sum += texture(uPicture, toUV(turn(centre + (vec2(i, j) - 1.5) / 4.0 * block * (uKnob.w * 2.0), -angle))).rgb;
    vec3 blocks = sum / 16.0;
    // Fine Detail (knob 6, effect upgrades train E, 13 Nov 2026): the picture's own fine detail
    // (what it has beyond the mean of its four diagonal neighbours two pixels off) laid back over
    // the blocks at the right, so edges keep reading inside them; taken away at the left, an
    // embossed negative of the detail. None at the middle.
    if (abs(uKnob2.x - 0.5) > 1e-4) {
        vec2 e = 2.0 * uPixelScale / vec2(textureSize(uPicture, 0));
        vec3 around = 0.25 * (texture(uPicture, uv + e).rgb + texture(uPicture, uv - e).rgb +
                              texture(uPicture, uv + vec2(e.x, -e.y)).rgb + texture(uPicture, uv - vec2(e.x, -e.y)).rgb);
        vec3 fine = base - around;
        blocks = max(blocks + (uKnob2.x - 0.5) * 2.0 * fine, vec3(0.0));
    }
    return fadeIn(base, blocks, fadeShare(uAmount, 0.4));
}
