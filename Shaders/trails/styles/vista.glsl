// Vista, loop style 21 (src/styles/vista.inc), the join: Wake's faded memory under a haze along
// the horizon line, where the carry squeezes the receding past below the size of a pixel. The
// haze darkens the memory within 0.05 screen heights of the line, more the faster it travels
// (knob A), so fine detail goes misty before it can shimmer and the line reads as distance. A
// little of the haze stays at still travel, so the line can be seen and set before the past moves.
// Horizon (knob B) is the line's height; bend (knob D) bows it as the point file does. Haze (knob
// E, rests at 0) widens the band to half a screen height, so the far past dissolves into fog long
// before the line. Tilt (knob G, rests at 0; 15 Nov 2026) turns the line as the point file turns the
// floor. Glow (knob I, rests at 0) lights the memory up as it nears the line, up to four times as
// bright, from 0.6 screen heights away, in the picture shown only: the memory kept is untouched,
// so the glow cannot build up or flash, and the haze still closes it at the line, where the finest
// detail would shimmer. The point file (vista-point.glsl) does the moving. Written for Thauma.
void styleVista(vec3 m, vec3 n, float mask, out vec3 memory, out vec3 shown) {
    float s = 2.0 * uStyleKnob.x - 1.0;
    vec2 q = toPlane(vUV) - uCentre;
    if (uStyleKnobGHI.x > 0.0) q = turn(q, -3.14159265 * uStyleKnobGHI.x);
    float h = mix(-0.45, 0.45, uStyleKnob.y) + 0.6 * uStyleKnob.w * q.x * q.x;
    float away = abs(h - q.y);
    float fog = smoothstep(0.0, 0.05 + 0.45 * uStyleKnobEF.x, away);
    float haze = pow(max(fog, 1e-3), 0.25 * uFrames * mix(0.2, 1.0, max(abs(s), uStyleKnob.w)));  // a bowed line reads thicker
    vec3 kept = mask * haze * survivor(0, m, n);  // Wake's faded memory, Auto level included
    memory = vec3(0.0);
    shown = vec3(0.0);
    for (int i = 0; i < uBlendCount; ++i) {
        memory += uBlendW[i] * loopBlend(uBlend[i], kept, n);
        shown += uBlendW[i] * shownBlend(uBlend[i], kept, n);
    }
    if (uStyleKnobGHI.z > 0.0) shown += 3.0 * uStyleKnobGHI.z * (1.0 - smoothstep(0.0, 0.6, away)) * kept;
}
