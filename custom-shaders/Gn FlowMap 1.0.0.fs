/*{
    "CATEGORIES": [
        "Glitch",
        "Gnomalab",
        "Studio"
    ],
    "CREDIT": "Gnomalab",
    "DESCRIPTION": "Flow map by input source: a second picture steers how the main picture is pushed and smeared, with colour fringes and feedback.",
    "INPUTS": [
        {
            "NAME": "inputImage",
            "TYPE": "image"
        },
        {
            "LABEL": "Flow map (R=X, G=Y)",
            "NAME": "flowMapImage",
            "TYPE": "image"
        },
        {
            "DEFAULT": 40,
            "LABEL": "Master strength",
            "MAX": 100,
            "MIN": 0,
            "NAME": "pixelStrength",
            "TYPE": "float"
        },
        {
            "DEFAULT": 0.96,
            "LABEL": "Persistence",
            "MAX": 0.98,
            "MIN": 0,
            "NAME": "feedback",
            "TYPE": "float"
        },
        {
            "DEFAULT": 1,
            "LABEL": "Wall strength (edges)",
            "MAX": 2,
            "MIN": 0,
            "NAME": "edgeDetection",
            "TYPE": "float"
        },
        {
            "DEFAULT": 0.2,
            "LABEL": "Wall threshold",
            "MAX": 1,
            "MIN": 0,
            "NAME": "edgeThreshold",
            "TYPE": "float"
        },
        {
            "DEFAULT": 1,
            "LABEL": "Sort bias",
            "LABELS": [
                "RGB average",
                "Luma",
                "Hue",
                "Saturation",
                "Lightness",
                "Chroma I",
                "Chroma Q",
                "Alpha"
            ],
            "NAME": "sortBiasMode",
            "TYPE": "long",
            "VALUES": [
                0,
                1,
                2,
                3,
                4,
                5,
                6,
                7
            ]
        },
        {
            "DEFAULT": 10,
            "LABEL": "Chroma Shift",
            "MAX": 40,
            "MIN": 0,
            "NAME": "chromaAbr",
            "TYPE": "float"
        },
        {
            "DEFAULT": 0.8,
            "LABEL": "Fringe brightness",
            "MAX": 2,
            "MIN": 0,
            "NAME": "fringeAmount",
            "TYPE": "float"
        },
        {
            "LABEL": "Reset",
            "NAME": "clearBuffer",
            "TYPE": "event"
        }
    ],
    "ISFVSN": "2",
    "PASSES": [
        {
            "FLOAT": true,
            "PERSISTENT": true,
            "TARGET": "bufferVariable"
        }
    ],
    "VSN": "1.0.0"
}
*/

// Changed for Thauma: labels, description and comments translated to English; Persistence stops at 0.98 (at 1 the kept picture
// never refreshes). The second picture is the slot's own picture unless a player picks another.
// --- COLOUR FUNCTIONS FOR THE BIAS ---
vec3 rgb2hsv(vec3 c) {
    vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
    vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
    vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
    float d = q.x - min(q.w, q.y);
    return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + 1e-10)), d / (q.x + 1e-10), q.x);
}

float getBias(vec4 col) {
    if (sortBiasMode == 0) return (col.r + col.g + col.b) / 3.0; // RGB average
    if (sortBiasMode == 1) return dot(col.rgb, vec3(0.299, 0.587, 0.114)); // Luma
    vec3 hsv = rgb2hsv(col.rgb);
    if (sortBiasMode == 2) return hsv.x; // Hue
    if (sortBiasMode == 3) return hsv.y; // Saturation
    if (sortBiasMode == 4) return (max(col.r, max(col.g, col.b)) + min(col.r, min(col.g, col.b))) * 0.5; // Lightness
    if (sortBiasMode == 5) return dot(col.rgb, vec3(0.596, -0.274, -0.322)); // Chroma I (orange/cyan)
    if (sortBiasMode == 6) return dot(col.rgb, vec3(0.211, -0.523, 0.312)); // Chroma Q (purple/green)
    return col.a; // Alpha
}

// --- EDGE DETECTION (SOBEL) ---
float getEdges(vec2 uv) {
    vec2 off = 1.0 / RENDERSIZE;
    float tleft = dot(IMG_NORM_PIXEL(inputImage, uv + vec2(-off.x, -off.y)).rgb, vec3(0.33));
    float left = dot(IMG_NORM_PIXEL(inputImage, uv + vec2(-off.x, 0.0)).rgb, vec3(0.33));
    float bleft = dot(IMG_NORM_PIXEL(inputImage, uv + vec2(-off.x, off.y)).rgb, vec3(0.33));
    float tright = dot(IMG_NORM_PIXEL(inputImage, uv + vec2(off.x, -off.y)).rgb, vec3(0.33));
    float right = dot(IMG_NORM_PIXEL(inputImage, uv + vec2(off.x, 0.0)).rgb, vec3(0.33));
    float bright = dot(IMG_NORM_PIXEL(inputImage, uv + vec2(off.x, off.y)).rgb, vec3(0.33));
    float top = dot(IMG_NORM_PIXEL(inputImage, uv + vec2(0.0, -off.y)).rgb, vec3(0.33));
    float bottom = dot(IMG_NORM_PIXEL(inputImage, uv + vec2(0.0, off.y)).rgb, vec3(0.33));

    float h = -tleft - 2.0 * left - bleft + tright + 2.0 * right + bright;
    float v = -tleft - 2.0 * top - tright + bleft + 2.0 * bottom + bright;
    return length(vec2(h, v));
}

void main() {
    vec2 uv = isf_FragNormCoord.xy;
    vec2 res = RENDERSIZE.xy;
    
    // 1. GET THE EDGES (WALLS)
    float edges = getEdges(uv) * edgeDetection;
    
    // 2. FLOW LOGIC
    vec4 flowCol = IMG_NORM_PIXEL(flowMapImage, uv);
    vec2 dir = vec2((flowCol.r * 2.0) - 1.0, (flowCol.g * 2.0) - 1.0);
    
    // 3. PICTURE AND BIAS
    vec4 img = IMG_NORM_PIXEL(inputImage, uv);
    float bias = getBias(img); // uses the selector
    
    // 4. MOVEMENT (HELD BACK BY THE EDGES)
    float speedMult = smoothstep(edgeThreshold + 0.1, edgeThreshold, edges);
    vec2 move = (dir * pixelStrength * bias * speedMult) / res.y;

    // 5. FEEDBACK SAMPLING WITH CHROMA
    vec2 abr = (dir * chromaAbr) / res.y;
    vec2 prevUV = uv - move;

    vec4 prevFrame;
    prevFrame.r = IMG_NORM_PIXEL(bufferVariable, clamp(prevUV - abr, 0.0, 1.0)).r;
    prevFrame.g = IMG_NORM_PIXEL(bufferVariable, clamp(prevUV, 0.0, 1.0)).g;
    prevFrame.b = IMG_NORM_PIXEL(bufferVariable, clamp(prevUV + abr, 0.0, 1.0)).b;
    prevFrame.a = 1.0;

    // 6. DYNAMIC FRINGE
    float fringe = smoothstep(0.1, 0.5, edges) * fringeAmount;

    // 7. COMPOSITION AND LINE BREAKS
    vec4 sorting = mix(img, prevFrame, feedback);
    sorting.rgb += fringe * img.rgb;

    float breakLines = smoothstep(edgeThreshold, edgeThreshold + 0.2, edges);
    vec4 finalColor = mix(sorting, img, breakLines);

    if (clearBuffer) finalColor = img;

    gl_FragColor = finalColor;
}