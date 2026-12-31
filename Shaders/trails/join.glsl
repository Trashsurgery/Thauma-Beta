// Trails, last pass: join the carried memory with the new picture.
// Writes four pictures at once:
//   0 the new memory, which the next pass carries (it only ever grows smoothly, so it never flickers)
//   1 the picture shown: blend mode, in front or behind, long echo, Flipbook's held frame, crisp parts on top
//   2 the long echo, a slow average of the shown trails
//   3 Flipbook's held frame
layout(location = 0) out vec4 memoryOut;
layout(location = 1) out vec4 pictureOut;
layout(location = 2) out vec4 echoOut;
layout(location = 3) out vec4 heldOut;

uniform sampler2D uMemory;   // carried and staged memory
uniform sampler2D uMix;      // the new picture (the mixer's wet part)
uniform sampler2D uDry;      // the crisp part laid on top, a = how much it covers
uniform float uDryMix;
uniform float uSpinIn;       // Spin: the new picture joins the memory turned by this angle (radians, grows with time)
uniform int uSpinWhole;      // 1: the picture shown turns with it too (the whole picture, as before 27 Oct 2026); 0: only the trails turn
uniform sampler2D uPaint;    // paint, premultiplied, a = coverage
uniform int uPaintOn;
uniform sampler2D uSilhouette;  // the webcam silhouette (g)
uniform int uSilOn;
uniform float uSilAmount;
uniform vec3 uSilColour;       // linear light
uniform sampler2D uMaskTex;  // a shape picture
uniform int uMaskOn;
uniform float uMaskAmount;   // -1..1
uniform sampler2D uEcho;
uniform int uEchoOn;
uniform float uEchoFollow;   // share of the shown trails the echo takes in this pass
uniform float uEchoAmount;
uniform sampler2D uHeld;
uniform int uHeldMode;       // 0 unused, 1 follow slowly (steady), 2 take a new frame now, 3 keep
uniform float uHeldFollow;
uniform float uHeldShow;     // how much of the held frame is shown

uniform float uKeep;         // share of the memory that survives this pass
uniform float uLevel;        // auto level's hold on top of it this pass (1 none): the styles whose memory adds up
uniform float uLimit;
uniform float uFrames;
uniform int uStyleCount;     // styles showing: more than one while a style change fades
uniform int uStyle[4];
uniform float uStyleW[4];
uniform vec4 uStyleKnob;     // the style's knobs: .xy the first two, .zw the third and fourth (rest at 0; 13 Nov 2026)
uniform vec2 uStyleKnobEF;   // its fifth and sixth (rest at 0)
uniform vec3 uStyleKnobGHI;  // its seventh to ninth (rest at 0; 15 Nov 2026, docs/design/carry-programs.md)
uniform vec4 uTwin;          // Mirror's seam glow (1.1, 15 Nov 2026): .xy where its mirror's middle is (screen heights
                             // from uCentre), .z the seam's light (0 at rest: none), .w its half width
uniform vec2 uBeat;          // the tempo (15 Nov 2026): .x beats a second, .y beats since the start, wrapping every 64 (16 bars)
uniform int uBlendCount;     // the same for blends
uniform int uBlend[4];
uniform float uBlendW[4];
uniform float uFront;        // 0 trails behind the picture .. 1 in front
uniform float uPictureOnTop; // display only: 0 the blend .. 1 the lit fresh picture covers trails
uniform float uBlendAmount;  // display only; unsuffixed modes are classic at 0.5, clean at 1
uniform float uTime;         // the engine's clock, seconds at Yin-Yang's pace, wraps every 1024 (the recipe styles)
uniform vec2 uCentre;        // the loop's centre, screen heights from the middle (Prism breathes about it)
uniform vec2 uPrismShift[5]; // Prism: each copy's nudge this frame, screen heights (engine_trails.cpp prismOrbits)
uniform vec3 uPrismCluster;  // Prism: x the cluster's breath, y depth's swell (divides), z whirl's turn (radians)
uniform int uKeyOn;          // keying (docs/design/feedback-key.md): 0 off
uniform int uKeyMode;        // 1 by brightness, 2 by colour
uniform int uKeyFrom;        // 0 the new picture is keyed, 1 the trails are
uniform float uKeyLevel;     // OkLab lightness a part must be lighter than (brightness)
uniform float uKeyTop;       // and darker than; 1 = no upper edge, as before it (F1)
uniform float uKeySoft;      // 0..1, the key's edges
uniform float uKeyHue;       // radians, OkLCh hue (colour)
uniform float uKeyRange;     // 0..1, how far round from it still passes (1 = half way)
uniform float uKeyMix;       // 0..1
uniform int uKeyInvert;
uniform sampler2D uMixSoft;  // the new picture at half size with every smaller size: made by the engine only while a
                             // style that asks for it shows (StyleRecipe::softMix; Torch's lamp), black otherwise
