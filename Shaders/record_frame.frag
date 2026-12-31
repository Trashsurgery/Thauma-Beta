#version 330 core
// Recording: the output picture put into a frame of another shape (Instagram's tall, portrait
// and square frames), before it is turned into NV12.
//   0 fit with blur: the whole picture in the middle, over a blurred, darker copy filling the frame
//   1 crop: the frame filled, the picture's sides (or top and bottom) cut; uSlide picks the part kept
//   2 rotate: the picture turned a quarter clockwise, then the frame filled as crop does
//   3 the backdrop for 0: the picture filling a small frame, each pixel the average of many
in vec2 vUV;
out vec4 fragColor;

uniform sampler2D uPicture;  // the output picture, as on a screen
uniform sampler2D uBack;     // the backdrop (mode 0 reads it)
uniform int uMode;
uniform vec2 uSrc;       // the picture's size in pixels
uniform vec2 uDst;       // the frame's size in pixels
uniform vec2 uBackSize;  // the backdrop's size in pixels
uniform float uSlide;    // 0..1

vec3 at(vec2 uv) { return clamp(texture(uPicture, uv).rgb, 0.0, 1.0); }

// Where frame position `uv` falls in a picture of size `src` that fills the frame (its spare
// width or height cut, `slide` choosing which part stays).
vec2 cover(vec2 uv, vec2 src, float slide) {
    float scale = max(uDst.x / src.x, uDst.y / src.y);
    vec2 seen = uDst / (scale * src);  // the part of the picture seen, 0..1 each way
    return (1.0 - seen) * slide + uv * seen;
}

void main() {
    vec3 c;
    if (uMode == 4) {
        float scale=min(uDst.x/uSrc.x,uDst.y/uSrc.y);
        vec2 size=uSrc*scale/uDst;
        vec2 uv=(vUV-0.5)/size+0.5;
        c=any(lessThan(uv,vec2(0.0)))||any(greaterThan(uv,vec2(1.0)))?vec3(0.0):at(uv);
    } else if (uMode == 3) {
        // 7 x 7 samples across two of the backdrop's pixels.
        vec3 sum = vec3(0.0);
        for (int j = -3; j <= 3; ++j)
            for (int i = -3; i <= 3; ++i) sum += at(cover(vUV + vec2(i, j) / (3.0 * uBackSize), uSrc, 0.5));
        c = sum / 49.0;
    } else if (uMode == 1) {
        c = at(cover(vUV, uSrc, uSlide));
    } else if (uMode == 2) {
        // Turned clockwise: the picture's left edge is the frame's top, its top the frame's right.
        vec2 r = cover(vUV, uSrc.yx, uSlide);
        c = at(vec2(1.0 - r.y, r.x));
    } else {
        float scale = min(uDst.x / uSrc.x, uDst.y / uSrc.y);
        vec2 size = uSrc * scale / uDst;  // the part of the frame the picture takes
        vec2 p = (vUV - (1.0 - size) * 0.5) / size;
        if (all(greaterThanEqual(p, vec2(0.0))) && all(lessThanEqual(p, vec2(1.0)))) {
            c = at(p);
        } else {
            // A soft tent over the backdrop's pixels (read with linear filtering), darkened so
            // the picture stands out.
            vec2 px = 1.0 / uBackSize;
            vec3 sum = vec3(0.0);
            float weight = 0.0;
            for (int j = -2; j <= 2; ++j)
                for (int i = -2; i <= 2; ++i) {
                    float w = float(3 - abs(i)) * float(3 - abs(j));
                    sum += w * texture(uBack, vUV + vec2(i, j) * px).rgb;
                    weight += w;
                }
            c = 0.55 * sum / weight;
        }
    }
    fragColor = vec4(c, 1.0);
}
