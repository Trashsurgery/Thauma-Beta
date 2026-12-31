/*{
    "CATEGORIES": [
        "Transition",
        "Thauma Horror"
    ],
    "CREDIT": "Written for Thauma (MIT, see LICENSE)",
    "DESCRIPTION": "Septic Bloom: A branching infection spreads from an off-centre lesion, wrinkling the surface into sickly, necrotic rosettes.",
    "ISFVSN": "2",
    "INPUTS": [
        {
            "NAME": "startImage",
            "TYPE": "image"
        },
        {
            "NAME": "endImage",
            "TYPE": "image"
        },
        {
            "NAME": "progress",
            "TYPE": "float",
            "MIN": 0,
            "MAX": 1,
            "DEFAULT": 0
        }
    ]
}*/

// Original Thauma transition. MIT; see LICENSE.
// No clock-driven noise: scrubbing progress is deterministic in either direction.
float gh(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}
float gn(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(gh(i), gh(i + vec2(1,0)), f.x),
               mix(gh(i + vec2(0,1)), gh(i + vec2(1,1)), f.x), f.y);
}
float grit(vec2 p) {
    return 0.57 * gn(p) + 0.29 * gn(p * 2.03 + 7.1) + 0.14 * gn(p * 4.11 + 19.7);
}
vec2 metric(vec2 uv) {
    return (uv - 0.5) * vec2(RENDERSIZE.x / max(RENDERSIZE.y, 1.0), 1.0);
}
float pulse(float p) { return 16.0 * p * p * (1.0-p) * (1.0-p); }
float front(float field, float p, float width) {
    return smoothstep(field - width, field + width, p * (1.0 + 2.0*width) - width);
}
float luma(vec3 c) { return dot(c, vec3(0.299, 0.587, 0.114)); }
vec4 oldAt(vec2 uv) {
    vec2 edge = min(uv, 1.0-uv);
    float inside = step(0.0, min(edge.x, edge.y));
    return IMG_NORM_PIXEL(startImage, clamp(uv, 0.0, 1.0)) * inside;
}
vec4 newAt(vec2 uv) {
    vec2 edge = min(uv, 1.0-uv);
    float inside = step(0.0, min(edge.x, edge.y));
    return IMG_NORM_PIXEL(endImage, clamp(uv, 0.0, 1.0)) * inside;
}
// Convex image mix, then multiplication by a pigment in [0,1]. Never additive,
// screen, channel-wise maximum, exposure lift or an invented white edge.
vec4 dirtyMix(vec2 a, vec2 b, float reveal, float dirt, vec3 pigment) {
    vec3 c = mix(oldAt(a).rgb, newAt(b).rgb, clamp(reveal, 0.0, 1.0));
    c *= mix(vec3(1.0), clamp(pigment, 0.0, 1.0), clamp(dirt, 0.0, 0.94));
    return vec4(c, 1.0);
}

vec4 transition(vec2 uv, float p) {
    float e = pulse(p);

    vec2 q=metric(uv)-vec2(-0.27,0.14);
    float r=length(q), angle=atan(q.y,q.x);
    float branch=sin(angle*13.0+4.0*gn(q*8.0));
    float colony=grit(q*17.0);
    float field=clamp(0.04+r*0.87+0.13*branch+0.18*colony,0.025,0.975);
    float m=front(field,p,0.08);
    vec2 a=uv+q*e*0.12*sin(r*49.0+angle*3.0);
    vec2 b=uv-vec2(q.y,-q.x)*e*0.035;
    float rot=0.5+0.5*sin(r*111.0+branch*3.0);
    return dirtyMix(a,b,m,e*(0.44+0.24*rot+0.20*colony),vec3(0.22,0.27,0.025));
}
void main() {
    vec2 uv = isf_FragNormCoord;
    float p = clamp(progress, 0.0, 1.0);
    if (p <= 0.0) gl_FragColor = IMG_NORM_PIXEL(startImage, uv);
    else if (p >= 1.0) gl_FragColor = IMG_NORM_PIXEL(endImage, uv);
    else gl_FragColor = transition(uv, p);
}

