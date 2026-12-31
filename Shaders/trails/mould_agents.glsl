// Mould's agents: one texel of this picture is one agent (x and y in texels of the trail map, its
// heading in radians), after Jeff Jones, "Characteristics of pattern formation and evolution in
// approximations of Physarum transport networks" (Artificial Life 16, 2010). Each step an agent:
//   1. reads the trail map at three sensors a sensor offset ahead: straight on, and turned left and
//      right by the sensor angle;
//   2. keeps its heading if straight on reads most; turns by the rotation angle to a side picked by
//      a hash of the agent and the step (the paper picks at random) if both sides read more than
//      straight on; otherwise turns by the rotation angle toward the stronger side;
//   3. moves its step size forward, wrapping round at the map's edges.
// It then deposits trail where it lands (the points pass, mould_points.vert). Uniforms: uAgents
// (the agents' previous step), uTrail (the trail map, read wrapping), uGrid (the map's size in
// texels), uSensor (sensor offset, texels), uSensorAngle and uTurn (radians), uSpeed (texels a
// step), uStep (the steps run so far, salting the hash), uStart (1: place the agents afresh: each
// at a hashed point with a hashed heading, never a fresh random).
out vec4 fragColor;

uniform vec2 uKnobDE;  // the stage's knobs D and E, -2..2, 0 at rest (15 Nov 2026, docs/design/stage-rework.md)
uniform sampler2D uAgents;
uniform sampler2D uTrail;
uniform sampler2D uMemory;  // the carried memory: knob E's food pull up smells it (15 Nov 2026)
uniform vec2 uGrid;
uniform float uSensor;
uniform float uSensorAngle;
uniform float uTurn;
uniform float uSpeed;
uniform int uStep;
uniform int uStart;

float sense(vec2 pos, float heading) {
    vec2 q = pos + uSensor * vec2(cos(heading), sin(heading));
    return texture(uTrail, q / uGrid).r;  // the map repeats, so a sensor past an edge reads the other side
}

// Knob E "food pull" up (15 Nov 2026, docs/design/stage-rework/mould.md): a sensor also smells the
// memory's bright parts there (uMemory, the same place as on the trail map; from 0.35, above the veins'
// own dim ink, to 0.65), so lit ground reads as if it held more trail: the trail it holds counts
// 1 + `pull` times over and `pull` times 25 is added (25 is where a vein shows two thirds in the stage
// pass). With the dark ground starving (mould_trail.glsl) the agents gather on the bright parts.
float senseFed(vec2 pos, float heading, float pull) {
    vec2 q = pos + uSensor * vec2(cos(heading), sin(heading));
    float b = smoothstep(0.35, 0.65, lum(texture(uMemory, fract(q / uGrid)).rgb));
    return texture(uTrail, q / uGrid).r * (1.0 + pull * b) + 25.0 * pull * b;
}

void main() {
    ivec2 c = ivec2(gl_FragCoord.xy);
    if (uStart == 1) {
        vec2 pos = vec2(cellRandom(c, 401u), cellRandom(c, 409u)) * uGrid;
        fragColor = vec4(pos, cellRandom(c, 419u) * kTurn, 1.0);
        return;
    }
    vec4 a = texelFetch(uAgents, c, 0);
    vec2 pos = a.xy;
    float heading = a.z;
    // The knobs' own hashes: eight salts a step, far from the 431 + step the turn picks with, so no
    // two draws share one.
    uint salt = 0x4d6f756cu + 8u * uint(uStep);
    float ahead, left, right;
    if (uKnobDE.y > 0.0) {
        float pull = exp2(3.0 * min(uKnobDE.y, 2.0)) - 1.0;  // 7 at +100%, 63 at the mover's +200%
        ahead = senseFed(pos, heading, pull);
        left = senseFed(pos, heading + uSensorAngle, pull);
        right = senseFed(pos, heading - uSensorAngle, pull);
    } else {
        ahead = sense(pos, heading);
        left = sense(pos, heading + uSensorAngle);
        right = sense(pos, heading - uSensorAngle);
    }
    if (ahead > left && ahead > right) {
        // straight on is strongest: keep going
    } else if (ahead < left && ahead < right) {
        heading += (cellRandom(c, 431u + uint(uStep)) < 0.5 ? 1.0 : -1.0) * uTurn;
    } else if (left > right) {
        heading += uTurn;
    } else if (right > left) {
        heading -= uTurn;
    }
    if (uKnobDE.y < 0.0) {
        // Knob E "food pull" down (15 Nov 2026, docs/design/stage-rework/mould.md): the agents roam wild.
        // Each step an agent's heading also wobbles by a hashed share of its turning angle, up to half of it
        // either way at -100% (all of it at the mover's -200%), so the veins fray, wander and cross.
        float wild = 0.5 * min(-uKnobDE.y, 2.0);
        heading += (cellRandom(c, salt) * 2.0 - 1.0) * wild * uTurn;
    }
    float speed = uSpeed;
    if (uKnobDE.x != 0.0) {
        // Knob D "crawl speed" (15 Nov 2026): how far an agent moves a step. Down slower (a third at
        // -100%, an eighth at the mover's -200%), up faster (2.4 times at +100%, 5.7 at +200%), but never
        // past 0.6 of the sensor offset (5.4 texels with knob A in the middle), so an agent never steps
        // beyond what it sensed. A step's length,
        // not a clock: turning it changes the pace from here on, the agents never jump.
        float d = clamp(uKnobDE.x, -2.0, 2.0);
        speed = min(uSpeed * exp2(d * (d < 0.0 ? 1.5 : 1.25)), 0.6 * uSensor);
    }
    heading = mod(heading, kTurn);
    pos = mod(pos + speed * vec2(cos(heading), sin(heading)), uGrid);
    if (uKnobDE.y > 0.0) {
        // Knob E "food pull" up: an agent on dark ground (the memory under 0.35 there, which leaves the
        // veins' own dim ink dark) is hungry: a hashed few each step (5% at +100%, 10% at +200%) look at
        // two hashed places and move to the first one lit (0.35 and up), with a hashed heading. Agents on
        // the light stay, so over a few seconds the swarm leaves the dark and settles on the picture's
        // bright parts. With nothing lit no agent moves, and the network stays, thinner and fainter.
        float f = min(uKnobDE.y, 2.0);
        float dark = 1.0 - smoothstep(0.1, 0.35, lum(texture(uMemory, pos / uGrid).rgb));
        if (cellRandom(c, salt + 1u) < 0.05 * f * dark) {
            for (uint n = 0u; n < 2u; ++n) {
                vec2 there = vec2(cellRandom(c, salt + 2u + 3u * n), cellRandom(c, salt + 3u + 3u * n)) * uGrid;
                if (lum(texture(uMemory, there / uGrid).rgb) >= 0.35) {
                    pos = there;
                    heading = cellRandom(c, salt + 4u + 3u * n) * kTurn;
                    break;
                }
            }
        }
    }
    fragColor = finiteOr(vec4(pos, heading, 1.0), vec4(0.5 * uGrid, 0.0, 1.0));
}
