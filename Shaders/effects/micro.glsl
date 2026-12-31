// Micro (old machines' pictures): the picture as an old games console or home computer showed
// it: fat pixels at that machine's line count, only the colours it could make, gradients dithered
// in a fixed pattern, and colour clash (each small block of the screen sharing one colour family,
// while every pixel keeps its own lightness). Knob A machine: handheld greens (144 lines, four
// greens), 8-bit console (240 lines, its master palette of 54 colours, clash in 16-pixel blocks),
// home micro (192 lines, 15 colours), home computer (200 lines, 16 colours), 2, 3 or 5 bits a
// channel (192, 224 and 240 lines), then red goggles, 16-bit console, 16-bit console rich and 32-bit
// disc console (below). Knob B pixel size (four times coarser at the left to twice as
// fine at the right, the machine's own in the middle), knob C dither, knob D clash. The dither
// pattern is fixed to the fat pixels, so a still picture never shimmers. The amount fades it in.
// Maths and palette tables after NESolume by Stoatworks Labs (MIT); Thauma's own shader.

// The fixed palettes, in OkLab: four handheld greens, then the console's 54 colours, the home
// micro's 15, the home computer's 16 (from NESolume's palette store, MIT).
const vec3 kMicroLab[89] = vec3[89](
    vec3(0.30148, -0.06533, 0.04884), vec3(0.44784, -0.07714, 0.05651), vec3(0.69475, -0.08932, 0.14015),
    vec3(0.74411, -0.09262, 0.15062), vec3(0.44590, 0.00000, 0.00000), vec3(0.29082, -0.01772, -0.14868),
    vec3(0.31008, -0.01394, -0.19398), vec3(0.31301, 0.04401, -0.17903), vec3(0.29879, 0.09677, -0.11631),
    vec3(0.30864, 0.12569, -0.00505), vec3(0.28345, 0.09609, 0.05687), vec3(0.25865, 0.04182, 0.05241),
    vec3(0.26583, -0.03472, 0.05469), vec3(0.30422, -0.07718, 0.06297), vec3(0.32188, -0.08689, 0.06668),
    vec3(0.30861, -0.08331, 0.06393), vec3(0.29202, -0.04211, -0.03004), vec3(0.00000, 0.00000, 0.00000),
    vec3(0.67542, 0.00306, -0.00209), vec3(0.46214, -0.02910, -0.19518), vec3(0.47374, 0.00011, -0.26373),
    vec3(0.47717, 0.06730, -0.25051), vec3(0.47591, 0.15598, -0.15904), vec3(0.47061, 0.18098, -0.02281),
    vec3(0.44804, 0.13785, 0.06965), vec3(0.42491, 0.05854, 0.08620), vec3(0.44695, -0.04121, 0.09177),
    vec3(0.48626, -0.11445, 0.10057), vec3(0.50883, -0.13558, 0.10539), vec3(0.49292, -0.12287, 0.07981),
    vec3(0.46980, -0.06780, -0.04814), vec3(0.94703, -0.00280, 0.00192), vec3(0.67427, -0.04513, -0.13710),
    vec3(0.63634, 0.02600, -0.16280), vec3(0.64538, 0.12561, -0.16248), vec3(0.69282, 0.20253, -0.13850),
    vec3(0.68206, 0.19874, -0.05093), vec3(0.68147, 0.14715, 0.06849), vec3(0.68984, 0.05326, 0.13168),
    vec3(0.70593, -0.06433, 0.14494), vec3(0.73946, -0.14064, 0.15259), vec3(0.75502, -0.17683, 0.14926),
    vec3(0.74694, -0.15920, 0.09013), vec3(0.71318, -0.09200, -0.06104), vec3(0.35618, 0.00000, 0.00000),
    vec3(0.82986, -0.02465, -0.05391), vec3(0.81146, 0.01720, -0.06510), vec3(0.81246, 0.05759, -0.06631),
    vec3(0.82797, 0.09019, -0.05970), vec3(0.81960, 0.08273, -0.02710), vec3(0.81987, 0.06043, 0.02600),
    vec3(0.83549, 0.01403, 0.07558), vec3(0.83947, -0.04251, 0.10561), vec3(0.84813, -0.08385, 0.10946),
    vec3(0.85338, -0.09095, 0.08513), vec3(0.85176, -0.08980, 0.03932), vec3(0.84342, -0.04790, -0.03414),
    vec3(0.71000, -0.00301, 0.00207), vec3(0.00000, 0.00000, 0.00000), vec3(0.39740, -0.02854, -0.27389),
    vec3(0.55208, 0.19769, 0.11064), vec3(0.61689, 0.24139, -0.14872), vec3(0.76175, -0.20563, 0.15781),
    vec3(0.79600, -0.13139, -0.03464), vec3(0.85102, -0.06275, 0.17458), vec3(0.87917, 0.00000, 0.00000),
    vec3(0.45201, -0.03246, -0.31153), vec3(0.62796, 0.22486, 0.12585), vec3(0.70167, 0.27457, -0.16916),
    vec3(0.86644, -0.23389, 0.17950), vec3(0.90540, -0.14944, -0.03940), vec3(0.96798, -0.07137, 0.19857),
    vec3(1.00000, 0.00000, 0.00000), vec3(0.00000, 0.00000, 0.00000), vec3(1.00000, 0.00000, 0.00000),
    vec3(0.45052, 0.09757, 0.05057), vec3(0.72834, -0.07220, -0.03064), vec3(0.50188, 0.12156, -0.09349),
    vec3(0.63687, -0.11151, 0.09034), vec3(0.38724, 0.03714, -0.14071), vec3(0.81977, -0.05306, 0.10558),
    vec3(0.50011, 0.05158, 0.07763), vec3(0.39087, 0.00272, 0.07985), vec3(0.60777, 0.09214, 0.04467),
    vec3(0.43128, 0.00000, 0.00000), vec3(0.57268, 0.00000, 0.00000), vec3(0.83364, -0.11534, 0.10330),
    vec3(0.57657, 0.04434, -0.12911), vec3(0.70251, 0.00000, 0.00000));
