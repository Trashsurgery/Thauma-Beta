// Yoke (a magnet on an old colour tube): the picture leans and swells, every edge grows coloured
// fringes and whole patches turn the wrong colour, as when a magnet comes near a colour tube. The
// field is the sum of three soft point magnets just off the screen. Each of the tube's three guns
// sees the field at its own place, a little apart, so a field that is the same everywhere moves all
// three alike and a field that changes fast pulls them apart into fringes. The stain (purity) turns
// the colours round, red to green to blue, by how strong the field is. Knob A field (how hard the
// magnets pull), knob B purity (the colour stain, separate from the pull), knob C wander (its own
// clock: the magnets drift slowly on small circles, from still to a screen-twentieth a second),
// knob D degauss (off, each bar, every 4 bars): on the bar the picture shudders four times a second
// for two seconds, swells and dims a little, and the stain clears, building back over eight
// seconds (each bar: by three quarters of the bar). The amount fades it in. Maths after (re)gauss by Stoatworks Labs (MIT); Thauma's own
// shader.
// Flagship lift (12 Nov 2026), knobs 6 and 7. Magnet (rests at the middle): where the magnets sit
// across the screen, all three together, from where they always were (the middle) to a whole screen
// width right (the strongest one, off the left edge at rest, is then off the right edge) or left.
// Sweep (rests at 0): the magnets swing to and fro across the screen on the bar clock, once every
// four bars, up to the screen's whole width either way at the top, so the pull and the stain travel
// with the music (at the far end of the swing on the round's first downbeat, so the knob moves them
// while the bar clock stands). They move together because the three fields are tuned against one
// another: moving one alone cancels it against its neighbour instead of moving the pull.
const float kYokePull = 0.06;      // how far the field moves the picture at full field, per unit of field
const float kYokeGun = 0.004;      // the guns' distance apart, a share of the screen's width
const float kYokeStain = 4.0;      // colour turns (thirds of a full round) per unit of field at full purity
const float kYokeStainFrom = 2.1;  // the field below which there is no stain, so it gathers near the magnets
#define kYokeWander (0.05 * (2.0 * uDetail))    // the magnets' circles, in screen heights
const float kYokeWobble = 0.02;    // the degauss shudder, a share of the screen's width
const float kYokeShudderHz = 4.0;
const float kYokeSwell = 0.03;
const float kYokeDim = 0.08;
const float kYokeEnvelope = 0.5;   // seconds for the degauss to fall to a third
const float kYokeRing = 2.0;       // seconds the degauss lasts
const float kYokeRebuild = 8.0;    // seconds for the stain to build back
const float kYokeCleared = 0.1;    // what is left of the stain just after a degauss

vec2 yokeField(vec2 p) {
    vec2 f = vec2(0.0);
    for (int j = 0; j < 3; ++j) {
        float a = kTurn * (uPhase + float(j) / 3.0);
        vec2 q = j == 0 ? vec2(-0.5 * uAspect - 0.08, 0.05) : (j == 1 ? vec2(0.5 * uAspect + 0.15, 0.42) : vec2(0.15, -0.68));
        float across = uAspect + 0.16;  // a whole screen width: the strongest magnet from just off the left edge to just off the right
        // Sweep reaches half as far again since Athron's test notes (15 Nov 2026; look format 19 moves old
        // looks). Magnet keeps its reach: it already slides the strongest magnet from edge to edge, and
        // further only slid the magnets off the screen, so its top end pulled less, not more (16 Nov 2026).
        if (uKnob2.x != 0.5) q.x += (uKnob2.x - 0.5) * 2.0 * across;
        if (uKnob2.y > 0.0) q.x += 1.5 * uKnob2.y * across * cos(kTurn * (uBarCount + uBarPhase) / 4.0);  // at the far end on the first downbeat
        q += kYokeWander * vec2(cos(a), sin(a));
        float m = j == 0 ? 1.0 : (j == 1 ? -0.7 : 0.8);
        vec2 d = p - q;
        f += m * d / (dot(d, d) + 0.05);
    }
    return f;
}

// The stain after a degauss `t` seconds ago: it falls from what it had built back to (at the end of
// the last wait) to almost nothing over `fall` seconds, then builds back by `full` seconds, so at a
// steady tempo it never jumps. Every 4 bars it builds back over eight seconds after the shudder;
// each bar it is whole again three quarters of the way through the bar, so at any tempo the bar
// shows the build (yoke-1, 12 Nov 2026).
float yokeStainBack(float t, float fall, float full) { return mix(kYokeCleared, 1.0, smoothstep(fall, full, t)); }

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec2 p = toPlane(uv);
    float stain = 1.0, shudder = 0.0;
    if (uChoice.w > 0) {
        float every = uChoice.w == 1 ? 1.0 : 4.0;
        float bars = mod(uBarCount, every) + uBarPhase;
        float t = bars * uBarSeconds;
        float gap = every * uBarSeconds;
        float fall = min(0.75 * kYokeRing, 0.25 * gap);
        float full = uChoice.w == 1 ? max(0.75 * gap, fall + 0.01) : kYokeRing + kYokeRebuild;
        float before = yokeStainBack(gap, fall, full);
        stain = mix(before, yokeStainBack(t, fall, full), smoothstep(0.0, fall, t));
        shudder = exp(-t / kYokeEnvelope) * (1.0 - smoothstep(0.75 * kYokeRing, kYokeRing, t));
        float wob = kYokeWobble * uAspect * shudder * sin(kTurn * kYokeShudderHz * t);
        p = p / (1.0 + kYokeSwell * shudder) + vec2(wob, 0.0);
    }
    // Field twice as strong and purity half as strong again at the top since 15 Nov 2026 (look format 19).
    float pull = 2.0 * kYokePull * uKnob.x;  // the degauss clears the stain only, never the pull (yoke-1)
    float gun = kYokeGun * uAspect;
    vec2 fr = yokeField(p - vec2(gun, 0.0)), fg = yokeField(p), fb = yokeField(p + vec2(gun, 0.0));
    vec3 c = vec3(mirrored(toUV(p + pull * fr)).r, mirrored(toUV(p + pull * fg)).g, mirrored(toUV(p + pull * fb)).b);
    // The stain: where the field is strong, the colours turned round by a share of three; in between, the two neighbouring
    // orders mixed, so the light is kept.
    float turns = mod(1.5 * kYokeStain * uKnob.y * stain * max(length(fg) - kYokeStainFrom, 0.0), 3.0);
    float whole = floor(turns), part = turns - whole;
    vec3 a = whole < 0.5 ? c : (whole < 1.5 ? c.gbr : c.brg);
    vec3 b = whole < 0.5 ? c.gbr : (whole < 1.5 ? c.brg : c);
    vec3 full = mix(a, b, part) * (1.0 - kYokeDim * shudder);
    return fadeIn(base, full, uAmount);
}