uniform int uMixSoftOn;      // 0: no soft copy this pass; softPicture() then reads the new picture plain
// The trails' own brightness (x) and contrast (y) less 1, as shown only (15 Nov 2026,
// docs/design/stage-rework.md): the memory fed back never takes them, so they cannot build up.
// 0 and 0 (also what a pass that never sets it reads): the trails as before.
uniform vec2 uToneOff;

// The trails as shown with their brightness and contrast: contrast as an S-curve about mid grey
// on a rough perceptual scale, eased back to the trails as they are below a twentieth, so the
// faint tails a fading loop leaves are never lifted into a grey haze; then the brightness.
vec3 toneTrails(vec3 m) {
    float contrast = 1.0 + uToneOff.y;
    vec3 c = clamp(m, 0.0, 1.0), g = sqrt(c), a = pow(g, vec3(contrast)), b = pow(vec3(1.0) - g, vec3(contrast));
    g = a / max(a + b, vec3(1e-4));
    return (1.0 + uToneOff.x) * mix(c, g * g, smoothstep(vec3(0.0), vec3(0.05), c));
}

// Which style this copy of the program is built for (15 Nov 2026, docs/design/carry-programs.md):
// the engine writes it after this file (style_recipe.cpp). A style number: the copy holds only that
// style's code (every other style's folds away) and runs while that style alone shows, so a carrier
// is never slowed or crowded by the others. -1: the copy that holds every style, run only while a
// style change fades.
int soloStyle();

// The new picture softened over about `radius` screen heights: the soft copy read at the level
// whose texel is that size. Paint and the silhouette are not in it (newPicture() lays them on).
vec3 softPicture(vec2 uv, float radius) {
    if (uMixSoftOn == 0) return texture(uMix, uv).rgb;
    float level = log2(max(1.0, radius * float(textureSize(uMixSoft, 0).y)));
    return textureLod(uMixSoft, uv, level).rgb;
}

// Iris's palette (knobs G to I, 15 Nov 2026; docs/design/carry-iris.md), only while palette (G) is
// above 0: each trail is pulled, a share a pass, towards a colour picked by its age from a ramp, so
// new trails take the ramp's young end and old ones its old end. Palette colour (H) picks the ramp,
// morphing from one to the next: sunset (gold to violet by red), fire (yellow to red), forest
// (lime to teal), ice (cyan to blue), neon (magenta to cyan by blue); the pairs are OkLab hue
// directions. Spread (I) runs from two colours (a soft step half way) through a smooth ramp the
// short way to the long way round the wheel (a rainbow). Only the colour moves, never the
// lightness, and only a share a pass, so it cannot flash; grey trails take a faint tint.
const vec2 kIrisYoung[5] = vec2[5](vec2(0.035, 0.999), vec2(-0.309, 0.951), vec2(-0.616, 0.788), vec2(-0.966, -0.259), vec2(0.866, -0.500));
const vec2 kIrisOld[5] = vec2[5](vec2(0.643, -0.766), vec2(0.906, 0.423), vec2(-0.985, -0.174), vec2(-0.070, -0.998), vec2(-0.966, -0.259));

vec2 irisPalette(vec3 lab, float age) {
    float x = 4.0 * clamp(uStyleKnobGHI.y, 0.0, 1.0);
    int i = min(int(x), 3);
    vec2 young = mix(kIrisYoung[i], kIrisYoung[i + 1], x - float(i));
    vec2 old = mix(kIrisOld[i], kIrisOld[i + 1], x - float(i));
    young /= max(length(young), 1e-4);
    float way = atan(young.x * old.y - young.y * old.x, dot(young, old));  // young to old the short way, signed
    float spread = clamp(uStyleKnobGHI.z, 0.0, 1.0);
    float t = mix(smoothstep(0.4, 0.6, age), age, min(1.0, 2.0 * spread));
    way = mix(way, way - sign(way) * kTurn, max(0.0, 2.0 * spread - 1.0));
    float g = clamp(uStyleKnobGHI.x, 0.0, 1.0);
    float chroma = max(length(lab.yz), 0.1 * g * lab.x);
    return mix(lab.yz, chroma * turn(young, t * way), 1.0 - pow(1.0 - 0.3 * g, uFrames));
}

