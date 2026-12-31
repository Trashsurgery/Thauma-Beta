/*{
	"DESCRIPTION": "Time-corrected motion-vector feedback tunnel; calibrated at 120 FPS",
	"CREDIT": "by daito / Codex; time correction for Thauma",
	"ISFVSN": "2",
	"CATEGORIES": [
		"Glitch",
		"Distortion Effect"
	],
	"INPUTS": [
		{
			"NAME": "inputImage",
			"TYPE": "image"
		},
		{
			"NAME": "tunnelAmount",
			"LABEL": "Tunnel Amount",
			"TYPE": "float",
			"MIN": 0.0,
			"MAX": 1.0,
			"DEFAULT": 0.35
		},
		{
			"NAME": "flowAmount",
			"LABEL": "Flow Amount",
			"TYPE": "float",
			"MIN": 0.0,
			"MAX": 2.0,
			"DEFAULT": 0.75
		},
		{
			"NAME": "feedback",
			"LABEL": "Feedback",
			"TYPE": "float",
			"MIN": 0.0,
			"MAX": 1.0,
			"DEFAULT": 0.93
		},
		{
			"NAME": "freshMix",
			"LABEL": "Fresh Mix",
			"TYPE": "float",
			"MIN": 0.0,
			"MAX": 1.0,
			"DEFAULT": 0.12
		},
		{
			"NAME": "rotate",
			"LABEL": "Rotate",
			"TYPE": "float",
			"MIN": -1.0,
			"MAX": 1.0,
			"DEFAULT": 0.18
		},
		{
			"NAME": "flowGain",
			"LABEL": "Flow Gain",
			"TYPE": "float",
			"MIN": 0.0,
			"MAX": 20.0,
			"DEFAULT": 6.0
		},
		{
			"NAME": "resetNow",
			"LABEL": "Reset",
			"TYPE": "event"
		}
	],
	"PASSES": [
		{
			"TARGET": "flowBuffer",
			"PERSISTENT": true,
			"FLOAT": true
		},
		{
			"TARGET": "lastFrameBuffer",
			"PERSISTENT": true
		},
		{
			"TARGET": "feedbackBuffer",
			"PERSISTENT": true
		},
		{
		
		}
	]
}*/
// From daitomanabe isf-shaders-for-vj (https://github.com/daitomanabe/isf-shaders-for-vj), MIT, Copyright (c) 2026 Daito Manabe.

// Separate variant: original files and looks remain unchanged.
// TIMEDELTA is Thauma's speed/pace-scaled shader time, not wall time.
// One reference step = 1/120 s. Exponential retention/zoom preserve rates.
// Flow is stored as displacement per reference step, not per display frame.
// Cap advancement at 100 ms after a stall to avoid a violent catch-up warp.
// This is time compensation, not identical fixed-step feedback resampling.
const float referenceFPS = 120.0;

const vec3 lumaCoeffs = vec3(0.2126, 0.7152, 0.0722);

float luma(vec4 color)
{
	return dot(color.rgb, lumaCoeffs);
}

vec2 encodeFlow(vec2 flow)
{
	return clamp(flow, -0.5, 0.5) + vec2(0.5);
}

vec2 decodeFlow(vec4 pixel)
{
	return pixel.rg - vec2(0.5);
}

void main()
{
	vec2 uv = isf_FragNormCoord.xy;
	bool doReset = ((FRAMEINDEX <= 1) || resetNow);
	vec4 inputPixel = IMG_THIS_NORM_PIXEL(inputImage);
    float elapsedSteps = max(TIMEDELTA, 0.0) * referenceFPS;
    float steps = min(elapsedSteps, 12.0);
	
	if (PASSINDEX == 0)	{
		if (doReset)	{
			gl_FragColor = vec4(0.5, 0.5, 0.0, 1.0);
		}
		else if (steps <= 0.0) {
            gl_FragColor = IMG_THIS_NORM_PIXEL(flowBuffer);
        }
        else {
            vec2 r = vec2(2.0) / RENDERSIZE.xy;
			float cur = luma(inputPixel);
			float prev = luma(IMG_NORM_PIXEL(lastFrameBuffer, uv));
			float gx = luma(IMG_NORM_PIXEL(inputImage, clamp(uv + vec2(r.x, 0.0), 0.0, 1.0))) - luma(IMG_NORM_PIXEL(inputImage, clamp(uv - vec2(r.x, 0.0), 0.0, 1.0)));
			float gy = luma(IMG_NORM_PIXEL(inputImage, clamp(uv + vec2(0.0, r.y), 0.0, 1.0))) - luma(IMG_NORM_PIXEL(inputImage, clamp(uv - vec2(0.0, r.y), 0.0, 1.0)));
			float dt = (prev - cur) / max(elapsedSteps, 0.000001);
			vec2 flow = vec2(gx, gy) * dt * flowGain / (gx * gx + gy * gy + 0.08);
			float mag = clamp(abs(dt) * flowGain + length(flow), 0.0, 1.0);
			vec4 oldFlow = IMG_THIS_NORM_PIXEL(flowBuffer);
			flow = mix(flow, decodeFlow(oldFlow), pow(0.9, steps));
			mag = mix(mag, oldFlow.b, pow(0.78, steps));
			gl_FragColor = vec4(encodeFlow(flow), mag, 1.0);
		}
	}
	else if (PASSINDEX == 1)	{
		gl_FragColor = inputPixel;
	}
	else if (PASSINDEX == 2)	{
		if (doReset)	{
			gl_FragColor = inputPixel;
		}
		else if (steps <= 0.0) {
            gl_FragColor = IMG_THIS_NORM_PIXEL(feedbackBuffer);
        }
        else {
            vec4 flowPixel = IMG_THIS_NORM_PIXEL(flowBuffer);
			vec2 flow = decodeFlow(flowPixel);
			float mag = flowPixel.b;
			vec2 p = uv - vec2(0.5);
			float a = (rotate * 0.035 + mag * rotate * 0.08) * steps;
			mat2 rot = mat2(cos(a), -sin(a), sin(a), cos(a));
			vec2 tunnelUV = vec2(0.5) + rot * p * pow(max(1.0 - tunnelAmount * 0.035, 0.000001), steps) - flow * flowAmount * steps;
			tunnelUV = clamp(tunnelUV, 0.0, 1.0);
			vec4 fb = IMG_NORM_PIXEL(feedbackBuffer, tunnelUV);
			// The original two mixes have one combined history weight.
            float keep = clamp(feedback * (1.0 - freshMix * smoothstep(0.0, 0.5, mag)), 0.0, 1.0);
            vec4 result = mix(inputPixel, fb, pow(keep, steps));
			result.a = inputPixel.a;
			gl_FragColor = result;
		}
	}
	else	{
		gl_FragColor = IMG_THIS_NORM_PIXEL(feedbackBuffer);
	}
}
