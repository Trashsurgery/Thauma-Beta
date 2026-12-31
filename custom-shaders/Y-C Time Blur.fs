/*
{
  "CATEGORIES" : [
    "Blur",
    "Glitch"
  ],
  "DESCRIPTION" : "This converts to YIQ and does separate feedback blur on the Y and C channels",
  "ISFVSN" : "2",
  "INPUTS" : [
    {
      "NAME" : "inputImage",
      "TYPE" : "image"
    },
    {
      "NAME" : "yFeedbackLevel",
      "TYPE" : "float",
      "MAX" : 1,
      "DEFAULT" : 0,
      "MIN" : 0
    },
    {
      "NAME" : "cFeedbackLevel",
      "TYPE" : "float",
      "MAX" : 1,
      "DEFAULT" : 0.9,
      "MIN" : 0
    }
  ],
  "PASSES" : [
    {
      "TARGET" : "lastFrame",
      "PERSISTENT" : true,
      "FLOAT" : true
    }
  ],
  "CREDIT" : "VIDVOX"
}
*/


//	inspired by (but not exactly the same thing as) y/c delay error
//	https://bavc.github.io/avaa/artifacts/yc_delay_error.html

//	Changed for Thauma: the colour conversion used a copied snippet whose source is not on Thauma's approved
//	licence list; it is replaced here by the textbook YIQ matrices (Y = 0.299 R + 0.587 G + 0.114 B,
//	I = 0.596 R - 0.274 G - 0.322 B, Q = 0.211 R - 0.523 G + 0.312 B, and the inverse).
//	Also changed: cFeedbackLevel starts at 0.9 (it was 0, which left the picture untouched).

vec3 rgb2yiq(vec3 c)	{
	return vec3(dot(c, vec3(0.299, 0.587, 0.114)), dot(c, vec3(0.596, -0.274, -0.322)), dot(c, vec3(0.211, -0.523, 0.312)));
}

vec3 yiq2rgb(vec3 c)	{
	return vec3(dot(c, vec3(1.0, 0.956, 0.621)), dot(c, vec3(1.0, -0.272, -0.647)), dot(c, vec3(1.0, -1.106, 1.703)));
}


void main()	{
	//	this is a pass-thru1
	vec4		inputPixelColor = IMG_THIS_PIXEL(inputImage);
	vec4		lastPixel = IMG_THIS_PIXEL(lastFrame);
	inputPixelColor.rgb = rgb2yiq(inputPixelColor.rgb);
	lastPixel.rgb = rgb2yiq(lastPixel.rgb);
	
	inputPixelColor.r = mix(inputPixelColor.r,lastPixel.r,yFeedbackLevel);
	inputPixelColor.gb = mix(inputPixelColor.gb,lastPixel.gb,cFeedbackLevel);
	
	inputPixelColor.rgb = yiq2rgb(inputPixelColor.rgb);
	
	gl_FragColor = inputPixelColor;
}