// What survives of the memory this pass, before it meets the picture.
vec3 survivor(int style, vec3 m, vec3 n) {
    if (style == 1) {  // Iris: dimmer memory walks further round the colour wheel
        float age = 1.0 - clamp(lum(m) / max(uLimit, 1e-3), 0.0, 1.0);
        float walk = 0.05 * uFrames * exp2((uStyleKnob.x - 0.5) * 4.0) * (0.3 + 0.7 * age);
        // Knobs C and D (13 Nov 2026; docs/design/carry-older-knobs.md), each only above 0:
        // attract (C) pulls the hues towards three colours; neon (D) makes the trails more vivid
        // each pass, to a ceiling, never lighter. (Its flow, E, is in carry.glsl.) Black stays
        // black without the colour sums, as turnHue's own early way out did.
        if (max(m.r, max(m.g, m.b)) <= 0.0) return uKeep * uLevel * m;
        vec3 lab = linearToLab(m);
        lab.yz = turn(lab.yz, walk);
        if (uStyleKnob.z > 0.0) lab.yz = turn(lab.yz, -0.08 * uStyleKnob.z * min(uFrames, 4.0) * sin(3.0 * atan(lab.z, lab.y + 1e-6)));
        if (uStyleKnob.w > 0.0) lab.yz *= min(pow(1.0 + 0.08 * uStyleKnob.w, uFrames), max(1.0, 0.33 / max(length(lab.yz), 1e-4)));
        if (uStyleKnobGHI.x > 0.0) lab.yz = irisPalette(lab, age);
        return uKeep * uLevel * labToLinear(lab);
    }
    if (style == 2 || style == 3 || style == 4) {  // Glint, Shade, Inlay: keyed by lightness
        // Keyed on how light a colour looks (OkLab lightness), so a deep blue and a yellow of
        // the same lightness key the same; the key level runs from near black to near white.
        float level = mix(0.15, 0.85, uStyleKnob.x), soft = mix(0.02, 0.3, uStyleKnob.y);
        float light = linearToLab(style == 4 ? n : m).x;
        // Knobs C to F (13 Nov 2026; docs/design/carry-older-knobs.md), each only above 0: edges
        // (E) keys on the new picture's outlines instead, crumble (D) gives every few pixels a key
        // level of its own, bands (C) keeps trails only along bands of the new picture's
        // lightness, hold (F) lets what is kept fade slower. Edges and bands read only the new
        // picture; crumble and hold only take away less or more: nothing can pulse.
        float fresh = uStyleKnob.z > 0.0 || uStyleKnobEF.x > 0.0 ? pow(lum(n), 1.0 / 3.0) : 0.0;
        if (uStyleKnobEF.x > 0.0) light = mix(light, min(8.0 * fwidth(fresh), 1.0), uStyleKnobEF.x);
        if (uStyleKnob.w > 0.0) level += 0.45 * uStyleKnob.w * (2.0 * cellRandom(ivec2(gl_FragCoord.xy / mix(1.0, 3.0, uStyleKnob.w)), 0x51u) - 1.0);
        // Knobs G and H (15 Nov 2026; docs/design/carry-glint-shade-inlay.md), each only above 0:
        // flip (G) turns the key round (Glint at the top keeps what Shade keeps; the middle keeps
        // nothing), so it only chooses what goes and cannot pulse; drip (H) is a move, in carry.glsl.
        float w = smoothstep(level - soft, level + soft, light);
        if (style != 2) w = 1.0 - w;
        if (uStyleKnobGHI.x > 0.0) w = mix(w, 1.0 - w, uStyleKnobGHI.x);
        if (uStyleKnob.z > 0.0) w *= mix(1.0, smoothstep(level - soft, level + soft, abs(fract(fresh * mix(2.0, 9.0, uStyleKnob.z)) - 0.5) * 2.0), uStyleKnob.z);
        float keep = uStyleKnobEF.y > 0.0 ? pow(max(uKeep, 1e-6), 1.0 - 0.97 * uStyleKnobEF.y) : uKeep;
        return keep * uLevel * m * pow(w, uFrames);
    }
    return uKeep * uLevel * m;  // Wake, Flipbook, Twin, Coil (and Prism, Static)
}

// Inside the loop only the blends that never turn a brighter memory into a darker result are
// used (add, screen, lighten, cover); the others add, and show their own look on the picture.
vec3 loopBlend(int mode, vec3 memory, vec3 now) { mode = mode % 23; return blendTrails(mode <= 3 ? mode : 0, memory, now); }

vec3 shownBlend(int mode, vec3 memory, vec3 now) {
    return mix(blendTrails(mode, memory, now), blendTrails(mode, now, memory), uFront);
}

float maskLevel() {
    if (uMaskOn == 0) return 1.0;
    vec4 s = texture(uMaskTex, vUV);
    float level = s.r * s.b;
    if (uMaskAmount < 0.0) level = 1.0 - level;
    return mix(1.0, level, abs(uMaskAmount));
}

// Static: each screen channel of the memory and of the picture as a whole number of 2 to 8 bits
// (knob A, blended between neighbouring counts so it turns smoothly), combined bit by bit (knob
// B: and in its first third, keeping only the bits both have; xor in the middle, the bits only one
// has, so what matches cancels to black and what moves leaves hard bands; or in the last third,
// the bits either has). Only the shown picture is combined: the memory under it changes smoothly,
// so the bands slide rather than flash. Thauma's own maths (study note trail-combine-bits.md).
float staticChannel(float a, float b, int bits, int logic) {
    uint top = (1u << uint(bits)) - 1u;
    uint qa = min(uint(clamp(a, 0.0, 1.0) * float(top + 1u)), top);
    uint qb = min(uint(clamp(b, 0.0, 1.0) * float(top + 1u)), top);
    uint q = logic == 0 ? (qa & qb) : (logic == 1 ? (qa ^ qb) : (qa | qb));
    return float(q) / float(top);
}

