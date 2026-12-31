/*{
    "CATEGORIES": [
        "Transition",
        "Thauma Grime"
    ],
    "CREDIT": "Written for Thauma (MIT, see LICENSE)",
    "DESCRIPTION": "Sewer Vortex: An off-centre drain twists the old image into a dirty spiral throat; the new look pushes out through the suction with an ink-black rim.",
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

    vec2 q=metric(uv)-vec2(-0.17,-0.10);
    float radius=length(q), angle=atan(q.y,q.x);
    float spiral=0.5+0.5*sin(angle*3.0+radius*24.0+grit(q*13.0)*3.0);
    float field=clamp(radius*0.92+0.16*spiral+0.10*grit(q*27.0),0.045,0.96);
    float m=front(field,p,0.095), rim=4.0*m*(1.0-m);
    float turn=e*(1.1+1.4*rim)*exp(-radius*1.5);
    float c=cos(turn),s=sin(turn);
    vec2 pulled=mat2(c,-s,s,c)*q*(1.0+0.85*e);
    vec2 a=(pulled+vec2(-0.17,-0.10))/vec2(RENDERSIZE.x/max(RENDERSIZE.y,1.0),1.0)+0.5;
    // Mirrored continuation keeps the drain organic when rotation reaches an
    // image edge, rather than exposing a rotating rectangular black cutout.
    a=1.0-abs(mod(a,2.0)-1.0);
    vec2 b=uv+q*0.055*e*rim;
    return dirtyMix(a,b,m,e*(0.18+0.64*rim+0.10*spiral),vec3(0.055,0.11,0.08));
}
void main() {
    vec2 uv = isf_FragNormCoord;
    float p = clamp(progress, 0.0, 1.0);
    if (p <= 0.0) gl_FragColor = IMG_NORM_PIXEL(startImage, uv);
    else if (p >= 1.0) gl_FragColor = IMG_NORM_PIXEL(endImage, uv);
    else gl_FragColor = transition(uv, p);
}

