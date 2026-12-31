// Corona (echo of shape): the outlines of past pictures, each grown outwards by its age, so shapes
// leave rings of themselves spreading from the middle. Knob A growth, knob B outline width (1 to
// 6 pixels at 1080p). Free: the last second's pictures, six outlines. Knob C locks it to the bar:
// the picture on each of the last two downbeats returns as a ring that grows outwards by knob A
// over two bars, swelling in and fading out, so a new ring starts on every bar line.
// Flagship lift (12 Nov 2026), knobs 6 to 9, each resting where the picture is as it always was:
// twist (middle: none; either way the rings turn as they grow, up to a quarter turn over a ring's
// life, left one way and right the other), origin across and origin up (the point the rings grow
// from, the middle of the screen at their middles), and life (how long a ring lives: at the middle
// two bars locked and the last 0.9 seconds free, as before; half that at the left, twice at the right).
// 15 Nov 2026 (Athron's test notes): Shrink (knob 4, new, at 0 as before) turns the rings round:
// as it comes up, the growth slides from the Growth knob's own amount to the rings shrinking right
// in to the origin (Growth keeps its old meaning, so every older look reads back as it was);
// Twist reaches two whole turns over a ring's life at its ends (was a quarter turn; older looks open
// on the same twist through look format 19).
#define kCoronaLife (exp2((uKnob2.w - 0.5) * 2.0))  // 0.5 to 2 times the old life
#define kCoronaGrowth mix(uKnob.x, -1.0, uKnob.w)   // the old growth, slid to -1 (all the way in) by Shrink
float outline(vec2 at, float ago, vec2 h, bool locked) {
    if (locked) {
        float gx = lum(pastAny(at + vec2(h.x, 0.0), ago)) - lum(pastAny(at - vec2(h.x, 0.0), ago));
        float gy = lum(pastAny(at + vec2(0.0, h.y), ago)) - lum(pastAny(at - vec2(0.0, h.y), ago));
        return clamp(length(vec2(gx, gy)) * 3.0, 0.0, 1.0);
    }
    float gx = lum(pastFast(at + vec2(h.x, 0.0), ago)) - lum(pastFast(at - vec2(h.x, 0.0), ago));
    float gy = lum(pastFast(at + vec2(0.0, h.y), ago)) - lum(pastFast(at - vec2(0.0, h.y), ago));
    return clamp(length(vec2(gx, gy)) * 3.0, 0.0, 1.0);
}

// Where a ring that has grown by `grow` (0: not yet) reads its past picture: grown out from the
// origin (or shrunk in toward it, grow under 0), and turned about it by the twist times its share
// `t` of its life. With no twist, the origin in the middle and growth outward this is
// toUV(toPlane(uv) / (1 + grow)), as it always was. A read that lands past the screen's
// edge (a twist, or a moved origin) is folded back like a mirror (15 Nov 2026, Athron's test notes:
// black glitch lines): it used to read the edge pixels smeared into straight streaks, and the
// outline finder drew their sides as lines. Inside the screen nothing changes.
vec2 coronaAt(vec2 uv, float grow, float t) {
    vec2 o = toPlane(uKnob2.yz);
    vec2 p = toPlane(uv) - o;
    p = grow >= 0.0 ? p / (1.0 + grow) : p * (1.0 - grow);  // inward: read further out, so the ring shrinks
    float twist = (uKnob2.x - 0.5) * 2.0;
    if (twist != 0.0) p = turn(p, twist * 2.0 * kTurn * t);
    vec2 at = toUV(o + p);
    if (any(lessThan(at, vec2(0.0))) || any(greaterThan(at, vec2(1.0)))) at = 1.0 - abs(1.0 - mod(at, 2.0));
    return at;
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float width = mix(1.0, 6.0, uKnob.y) / 1080.0;
    vec2 h = width / vec2(uAspect, 1.0);
    vec3 glow = vec3(0.0);
    float life = kCoronaLife;
    if (uChoice.z == 1) {
        float span = 2.0 * life;  // a ring's life in bars: 1 to 4, two at the knob's middle
        for (int k = 0; k < 4; ++k) {
            float bars = uBarPhase + float(k);  // the ring's age in bars
            if (bars >= span) break;
            float t = bars / span;              // and as a share of its life
            float ago = bars * uBarSeconds;
            vec2 at = coronaAt(uv, kCoronaGrowth * 1.6 * t, t);
            vec3 c = pastAny(at, ago);
            vec3 ink = min(c / max(maxChannel(c), 0.02), vec3(1.0));
            float weight = 1.4 * sin(3.14159265 * t);  // swells in from nothing and fades out again: never a flash
            glow += outline(at, ago, h, true) * weight * ink;
        }
    } else {
        for (int k = 1; k <= 6; ++k) {
            float ago = 0.15 * life * float(k);
            vec2 at = coronaAt(uv, kCoronaGrowth * 0.8 * ago, float(k) / 6.0);
            // Past the fast memory's second (life above its middle) the slow memory carries on.
            vec3 c = life > 1.0 ? pastAny(at, ago) : pastFast(at, ago);
            vec3 ink = min(c / max(maxChannel(c), 0.02), vec3(1.0));
            glow += outline(at, ago, h, life > 1.0) * pow(1.0 - float(k) / 7.0, exp2((uDetail - 0.5) * 3.0)) * ink;
        }
    }
    vec3 full = base + 0.6 * glow * max(vec3(1.0) - base, vec3(0.0));
    return fadeIn(base, full, uAmount);
}
