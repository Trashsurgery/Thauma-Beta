// Brightness relief, contour bands and chromatic edge light in one surface.
vec3 runEffect(vec2 uv) {
    vec3 base=texture(uPicture,uv).rgb;
    float l=pow(max(lum(base),0.0),1.0/3.0);
    // Height on a gentler law, so the middle of the knob is the middle of the tilt (it did almost all
    // its work in the first few percent; chromaridge-4, 12 Nov 2026): the gain rises by halves, as
    // the eye reads a tilt, to the old 8 at three quarters, then on as before.
    float reach=extendedReach(uKnob.x,3.0);
    float height=8.0*reach*exp2(4.0*(min(reach,1.0)-1.0));
    // The slope over a fixed distance, 1.5 pixels of a 1080-line picture each way, in lightness a
    // picture height: the relief and the lines are then the same share of the screen at every size
    // (they were measured to the next pixel, so twice and four times as thick on smaller pictures;
    // chromaridge-3, his "merge chromaridge sizes", 12 Nov 2026).
    vec2 px=1.5*uPixelScale/vec2(textureSize(uPicture,0));
    float lr=pow(max(lum(texture(uPicture,uv+vec2(px.x,0.0)).rgb),0.0),1.0/3.0);
    float ll=pow(max(lum(texture(uPicture,uv-vec2(px.x,0.0)).rgb),0.0),1.0/3.0);
    float lu=pow(max(lum(texture(uPicture,uv+vec2(0.0,px.y)).rgb),0.0),1.0/3.0);
    float ld=pow(max(lum(texture(uPicture,uv-vec2(0.0,px.y)).rgb),0.0),1.0/3.0);
    vec2 slope=vec2(lr-ll,lu-ld)*(1080.0/3.0);
    vec3 n=normalize(vec3(-slope*height,1.0));
    float angle=kTurn*uPhase;
    vec3 light=normalize(vec3(cos(angle),sin(angle),0.75));
    float lit=0.35+0.65*max(dot(n,light),0.0)/light.z;
    float bands=mix(3.0,32.0,extendedReach(uKnob.y,2.1));
    // Knob 6 Line Crawl (effect upgrades train H, 13 Nov 2026): the contour lines move. Still in the
    // middle; to either side they crawl up or down the brightness with the clock (three bands a
    // turn at the ends), set off by half a band so the ends differ from the middle even with the
    // clock at rest.
    float crawl=(uKnob2.x-0.5)*(1.0+6.0*uPhase);
    float f=abs(fract(l*bands+crawl)-0.5);
    // The lines' soft edge: 1.5 pixels of a 1080-line picture, never under one pixel of this one.
    float aa=max(length(slope)*bands/1080.0*max(1.5,1.0/uPixelScale),0.003);
    float ridge=1.0-smoothstep(mix(0.12,0.015,uDetail),mix(0.12,0.015,uDetail)+aa,f);
    // The colours drift out and back over a tenth of the wheel (not one way and snapping back each
    // turn of the clock).
    vec3 neon=0.5+0.5*cos(kTurn*(vec3(0.0,0.33,0.67)+l+0.05*sin(kTurn*uPhase)));
    // The neon by how steep the place really is, on a soft cap, and none on black: faint noise in a
    // black picture lit every pixel at the full cap (chromaridge-2, 12 Nov 2026).
    float steep=length(slope);
    float glow=steep/(steep+40.0)*smoothstep(0.0,0.02,lum(base));
    vec3 c=base*lit+neon*ridge*uKnob.z*glow*0.65;
    return fadeIn(base,max(c,vec3(0.0)),uAmount);
}
