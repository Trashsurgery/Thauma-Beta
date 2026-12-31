/*{
	"DESCRIPTION": "Glitches regions whose running temporal variance is high",
	"CREDIT": "by daito / Codex",
	"ISFVSN": "2",
	"CATEGORIES": [
		"Glitch",
		"Utility"
	],
	"INPUTS": [
		{
			"NAME": "inputImage",
			"TYPE": "image"
		},
		{
			"NAME": "memory",
			"LABEL": "Memory",
			"TYPE": "float",
			"MIN": 0.0,
			"MAX": 1.0,
			"DEFAULT": 0.94
		},
		{
			"NAME": "varianceGain",
			"LABEL": "Variance Gain",
			"TYPE": "float",
			"MIN": 0.0,
			"MAX": 10.0,
			"DEFAULT": 6.0
		},
		{
			"NAME": "threshold",
			"LABEL": "Threshold",
			"TYPE": "float",
			"MIN": 0.0,
			"MAX": 1.0,
			"DEFAULT": 0.1
		},
		{
			"NAME": "pixelSize",
			"LABEL": "Pixel Size",
			"TYPE": "float",
			"MIN": 1.0,
			"MAX": 24.0,
			"DEFAULT": 18.0
		},
		{
			"NAME": "posterize",
			"LABEL": "Posterize",
			"TYPE": "float",
			"MIN": 0.0,
			"MAX": 1.0,
			"DEFAULT": 0.45
		},
		{
			"NAME": "strobe",
			"LABEL": "Strobe",
			"TYPE": "float",
			"MIN": 0.0,
			"MAX": 0.3,
			"DEFAULT": 0.0
		},
		{
			"NAME": "resetNow",
			"LABEL": "Reset",
			"TYPE": "event"
		},
		{
			"NAME": "showVariance",
			"LABEL": "Show Variance",
			"TYPE": "bool",
			"DEFAULT": false
		}
	],
	"PASSES": [
		{
			"TARGET": "meanBuffer",
			"PERSISTENT": true,
			"FLOAT": true
		},
		{
			"TARGET": "varianceBuffer",
			"PERSISTENT": true,
			"FLOAT": true
		},
		{
			"TARGET": "glitchBuffer",
			"PERSISTENT": true
		},
		{
		
		}
	]
}*/
// changed for Thauma: blink slowed, off by default (Strobe starts at 0 and stops at 0.3; the blink clock was 20 steps a second); Threshold starts at 0.1 (was 0.18) and Pixel Size stops at 24 (was 80), Variance Gain starts at 6 (was 4); the block slip also moves 2 steps a second, not every frame; the variable "active" is renamed (a reserved word)

float rand(vec2 co)
{
	return fract(sin(dot(co.xy, vec2(12.9898, 78.233))) * 43758.5453);
}

void main()
{
	vec2 uv = isf_FragNormCoord.xy;
	bool doReset = ((FRAMEINDEX <= 1) || resetNow);
	vec4 inputPixel = IMG_THIS_NORM_PIXEL(inputImage);
	
	if (PASSINDEX == 0)	{
		if (doReset)	{
			gl_FragColor = inputPixel;
		}
		else	{
			gl_FragColor = mix(inputPixel, IMG_THIS_NORM_PIXEL(meanBuffer), memory);
		}
	}
	else if (PASSINDEX == 1)	{
		if (doReset)	{
			gl_FragColor = vec4(0.0, 0.0, 0.0, 1.0);
		}
		else	{
			vec4 meanPixel = IMG_THIS_NORM_PIXEL(meanBuffer);
			float diff = length(inputPixel.rgb - meanPixel.rgb) * varianceGain;
			float oldVar = IMG_THIS_NORM_PIXEL(varianceBuffer).r;
			float variance = mix(diff, oldVar, memory);
			gl_FragColor = vec4(variance, variance, variance, 1.0);
		}
	}
	else if (PASSINDEX == 2)	{
		if (doReset)	{
			gl_FragColor = inputPixel;
		}
		else	{
			float variance = IMG_THIS_NORM_PIXEL(varianceBuffer).r;
			float varActive = smoothstep(threshold, threshold + 0.3, variance);
			vec2 cell = max(vec2(pixelSize) / RENDERSIZE.xy, vec2(1.0) / RENDERSIZE.xy);
			vec2 cellId = floor(uv / cell);
			vec2 cellUV = (cellId + vec2(0.5)) * cell;
			// changed for Thauma: the block slip moves 2 steps a second with a soft glide between them (it was new every frame)
			float slipClock = TIME * 2.0;
			float slipFade = smoothstep(0.0, 1.0, fract(slipClock));
			vec2 slipNow = vec2(rand(cellId + vec2(floor(slipClock), 1.0)), rand(cellId + vec2(3.0, floor(slipClock)))) - vec2(0.5);
			vec2 slipNext = vec2(rand(cellId + vec2(floor(slipClock) + 1.0, 1.0)), rand(cellId + vec2(3.0, floor(slipClock) + 1.0))) - vec2(0.5);
			vec2 slip = mix(slipNow, slipNext, slipFade) * cell * varActive * 2.0;
			vec4 pix = IMG_NORM_PIXEL(inputImage, clamp(cellUV + slip, 0.0, 1.0));
			float levels = mix(256.0, 8.0, posterize * varActive);
			pix.rgb = floor(pix.rgb * levels) / levels;
			// changed for Thauma: blink slowed from 20 to 2 steps a second, with a soft fade between steps
			float blinkClock = TIME * 2.0;
			float blinkNow = step(0.35, rand(vec2(cellId.y, floor(blinkClock))));
			float blinkNext = step(0.35, rand(vec2(cellId.y, floor(blinkClock) + 1.0)));
			float blink = mix(1.0, mix(blinkNow, blinkNext, smoothstep(0.0, 1.0, fract(blinkClock))), strobe * varActive);
			pix.rgb *= blink;
			gl_FragColor = mix(inputPixel, pix, varActive);
		}
	}
	else	{
		if (showVariance)	{
			gl_FragColor = IMG_THIS_NORM_PIXEL(varianceBuffer);
		}
		else	{
			gl_FragColor = IMG_THIS_NORM_PIXEL(glitchBuffer);
		}
	}
}
