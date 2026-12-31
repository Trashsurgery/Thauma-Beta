// Gouge (lino print): the picture as a lino print, flat ink on paper with carved lines that follow
// the picture's forms, wide where it is dark and thin where it is light. The lines run along the
// picture's outlines: the slope of its lightness (Sobel) sets their direction, and where the
// picture is flat they ease to 45 degrees, so they never spin on nothing. The direction is taken
// in eight steps round the half turn, each a set of straight stripes fixed to the screen, and the
// two nearest steps are mixed, so the lines bend smoothly with the picture and never crawl. Each
// stripe is inked where it is darker than the picture's tone at the pixel, with an edge a little
// soft, so a moving picture does not shimmer. Knob A line spacing (3 to 20 pixels of a 1080-line
// picture), knob B contrast (how fast the lines thicken into the dark), knob C nicks (short gaps
// along the lines, as where a gouge slipped), knob D colour (black ink on warm paper, to a
// reduction print: a light block in the picture's own colour, posterised, printed first where the
// picture is not light, then the black lines over it). The amount fades it in. Thauma's own maths
// (Sobel, stripe threshold) from the project's own written description; no other code read.
const vec3 kGougePaper = vec3(0.93, 0.9, 0.82);
const vec3 kGougeInk = vec3(0.012, 0.012, 0.016);
#define kGougeNick (6.0 * exp2((uDetail - 0.5) * 3.0))  // a nick's length along the line, in pixels of a 1080-line picture

float gougeTone(vec3 c) { return sqrt(lum(c)); }

// The ink of one direction's stripes: 1 inked, 0 paper, with its nicks.
float gougeStripes(vec2 px, int turnStep, float spacing, float nickLength, float tone, float contrast) {
    float a = float(turnStep) * kHalfTurn / 8.0;
    vec2 n = vec2(cos(a), sin(a));
    float across = dot(px, n) / spacing;
    float s = 0.5 + 0.5 * sin(kTurn * across);
    float level = pow(clamp(1.0 - tone, 0.0, 1.0), contrast) * 0.95;
    float ink = 1.0 - smoothstep(level - 0.04, level + 0.04, s);
    // Nicks: each line is cut along its length into short pieces; a few break.
    // The pieces are numbered so that a piece changes in the paper between two lines (the ink is
    // centred at across = whole + 0.75), never down a line's middle, so a nick takes the whole line.
    ivec2 piece = ivec2(int(floor(across - 0.25)), int(floor(dot(px, vec2(-n.y, n.x)) / nickLength)));
    float nick = step(cellRandom(piece, 71u + uint(turnStep)), uKnob.z * 0.35);
    return ink * (1.0 - nick);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec2 texel = uPixelScale / vec2(textureSize(uPicture, 0));
    // The tone: a cross of five reads a pixel and a half apart.
    vec2 c = 1.5 * texel;
    vec3 mean = (base + texture(uPicture, uv + vec2(c.x, 0.0)).rgb + texture(uPicture, uv - vec2(c.x, 0.0)).rgb +
                 texture(uPicture, uv + vec2(0.0, c.y)).rgb + texture(uPicture, uv - vec2(0.0, c.y)).rgb) / 5.0;
    float tone = gougeTone(mean);
    // The slope two pixels either side.
    vec2 h = 2.0 * texel;
    float tl = gougeTone(texture(uPicture, uv + vec2(-h.x, h.y)).rgb), tc = gougeTone(texture(uPicture, uv + vec2(0.0, h.y)).rgb);
    float tr = gougeTone(texture(uPicture, uv + h).rgb), ml = gougeTone(texture(uPicture, uv - vec2(h.x, 0.0)).rgb);
    float mr = gougeTone(texture(uPicture, uv + vec2(h.x, 0.0)).rgb), bl = gougeTone(texture(uPicture, uv - h).rgb);
    float bc = gougeTone(texture(uPicture, uv - vec2(0.0, h.y)).rgb), br = gougeTone(texture(uPicture, uv + vec2(h.x, -h.y)).rgb);
    vec2 g = vec2((tr + 2.0 * mr + br) - (tl + 2.0 * ml + bl), (tl + 2.0 * tc + tr) - (bl + 2.0 * bc + br)) / 8.0;
    // The direction as a doubled angle (so a line and its reverse are the same), eased to 45
    // degrees where the picture is flat.
    float slope = length(g);
    vec2 doubled = slope > 1e-6 ? vec2(g.x * g.x - g.y * g.y, 2.0 * g.x * g.y) / (slope * slope) : vec2(0.0, 1.0);
    doubled = mix(vec2(0.0, 1.0), doubled, smoothstep(0.004, 0.02, slope));
    float angle = atan(doubled.y, doubled.x) * 0.5;  // -quarter turn .. quarter turn
    float at = (angle < 0.0 ? angle + kHalfTurn : angle) / (kHalfTurn / 8.0);
    int lo = int(floor(at));
    float f = at - float(lo);
    // On a picture under 1080 lines the lines never come closer than 3 real pixels (false bands
    // and grain otherwise) and a nick keeps its 1080-line length in real pixels; at 1080 lines
    // and above nothing changes.
    float spacing = max(mix(3.0, 20.0, uKnob.x), 3.0 / min(uPixelScale, 1.0));
    float nickLength = kGougeNick * max(1.0, 1.0 / uPixelScale);
    vec2 px = toPlane(uv) * 1080.0;
    float contrast = mix(0.5, 2.0, uKnob.y);
    float ink = mix(gougeStripes(px, lo & 7, spacing, nickLength, tone, contrast), gougeStripes(px, (lo + 1) & 7, spacing, nickLength, tone, contrast), f);
    // The paper, or the reduction print's light block where the picture is not light.
    vec3 lab = linearToLab(mean);
    vec3 blockLab = vec3(0.75, floor(lab.yz * 0.6 / 0.035 + 0.5) * 0.035);
    float block = uKnob.w * (1.0 - smoothstep(0.66, 0.74, tone));
    vec3 ground = mix(kGougePaper, labToLinear(blockLab), block);
    vec3 full = mix(ground, kGougeInk, ink);
    return fadeIn(base, full, uAmount);
}
