// Shader: a picture-only ISF shader from the shape-shaders folder, drawn as a shape like any
// other. The engine runs the file into a picture of the screen's size first (its two knobs move
// the file's first two number inputs there); this reads that picture as Reel reads a video: its
// brightness is the picture's OkLab lightness, its OkLab colour goes to the shape's colour
// picture, where the mixer shows as much of the shader's own colour as "own colour" asks.
// Frequency 4 shows the picture once across the screen; beyond it, its mirror images repeat, so
// higher frequencies tile it without seams. Travel pans the picture sideways. Every part of the
// picture counts as solid: generators' alpha is not reliable enough to cut by.
uniform sampler2D uShaderPic;  // what the file drew this frame, screen values, upright
uniform int uShaderOn;          // 0 = no file loaded: the shape is dark

float shapeShader(vec2 q, vec2 k, float travel, float clock, float aa) {
    gReelLab = vec3(0.0);
    gReelAlpha = 1.0;
    if (uShaderOn == 0) return 0.0;
    vec2 uv = q / vec2(uReelScreenAspect, 1.0) + 0.5;
    uv.x += travel;
    uv = 1.0 - abs(1.0 - mod(uv, 2.0));
    vec3 lab = reelOklab(reelLinear(texture(uShaderPic, uv).rgb));
    gReelLab = lab;
    return clamp(lab.x, 0.0, 1.0);
}