const int kMicroFirst[4] = int[4](0, 4, 58, 73);
const int kMicroCount[4] = int[4](4, 54, 15, 16);
// Machines 7 to 10 (knobs set A, 15 Nov 2026; look format 19 keeps an old look's machine), from bit
// depths alone, no palette files: red goggles (224 lines, four shades of red on black and a faint
// second image three fat pixels over, for depth), 16-bit console (224 lines, 3 bits a channel, a
// hard dither), 16-bit console rich (224 lines, 5 bits a channel, each fat pixel blended half with
// its right neighbour, light scanlines) and 32-bit disc console (240 lines, 5 bits a channel, a fine
// dither, the picture in blocks of eight fat pixels each nudged by a whole pixel, the wobble of its
// shapes snapping to whole pixels).
const float kMicroLines[11] = float[11](144.0, 240.0, 192.0, 200.0, 192.0, 224.0, 240.0, 224.0, 224.0, 224.0, 240.0);
const float kMicroBits[11] = float[11](0.0, 0.0, 0.0, 0.0, 2.0, 3.0, 5.0, 2.0, 3.0, 5.0, 5.0);
// One palette step, in the square root of linear light, for the dither: about the gap between
// neighbouring levels of each machine.
const float kMicroStep[11] = float[11](0.3, 0.15, 0.25, 0.2, 0.33, 0.14, 0.032, 0.33, 0.22, 0.032, 0.06);

// The mean of four reads at the quarter points of a square `size` (in uv) at `corner`.
vec3 microMean(vec2 corner, vec2 size) {
    return 0.25 * (texture(uPicture, corner + size * vec2(0.25, 0.25)).rgb + texture(uPicture, corner + size * vec2(0.75, 0.25)).rgb +
                   texture(uPicture, corner + size * vec2(0.25, 0.75)).rgb + texture(uPicture, corner + size * vec2(0.75, 0.75)).rgb);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    int machine = uChoice.x;
    float scale = uKnob.y < 0.5 ? pow(4.0, (uKnob.y - 0.5) * 2.0) : pow(2.0, (uKnob.y - 0.5) * 2.0);
    // Never more fat pixels than half the real picture's rows, so each is at least two real pixels;
    // at 1080 lines and above the cap is past every machine's top.
    float lines = min(kMicroLines[machine] * scale, 540.0 * uPixelScale);
    vec2 grid = vec2(lines * uAspect, lines);  // fat pixels across and down
    vec2 cell = floor(uv * grid);
    if (machine == 10) {
        vec2 blockAt = floor(cell / 8.0);
        cell += floor(vec2(cellRandom(ivec2(blockAt), 0x7073u), cellRandom(ivec2(blockAt), 0x7074u)) * 2.999) - 1.0;
    }
    vec3 c = microMean(cell / grid, 1.0 / grid);
    if (machine == 9) c = mix(c, microMean((cell + vec2(1.0, 0.0)) / grid, 1.0 / grid), 0.5);
    // Clash: the block's colour family, this pixel's own lightness.
    float block = machine == 1 ? 16.0 : 8.0;
    vec2 bcell = floor(cell / block);
    vec3 lab = linearToLab(c);
    if (uKnob.w > 0.0) {
        vec3 own = linearToLab(microMean(bcell * block / grid, block / grid));
        lab.yz = mix(lab.yz, own.yz, uKnob.w);
    }
    c = max(labToLinear(lab), vec3(0.0));
    // Dither, in the square root of linear light, fixed to the fat pixels.
    vec3 s = sqrt(c) + (pattern4(cell) - 0.5) * uKnob.z * kMicroStep[machine];
    c = max(s, vec3(0.0));
    c *= c;
    vec3 full;
    if (machine == 7) {
        float levels = exp2(max(1.0, kMicroBits[machine] + (uDetail - 0.5) * 2.0)) - 1.0;
        float l = floor(sqrt(clamp(lum(c), 0.0, 1.0)) * levels + 0.5) / levels;
        float far = floor(sqrt(clamp(lum(microMean((cell + vec2(3.0, 0.0)) / grid, 1.0 / grid)), 0.0, 1.0)) * levels + 0.5) / levels;
        full = vec3(1.0, 0.04, 0.06) * max(l * l, 0.25 * far * far);
    } else if (machine >= 4) {
        float levels = exp2(max(1.0, kMicroBits[machine] + (uDetail - 0.5) * 2.0)) - 1.0;
        full = pow(floor(sqrt(clamp(c, 0.0, 1.0)) * levels + 0.5) / levels, vec3(2.0));
        if (machine == 9) full *= fract(uv.y * grid.y) > 0.75 ? 0.82 : 1.0;
    } else {
        int first = kMicroFirst[machine], count = kMicroCount[machine];
        vec3 want = linearToLab(max(c * exp2((uDetail - 0.5) * 2.0), vec3(0.0)));
        int best = first;
        float bestGap = 1e9;
        for (int i = 0; i < 54; ++i) {
            if (i >= count) break;
            vec3 d = want - kMicroLab[first + i];
            // The handheld's four greens are chosen by lightness alone.
            float gap = machine == 0 ? d.x * d.x : dot(d, d);
            if (gap < bestGap) {
                bestGap = gap;
                best = first + i;
            }
        }
        full = max(labToLinear(kMicroLab[best]), vec3(0.0));
    }
    return fadeIn(base, full, uAmount);
}