// Knobs C to E (13 Nov 2026; docs/design/carry-older-knobs.md), each only above 0, on what is
// shown only: wrap (C) folds the new picture's channels back down as they pass the top, up to
// three times (only the picture's: folding the fading memory would make each trail blink as it
// dims); cross (D) turns the memory's channels round; dither (E) shakes each pixel's level by a
// fixed pattern before the cut into bits, the old-computer dot look.
vec3 staticPicture(vec3 memory, vec3 picture) {
    vec3 a = toScreen(memory), b = toScreen(picture);
    if (uStyleKnob.z > 0.0) b = 1.0 - abs(1.0 - mod(b * (1.0 + 2.0 * uStyleKnob.z), 2.0));
    if (uStyleKnob.w > 0.0) a = mix(a, a.brg, uStyleKnob.w);
    float bits = mix(2.0, 8.0, uStyleKnob.x);
    if (uStyleKnobEF.x > 0.0) {
        float shake = uStyleKnobEF.x * (fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715)))) - 0.5) / exp2(bits);
        a = clamp(a + shake, 0.0, 1.0);
        b = clamp(b + shake, 0.0, 1.0);
    }
    int lo = int(floor(bits));
    int hi = min(lo + 1, 8);
    int logic = min(int(uStyleKnob.y * 3.0), 2);
    // Split (G, 15 Nov 2026; docs/design/carry-static.md), only above 0: each channel moves
    // towards a logic of its own, the next one round from the logic knob's (red the knob's, green
    // the next, blue the one after), so the bands part into clashing colours. A cross-fade, never a
    // jump, so a mover on it cannot flash.
    float split = uStyleKnobGHI.x;
    vec3 s;
    for (int c = 0; c < 3; ++c) {
        s[c] = mix(staticChannel(a[c], b[c], lo, logic), staticChannel(a[c], b[c], hi, logic), bits - float(lo));
        if (split > 0.0 && c > 0) {
            int own = (logic + c) % 3;
            s[c] = mix(s[c], mix(staticChannel(a[c], b[c], lo, own), staticChannel(a[c], b[c], hi, own), bits - float(lo)), split);
        }
    }
    return fromScreen(s);
}

// Keying: how far a colour passes the key, 0..1. By brightness, lighter than the level passes;
// by colour, a hue near the key's passes, and a grey never does (its hue means nothing).
float keyPass(vec3 c) {
    vec3 lab = linearToLab(max(c, vec3(0.0)));
    float soft = mix(0.005, 0.25, uKeySoft);
    float pass;
    if (uKeyMode == 1) {
        pass = smoothstep(uKeyLevel - soft, uKeyLevel + soft, lab.x);
        if (uKeyTop < 1.0) {
            float top = uKeyTop * (1.0 + soft);  // its edge leaves the range as the end comes up to 1
            pass *= 1.0 - smoothstep(top - soft, top + soft, min(lab.x, 1.0));
        }
    } else {
        float chroma = length(lab.yz);
        pass = 0.0;
        if (chroma > 1e-4) {  // atan of a grey is undefined
            float away = mod(abs(atan(lab.z, lab.y) - uKeyHue), kTurn);
            away = min(away, kTurn - away) / (0.5 * kTurn);  // 0 the key's hue .. 1 its opposite
            pass = (1.0 - smoothstep(uKeyRange - soft, uKeyRange + soft, away)) * smoothstep(0.02, 0.06, chroma);
        }
    }
    return uKeyInvert != 0 ? 1.0 - pass : pass;
}

// The loop style recipes' styles (src/styles/, docs/design/style-recipe.md): written after this
// file by the engine, with each recipe's own shader; false for a number no recipe has.
bool recipeStyleResult(int style, vec3 m, vec3 n, float mask, out vec3 memory, out vec3 shown);

// The turn of the new picture styleResult() is given (Spin's angle, or none): set before each call,
// so a style that reads the new picture again (Etch's thickness) reads it turned the same way.
float gSpin = 0.0;

