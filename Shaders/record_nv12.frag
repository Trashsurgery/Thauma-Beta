#version 330 core
// Recording: turns the output picture into the video encoder's NV12 layout in one red-only
// picture, read back top row first: the brightness of every pixel (rows 0..H-1), then the two
// colour differences side by side at half size (rows H..H*3/2-1), blue difference first.
// The picture is drawn here with NV12 row 0 at the bottom, because a read-back starts there.
// BT.709 colour maths in video range (16..235, colours 16..240), as players expect for HD video.
in vec2 vUV;
out vec4 fragColor;

uniform sampler2D uPicture;  // the output picture, as on a screen
uniform ivec2 uSize;         // its width and height

const vec3 kY = vec3(0.2126, 0.7152, 0.0722);

// Use the base image explicitly. Adjacent U and V fragments can have
// identical coordinates, so implicit texture derivatives are unreliable.
vec3 at(vec2 uv) { return clamp(textureLod(uPicture, uv, 0.0).rgb, 0.0, 1.0); }

vec3 sampleBlock(vec2 uv, vec2 span) {
    vec2 d = span * 0.25;
    return 0.25 * (at(uv - d) + at(uv + d) +
                   at(uv + vec2(d.x, -d.y)) + at(uv + vec2(-d.x, d.y)));
}

void main() {
    int row = int(gl_FragCoord.y);  // read back from the bottom up: the bottom row is the first in memory
    int x = int(gl_FragCoord.x);
    ivec2 src = textureSize(uPicture, 0);
    vec2 pixel = 1.0 / vec2(uSize);
    bool nativeSize = all(equal(src, uSize));
    float v;
    if (row < uSize.y) {
        // The picture's row `row` from the top is its texture row uSize.y-1-row from the bottom.
        ivec2 pos = ivec2(x, uSize.y - 1 - row);
        vec2 uv = (vec2(pos) + 0.5) * pixel;
        vec3 rgb;
        if (nativeSize) rgb = clamp(texelFetch(uPicture, pos, 0).rgb, 0.0, 1.0);
        else if (all(greaterThanEqual(src, 2 * uSize))) rgb = sampleBlock(uv, pixel);
        else rgb = at(uv);
        v = (16.0 + 219.0 * dot(kY, rgb)) / 255.0;
    } else {
        int cy = row - uSize.y;   // colour row, 0..H/2-1
        int cx = x / 2;           // colour column
        // Average four luma positions for NV12 chroma, including on downscales.
        vec2 uv = vec2(2.0 * float(cx) + 1.0, float(uSize.y) - 2.0 * float(cy) - 1.0) / vec2(uSize);
        vec3 c = sampleBlock(uv, 2.0 * pixel);
        float y = dot(kY, c);
        float cb = (c.b - y) / 1.8556;
        float cr = (c.r - y) / 1.5748;
        v = (128.0 + 224.0 * ((x & 1) == 0 ? cb : cr)) / 255.0;
    }
    fragColor = vec4(v, 0.0, 0.0, 1.0);
}
