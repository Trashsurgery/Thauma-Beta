// Gouache (paint): the picture repainted as flat patches of paint with crisp edges between them.
// Around each pixel a square patch is read on a five by five grid and cut into four overlapping
// corner squares of three by three; each corner's colour is its mean, and the corners that vary
// least win, so flat areas flatten while an edge keeps to whichever side the pixel is on (the
// Kuwahara filter, Kuwahara, Hachimura, Eiho and Kinoshita 1976). The corners are weighed softly
// by how little they vary rather than one picked outright (after Papari, Petkov and Campisi 2007),
// so a moving edge never flips from one corner's paint to another's in a frame. Knob A brush size
// (the patch 4 to 32 pixels of a 1080-line picture across), knob B crisp (all four corners
// alike, a soft wash, to the least varied one almost alone, hard flat patches), knob C colour
// (the paint's colour strength, as it is up to half as rich again), knob D canvas (a woven canvas
// pressed into the paint, fixed to the screen). The amount fades the painted picture in.
// Thauma's own maths from the published filter.
#define kGouacheCanvasDepth (0.28 * uDetail)  // how far the canvas weave lightens and darkens the paint

// Reads in the square root of linear light: close to screen values, where equal steps look equal,
// but with no ceiling, so light past white keeps its brightness.
vec3 gouacheRead(vec2 uv) { return sqrt(max(texture(uPicture, uv).rgb, vec3(0.0))); }

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float across = mix(4.0, 32.0, uKnob.x * uKnob.x) * uPixelScale;  // the patch, in this picture's pixels
    vec2 step = across / 4.0 / vec2(textureSize(uPicture, 0));
    // The grid's 25 reads, row by row.
    vec3 c[25];
    for (int j = 0; j < 5; ++j)
        for (int i = 0; i < 5; ++i) c[j * 5 + i] = gouacheRead(uv + (vec2(i, j) - 2.0) * step);
    // The four corner squares: their mean and how much they vary (summed over the channels).
    float sharp = 16.0 * uKnob.y;
    vec3 mean[4];
    float spread[4];
    float least = 1e9;
    for (int q = 0; q < 4; ++q) {
        int x0 = (q % 2) * 2, y0 = (q / 2) * 2;
        vec3 sum = vec3(0.0), sum2 = vec3(0.0);
        for (int j = 0; j < 3; ++j)
            for (int i = 0; i < 3; ++i) {
                vec3 v = c[(y0 + j) * 5 + x0 + i];
                sum += v;
                sum2 += v * v;
            }
        mean[q] = sum / 9.0;
        spread[q] = dot(max(sum2 / 9.0 - mean[q] * mean[q], vec3(0.0)), vec3(1.0));
        least = min(least, spread[q]);
    }
    // Soft weights against the least varied corner, which always counts fully: a corner that
    // varies a hundredth of the range more counts about a tenth as much at the middle setting, and
    // far less at crisp. Measured against the least, a busy patch never runs out of weight.
    vec3 paint = vec3(0.0);
    float weights = 0.0;
    for (int q = 0; q < 4; ++q) {
        float w = pow((1.0 + 300.0 * least) / (1.0 + 300.0 * spread[q]), sharp);
        paint += mean[q] * w;
        weights += w;
    }
    paint /= weights;
    vec3 lab = linearToLab(paint * paint);
    lab.yz *= 1.0 + 0.5 * uKnob.z;
    // The canvas: a plain weave fixed to the screen, threads about five 1080-line pixels apart, each
    // thread a little lighter or darker than its neighbours, passing over and under in turn.
    if (uKnob.w > 0.0) {
        // On a picture under about 650 lines the threads are held 3 real pixels apart, so the weave
        // stays a weave; at 1080 lines nothing changes.
        vec2 t = gl_FragCoord.xy / (5.0 * max(uPixelScale, 0.6));
        ivec2 thread = ivec2(floor(t));
        vec2 inside = fract(t) - 0.5;
        bool warpOnTop = ((thread.x + thread.y) & 1) == 0;
        float shade = warpOnTop ? cellRandom(ivec2(thread.x, 0), 7u) : cellRandom(ivec2(0, thread.y), 9u);
        float bulge = 1.0 - 4.0 * (warpOnTop ? inside.x * inside.x : inside.y * inside.y);
        float weave = (0.55 + 0.45 * shade) * bulge - 0.45;
        lab.x *= 1.0 + kGouacheCanvasDepth * uKnob.w * weave * 2.0;
    }
    // Light past white stays under what the patch already holds (the guard checks' 8).
    vec3 full = min(labToLinear(lab), vec3(max(7.5, maxChannel(paint * paint))));
    return fadeIn(base, full, uAmount);
}