// One style's new memory and shown trails, through every blend showing now.
void styleResult(int style, vec3 m, vec3 n, float mask, out vec3 memory, out vec3 shown) {
    if (recipeStyleResult(style, m, n, mask, memory, shown)) return;
    memory = vec3(0.0);
    shown = vec3(0.0);
    if (style == 6) {
        // Etch: the memory is a slow average of the picture, so it never overshoots; the trails
        // shown are where the picture differs from it: outlines that trail behind anything moving.
        // Thickness (G, 15 Nov 2026; docs/design/carry-etch.md), only above 0: the picture is
        // taken softened over up to about 1.2% of the screen height, in the memory and in the
        // comparison, so the outlines widen from hairlines to bold marker strokes; it fades in from
        // the plain picture over the knob's first quarter, so turning it on never jumps.
        float thick = uStyleKnobGHI.x;
        vec3 p = n;
        if (thick > 0.0) {
            // The soft copy has no paint or webcam silhouette: what they add to the new picture is
            // laid back on, so they stay in the lines.
            vec2 at = toUV(turn(toPlane(vUV), -gSpin));
            vec3 soft = softPicture(at, mix(0.0015, 0.012, thick)) + (n - texture(uMix, at).rgb);
            p = mix(n, soft, min(1.0, 4.0 * thick));
        }
        memory = mix(p, m, uKeep);
        // Knobs C to F (13 Nov 2026; docs/design/carry-older-knobs.md), each only above 0 and on
        // what is shown only: relief (E) compares with the memory a little way off (carved
        // outlines even where nothing moves), heat (C) colours outlines by which way the light
        // changed, contours (D) rings them out into bands, afterimage (F) leaves the opposite
        // colour where something has just gone.
        vec3 ref = uStyleKnobEF.x > 0.0 ? texture(uMemory, vUV + 0.007 * uStyleKnobEF.x * vec2(1.0 / uAspect, -1.0)).rgb : m;
        vec3 edges = mask * min(mix(1.0, 4.0, uStyleKnob.x) * (1.0 + thick) * abs(p - ref), vec3(1.5));
        if (thick > 0.0) {  // the soft outline firmed up into a stroke with an edge, as a marker draws
            float size = max(edges.r, max(edges.g, edges.b));
            edges = mix(edges, edges * (smoothstep(0.04, 0.16, size) / max(size, 0.04)) * min(size + 0.5, 1.0), thick);
        }
        if (uStyleKnob.z > 0.0) {
            float change = mix(1.5, 6.0, uStyleKnob.x) * (1.0 + thick) * (lum(p) - lum(ref));
            float t = min(abs(change), 1.0);
            vec3 heat = change >= 0.0 ? vec3(3.0 * t, 3.0 * t - 1.0, 3.0 * t - 2.0) : vec3(1.5 * t - 0.5, 3.0 * t - 2.0, 2.0 * t);
            heat = clamp(heat, 0.0, 1.0);
            edges = mix(edges, mask * heat * heat, uStyleKnob.z);
        }
        if (uStyleKnob.w > 0.0) {
            float size = max(edges.r, max(edges.g, edges.b));
            float rings = 0.5 + 0.5 * cos(kTurn * size * mix(3.0, 12.0, uStyleKnob.w));
            edges = mix(edges, edges / max(size, 1e-3) * rings * rings * rings * min(8.0 * size, 1.0), uStyleKnob.w);
        }
        // Chalk (H, 15 Nov 2026), only above 0: a still grain, a few pixels long and lying across
        // the screen like chalk dragged over a board, breaks each line where the line is faint and
        // leaves strong lines nearly whole. The grain never moves, so a still line never flickers.
        if (uStyleKnobGHI.y > 0.0) {
            vec2 g = gl_FragCoord.xy * (1080.0 / float(textureSize(uMix, 0).y));  // grain the same at every size
            float grain = 0.65 * cellRandom(ivec2(g / vec2(5.0, 1.6)), 0x63u) + 0.35 * cellRandom(ivec2(g / 1.6), 0x64u);
            float size = max(edges.r, max(edges.g, edges.b));
            float stays = smoothstep(grain - 0.1, grain + 0.1, 1.4 * size) * (0.6 + 0.4 * grain);
            edges *= mix(1.0, stays, uStyleKnobGHI.y);
        }
        vec3 under = n * uStyleKnob.y * 2.0;
        for (int i = 0; i < uBlendCount; ++i) shown += uBlendW[i] * shownBlend(uBlend[i], edges, under);
        if (uStyleKnobEF.y > 0.0) {
            float top = max(m.r, max(m.g, m.b)), bottom = min(m.r, min(m.g, m.b));
            shown += uStyleKnobEF.y * mask * smoothstep(0.0, 0.15, lum(m) - lum(p)) * (vec3(top + bottom) - m);
        }
        return;
    }
    if (style == 9) {
        // Ember: the memory is the brighter of the new picture and the memory faded by a straight
        // step, so a ghost fades at a steady pace and then is simply gone (a white one lasts the
        // time Wake takes to fall to 5% at the same amount), and a shape that holds still never
        // builds brighter than it is. The step is taken in OkLab lightness so the fade looks even.
        // The user's blend only changes what is shown; the loop's own rule never piles up.
        // Knobs C and D (13 Nov 2026; docs/design/carry-older-knobs.md), each only above 0: ash (D)
        // gives every few pixels a lightness below which the ghost goes out; fire (C) turns a
        // cooling ghost's colour towards an ember's, keeping its lightness. Neither makes it
        // lighter. (Its rise, E, is in carry.glsl.)
        vec3 carried = min(m, vec3(uLimit));  // the sharp carry can overshoot a little at edges: a max would keep that as a rim
        // log(uKeep) already carries uFrames (uKeep is the keep share to the power of the frames this pass stands for).
        float fall = uKeep > 1e-6 ? clamp(log(uKeep) / log(0.05), 0.0, 1.0) : 1.0;  // the lightness step this pass
        float soft = uStyleKnob.x;  // 0 a hard end; 1 half the fade is Wake's multiplying share, so the end has a short tail
        vec3 lab = linearToLab(carried);
        float light = max(lab.x - fall * (1.0 - 0.5 * soft), 0.0);
        if (uStyleKnob.w > 0.0) {
            float cut = 0.6 * uStyleKnob.w * cellRandom(ivec2(gl_FragCoord.xy / mix(1.0, 3.0, uStyleKnob.w)), 0x3au);
            light *= smoothstep(cut, cut + 0.04, light);
        }
        lab.yz *= light / max(lab.x, 1e-4);  // the colour goes out with the light
        lab.x = light;
        if (uStyleKnob.z > 0.0) {
            float t = min(light / pow(uLimit, 1.0 / 3.0), 1.0);  // 1 white hot .. 0 out
            lab.yz = mix(lab.yz, light * (0.45 - 0.4 * t * t) * vec2(cos(0.5 + 0.9 * t), sin(0.5 + 0.9 * t)), uStyleKnob.z);
        }
        vec3 faded = mask * labToLinear(lab) * mix(1.0, sqrt(max(uKeep, 1e-6)), soft);
        // Colour keep 0: whole pixels compared by lightness, the brighter one's colour kept entire
        // (a soft band of 0.02 so a crossing never flips hard); 1: channel by channel, so overlaps mix.
        vec3 whole = mix(faded, n, smoothstep(-0.02, 0.02, linearToLab(n).x - linearToLab(faded).x));
        memory = mix(whole, max(faded, n), uStyleKnob.y);
        for (int i = 0; i < uBlendCount; ++i) shown += uBlendW[i] * shownBlend(uBlend[i], faded, n);
        return;
    }
    vec3 kept = mask * survivor(style, m, n);
    if (style == 11) {
        // Static: the memory fades and joins as Wake's (so it only ever changes smoothly); what is
        // shown is the faded memory and the picture combined bit by bit, which replaces the blend.
        for (int i = 0; i < uBlendCount; ++i) memory += uBlendW[i] * loopBlend(uBlend[i], kept, n);
        shown = staticPicture(kept, n);
        return;
    }
    for (int i = 0; i < uBlendCount; ++i) {
        memory += uBlendW[i] * loopBlend(uBlend[i], kept, n);
        shown += uBlendW[i] * shownBlend(uBlend[i], kept, n);
    }
}

