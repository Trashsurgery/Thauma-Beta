/*{
    "CATEGORIES": ["Transition"],
    "CREDIT": "Written for Thauma",
    "DESCRIPTION": "Thauma example: the old picture dissolves into the new one, eased at both ends.",
    "ISFVSN": "2",
    "INPUTS": [
        {"NAME": "startImage", "TYPE": "image"},
        {"NAME": "endImage", "TYPE": "image"},
        {"NAME": "progress", "TYPE": "float", "MIN": 0.0, "MAX": 1.0, "DEFAULT": 0.0}
    ]
}*/

void main() {
    float t = smoothstep(0.0, 1.0, clamp(progress, 0.0, 1.0));
    gl_FragColor = mix(IMG_NORM_PIXEL(startImage, isf_FragNormCoord), IMG_NORM_PIXEL(endImage, isf_FragNormCoord), t);
}
