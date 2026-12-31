// Doppler, loop style 15 (src/styles/doppler.inc): the trails take their colour from the way
// things moved. The memory fades as Wake's but keeps the brighter of itself and the new picture
// (as Ember does), so wherever light holds still the memory equals the picture and nothing reads
// as movement, however long it stays. Where the new picture is lighter than the memory, light has
// arrived; darker, it has left. Across the new picture's edge there (its lightness 8 pixels of a
// 1080 line either way), the way it moved is towards the dark side where it arrived and away from
// the lit side where it left. The new picture joins the memory with its colour swung in OkLab
// towards that direction's hue at its own lightness (right red, up yellow, left teal, down blue;
// colour turn, knob B, turns the wheel), as far as direction colour (knob A) says; the picture
// shown stays as it is, only its trails carry the colour. Lightness never changes, and red's
// colour is held back a little (fast red swaps are a known flash risk). Two further knobs rest at
// 0, where Doppler is just that (13 Nov 2026, Athron: "ways to get intensely weird"):
// - momentum (C) keeps the coloured trails going: each part of the memory is read from behind the
//   way its own colour says it moved, so the trails fly on after the shapes have stopped;
// - rainbow (D) colours the memory by its own lightness (two and a half turns of the colour wheel
//   from black to white), so each trail runs through the colours from its head to its tail as it
//   fades; lightness stays.
// Two more rest at 0 in slots G and H (15 Nov 2026, carrier rework, Athron's pick "Both knobs"):
// - listener (G) is the true Doppler shift: a move in towards the loop's centre turns blue, out
//   from it red, a sideways move keeps its own colour; up, the colour wheel blends into that pair (colour
//   turn still turns it). Momentum then reads that pair as in and out, so trails fly in or out;
// - fast only (H) leaves slow drift plain: how far the edge moved this frame (the change over the
//   slope, in steps of 16 pixels of a 1080-line frame) must pass a bar that rises with the knob.
// Neither brightens anything: lightness stays, red is held back as before.
// Written for Thauma.
float dopplerLight(vec3 c) { return linearToLab(max(c, vec3(0.0))).x; }

void styleDoppler(vec3 m, vec3 n, float mask, out vec3 memory, out vec3 shown) {
    vec2 reach = vec2(8.0 / 1080.0) / vec2(uAspect, 1.0);
    vec2 slope = vec2(dopplerLight(newPicture(vUV + vec2(reach.x, 0.0), uSpinIn)) - dopplerLight(newPicture(vUV - vec2(reach.x, 0.0), uSpinIn)),
                      dopplerLight(newPicture(vUV + vec2(0.0, reach.y), uSpinIn)) - dopplerLight(newPicture(vUV - vec2(0.0, reach.y), uSpinIn)));
    float change = dopplerLight(n) - dopplerLight(m);  // above 0 arrived, below 0 left
    float edge = length(slope);
    float sure = smoothstep(0.03, 0.15, abs(change)) * smoothstep(0.02, 0.1, edge);
    float listener = uStyleKnobGHI.x, fastOnly = uStyleKnobGHI.y;
    if (fastOnly > 0.0) {  // how far the edge moved this frame, in steps of 16 pixels of a 1080-line frame
        float bar = fastOnly;
        sure *= smoothstep(0.5 * bar, bar, abs(change) / (max(edge, 0.02) * max(uFrames, 1.0)));
    }
    vec3 tinted = n;
    if (sure > 1e-3) {
        vec2 way = -sign(change) * slope / max(edge, 1e-4);
        float hue = atan(way.y, way.x) + kTurn * uStyleKnob.y;
        vec3 lab = linearToLab(max(n, vec3(0.0)));
        float most = 0.2 * clamp(min(3.0 * lab.x, 2.5 * (1.0 - lab.x)), 0.0, 1.0);
        vec2 toward = vec2(cos(hue), sin(hue));
        float strength = sure * uStyleKnob.x;
        if (listener > 0.0) {  // out from the centre red, in towards it blue; sideways keeps its own colour
            vec2 outward = toPlane(vUV) - uCentre;
            float away = dot(way, outward / max(length(outward), 1e-4)) * smoothstep(0.0, 0.05, length(outward));
            toward = mix(toward, turn(away >= 0.0 ? vec2(1.0, 0.0) : vec2(0.0, -1.0), kTurn * uStyleKnob.y), listener);
            strength *= mix(1.0, abs(away), listener);
        }
        vec2 aim = toward * most;
        aim.x = min(aim.x, 0.12);
        lab.yz = mix(lab.yz, aim, strength);
        tinted = max(labToLinear(lab), vec3(0.0));
    }
    float momentum = uStyleKnob.z, rainbow = uStyleKnob.w;
    vec3 carried = m;
    if (momentum > 0.0 || rainbow > 0.0) {
        vec3 lab = linearToLab(max(m, vec3(0.0)));
        float coloured = smoothstep(0.02, 0.06, length(lab.yz));
        if (momentum > 0.0) {  // read from behind the way the colour says it moved
            float way = atan(lab.z, lab.y) - kTurn * uStyleKnob.y;
            vec2 along = vec2(cos(way), sin(way));
            if (listener > 0.0) {  // red moved out from the centre, blue in towards it
                vec2 outward = toPlane(vUV) - uCentre;
                float away = clamp(dot(along, vec2(1.0, 1.0)), -1.0, 1.0) * smoothstep(0.0, 0.05, length(outward));
                along = mix(along, away * outward / max(length(outward), 1e-4), listener);
            }
            vec2 back = coloured * momentum * (6.0 / 1080.0) * max(uFrames, 0.0) * along;
            carried = texture(uMemory, toUV(toPlane(vUV) - back)).rgb;
            lab = linearToLab(max(carried, vec3(0.0)));
        }
        if (rainbow > 0.0) {  // the hue follows the trail's lightness, so it runs through the colours as it fades
            float hue = kTurn * 2.5 * lab.x;
            float most = 0.2 * clamp(min(3.0 * lab.x, 2.5 * (1.0 - lab.x)), 0.0, 1.0);
            lab.yz = mix(lab.yz, most * vec2(cos(hue), sin(hue)), rainbow);
            carried = max(labToLinear(lab), vec3(0.0));
        }
    }
    vec3 kept = mask * survivor(0, carried, n);  // fades as Wake's (0), so a later number change needs no edit here
    memory = max(kept, tinted);
    shown = vec3(0.0);
    for (int i = 0; i < uBlendCount; ++i) shown += uBlendW[i] * shownBlend(uBlend[i], kept, n);
}