// The new picture at a picture coordinate: the mix, turned by `spin` (Spin's angle, or none), with
// paint and the webcam silhouette laid on.
vec3 newPicture(vec2 uv, float spin) {
    vec3 n = texture(uMix, toUV(turn(toPlane(uv), -spin))).rgb;
    if (uPaintOn != 0) {
        vec4 paint = texture(uPaint, uv);
        n = n * (1.0 - paint.a) + paint.rgb;
    }
    if (uSilOn != 0) {
        float s = clamp(texture(uSilhouette, uv).g * uSilAmount, 0.0, 1.0);
        n = n * (1.0 - s) + uSilColour * s;
    }
    return n;
}

// Prism: the new picture joins as five copies, each nudged along its own slow Lissajous orbit and
// passed through a hue filter, added and divided by five. The five filters are hues spaced evenly
// round the wheel and sum to white, so where the copies coincide the picture is exactly itself and
// the tints show only where they separate; the memory then fades as Wake, so each copy leaves its
// own trail and the orbits paint coloured ribbons. The orbits are worked out once a frame by the
// engine (prismOrbits, engine_trails.cpp: 15 Nov 2026, so each pixel no longer works out ten sines,
// and fan, halo and beat kick cost the join nothing): uPrismShift holds each copy's nudge, uPrismCluster
// the cluster's breath about the loop's centre, depth's swell and whirl's turn. A copy nudged past
// the picture's edge brings in black, never a mirrored or tiled far side. Spread 0 is exactly Wake.
vec3 prismPicture(vec3 plain, float spin) {
    if (uStyleKnob.x <= 0.0) return plain;
    float tint = uStyleKnob.y + 3.0 * uStyleKnobEF.x;  // acid (E, 13 Nov 2026): past pure colour into harsh ones
    vec2 swell = (toPlane(vUV) - uCentre) * uPrismCluster.x;
    // Depth (C) and whirl (D), 13 Nov 2026: the whole cluster also swells and turns about the
    // loop's centre.
    vec2 base = vUV;
    if (uStyleKnob.z > 0.0 || uStyleKnob.w > 0.0) base = toUV(turn((toPlane(vUV) - uCentre) / uPrismCluster.y, uPrismCluster.z) + uCentre);
    vec3 sum = vec3(0.0);
    for (int i = 0; i < 5; ++i) {
        vec2 uv = base + (swell + uPrismShift[i]) / vec2(uAspect, 1.0);
        float hue = kTurn * (float(i) / 5.0 + 0.1);
        vec3 filterC = vec3(1.0) + tint * vec3(cos(hue), cos(hue - kTurn / 3.0), cos(hue + kTurn / 3.0));
        bool inside = uv.x >= 0.0 && uv.x <= 1.0 && uv.y >= 0.0 && uv.y <= 1.0;
        sum += filterC * (inside ? newPicture(uv, spin) : vec3(0.0));
    }
    return uStyleKnobEF.x > 0.0 ? max(sum / 5.0, vec3(0.0)) : sum / 5.0;
}

// How far a point is from Twin's nearest mirror line (screen heights), for its seam glow: the same
// mirror carry.glsl's twinWild and plain fold use (moved by follow light, shift and ripple; with
// mirrors up, the nearest edge of its wedge). Read only while the glow is up.
float twinSeam(vec2 q) {
    float a = uStyleKnob.x * kHalfTurn;
    vec2 n = vec2(cos(a), sin(a));
    vec2 along = vec2(-n.y, n.x);
    float ripple = uStyleKnobEF.y;
    vec2 r = q - uTwin.xy + n * (0.07 * ripple * sin(dot(q - uTwin.xy, along) * mix(5.0, 22.0, ripple))) - n * (0.35 * uStyleKnob.w);
    if (uStyleKnob.z <= 0.0) return abs(dot(r, n));
    float wedge = kHalfTurn / (1.0 + 7.0 * uStyleKnob.z);
    float rel = mod(atan(r.y, r.x) - (a - 0.5 * kHalfTurn), 2.0 * wedge);
    rel = rel > wedge ? 2.0 * wedge - rel : rel;
    return length(r) * sin(min(rel, wedge - rel));
}

void main() {
    vec3 m = texture(uMemory, vUV).rgb;
    // Spin turns the new picture as it joins the memory, so the trails keep turning. Unless the
    // whole picture turns, the picture shown takes the new picture upright: the fresh frame stands
    // still and only its echoes turn (Athron, 27 Oct 2026).
    float shownSpin = uSpinWhole != 0 ? uSpinIn : 0.0;
    bool upright = shownSpin != uSpinIn;
    vec2 spunUV = toUV(turn(toPlane(vUV), -shownSpin));
    vec3 n = newPicture(vUV, uSpinIn);
    vec3 nShown = upright ? newPicture(vUV, 0.0) : n;

    float mask = maskLevel();
    // The trails' brightness and contrast (display only): the picture shown is worked out a second
    // time from the toned memory, at the same call as the upright picture, so the join's code does
    // not grow by another copy of every style; the memory fed back is the first call's, untoned.
    bool toned = uToneOff != vec2(0.0);
    vec3 mt = toned ? toneTrails(m) : m;
    vec3 memory = vec3(0.0), shown = vec3(0.0);
    int solo = soloStyle();
    if (solo >= 0) {
        // One style showing, in its own copy of the program: exactly as before 15 Nov 2026.
        vec3 sm, ss;
        // Prism forms its own new picture. The trails' brightness and contrast (display only) work
        // out the picture shown a second time from the toned memory, at the upright picture's call.
        gSpin = uSpinIn;
        styleResult(solo, m, solo == 10 ? prismPicture(n, uSpinIn) : n, mask, sm, ss);
        if (upright || toned) {
            vec3 um, ns = upright ? nShown : n;
            gSpin = upright ? 0.0 : uSpinIn;
            styleResult(solo, mt, solo == 10 ? prismPicture(ns, upright ? 0.0 : uSpinIn) : ns, mask, um, ss);
        }
        memory = uStyleW[0] * sm;
        shown = uStyleW[0] * ss;
    } else {
        for (int i = 0; i < uStyleCount; ++i) {
            vec3 sm = vec3(0.0), ss = vec3(0.0);
            // While a style change fades, the two new pictures (Prism forms its own) are weighted
            // as the styles are. The first pass joins the memory; when the picture shown takes the
            // new picture upright, a second pass works out what is shown from it. Both passes go
            // through this one call, so in this copy, which holds every style, each style's code
            // is compiled once and the copy stays under the graphics driver's size limit. The
            // trails' brightness and contrast (display only) take the same second pass, from the
            // toned memory (15 Nov 2026, docs/design/stage-rework.md).
            int passes = upright || toned ? 2 : 1;
            for (int pass = 0; pass < passes; ++pass) {
                vec3 pn = pass == 0 || !upright ? n : nShown;
                vec3 pm, ps;
                gSpin = pass == 0 || !upright ? uSpinIn : 0.0;
                styleResult(uStyle[i], pass == 0 ? m : mt, uStyle[i] == 10 ? prismPicture(pn, pass == 0 || !upright ? uSpinIn : 0.0) : pn,
                            mask, pm, ps);
                if (pass == 0) sm = pm;
                ss = ps;
            }
            memory += uStyleW[i] * sm;
            shown += uStyleW[i] * ss;
        }
    }
    if (uKeyOn != 0) {
        // Where the new picture cuts through the trails: where it passes the key (keyed on the
        // picture), or where the trails fail it (keyed on the trails). The cut is solid at full
        // mix; the memory takes it as a share a 1/60 s, so it acts alike at any copy rate.
        float pass = keyPass(uKeyFrom == 0 ? n : m);
        float cut = clamp(uKeyMix * (uKeyFrom == 0 ? pass : 1.0 - pass), 0.0, 1.0);
        memory = mix(memory, n, 1.0 - pow(1.0 - cut, max(uFrames, 1e-3)));
        // The picture shown cuts with the new picture upright (Spin on the trails alone), so the
        // cut on screen stands still with the fresh frame; nShown is n when the whole picture turns.
        float shownPass = keyPass(uKeyFrom == 0 ? nShown : m);
        float shownCut = clamp(uKeyMix * (uKeyFrom == 0 ? shownPass : 1.0 - shownPass), 0.0, 1.0);
        shown = mix(shown, nShown, shownCut);
    }
    memory = limitBrightness(memory, uLimit);
    shown = limitBrightness(shown, uLimit);
    vec3 echo = vec3(0.0);
    if (uEchoOn != 0) {
        echo = mix(texture(uEcho, vUV).rgb, shown, uEchoFollow);
        shown = limitBrightness(shown + uEchoAmount * echo * max(vec3(1.0) - shown, vec3(0.0)), uLimit);
    }

    vec3 held = vec3(0.0);
    if (uHeldMode != 0) {
        held = texture(uHeld, vUV).rgb;
        if (uHeldMode == 1) held = mix(held, shown, uHeldFollow);
        else if (uHeldMode == 2) held = shown;
        shown = mix(shown, held, uHeldShow);
    }

    // Blend travel is the last display operation before foreground protection. In particular,
    // long echo, keying and held frames cannot cover the clean source at an unsuffixed 100%.
    float extendedShare = 0.0;
    for (int i = 0; i < uBlendCount; ++i) if (uBlend[i] >= 23) extendedShare += uBlendW[i];
    float first = mix(uBlendAmount, min(2.0 * uBlendAmount, 1.0), extendedShare);
    if (first < 1.0) shown = mix(limitBrightness(mask * uKeep * uLevel * mt, uLimit), shown, first);
    if (uBlendAmount > 0.5 && extendedShare > 0.0)
        shown = mix(shown, limitBrightness(nShown, uLimit), (2.0 * uBlendAmount - 1.0) * extendedShare);

    // A foreground matte from the fresh picture's perceptual lightness: black is open for
    // trails, with a soft edge through the near-black antialiasing pixels. Apply after echo
    // and the held frame so neither can cover the protected source. The memory stays intact.
    if (uPictureOnTop > 0.0) {
        float cover = smoothstep(0.0, 0.1, linearToLab(max(nShown, vec3(0.0))).x);
        shown = mix(shown, limitBrightness(nShown, uLimit), uPictureOnTop * cover);
    }

    // Mirror's seam glow (1.1, 15 Nov 2026, docs/design/carry-mirror.md): a steady line of light
    // along each mirror line, a whiter shade of what is there, on the picture shown only. The
    // memory never takes it, so it cannot spread through the trails (fed back, a turning loop
    // swept it into a sheet of white). Raised with max, never added, so it cannot build or blink.
    if (uTwin.z > 0.0) {
        float w = 0.0;
        if (solo >= 0) w = solo == 7 ? uStyleW[0] : 0.0;
        else for (int i = 0; i < uStyleCount; ++i) w += uStyle[i] == 7 ? uStyleW[i] : 0.0;
        if (w > 0.0) {
            float d = twinSeam(toPlane(vUV) - uCentre) / uTwin.w;
            float g = w * uTwin.z * min(1.0, 2.0 * uStyleKnob.y) * exp(-d * d);
            vec3 tint = mix(vec3(1.0), shown / max(1e-3, max(shown.r, max(shown.g, shown.b))), 0.5);
            shown = max(shown, tint * g);
        }
    }

    vec4 dry = texture(uDry, spunUV);
    vec3 picture = shown * (1.0 - clamp(dry.a * uDryMix, 0.0, 1.0)) + dry.rgb * uDryMix;

    // Every picture written here is a loop (or feeds one): nothing that is not a number gets in.
    const vec4 black = vec4(0.0, 0.0, 0.0, 1.0);
    memoryOut = finiteOr(vec4(memory, 1.0), black);
    pictureOut = finiteOr(vec4(picture, 1.0), black);
    echoOut = finiteOr(vec4(echo, 1.0), black);
    heldOut = finiteOr(vec4(held, 1.0), black);
}
