// Diagonal chain cuts and mechanical slip. Motion never reseeds the texture.
vec3 runEffect(vec2 uv) {
    vec3 base=texture(uPicture,uv).rgb;
    vec2 q=toPlane(uv);
    float count=mix(3.0,14.0,extendedReach(uKnob.x,2.27));
    // Angle, knob 6 (effect upgrades, train 2, 12 Nov 2026): the cuts turned up to a quarter turn
    // either way from the old diagonal at its middle.
    vec2 normal=vec2(-0.6,0.8), tangent=vec2(0.8,0.6);
    float angle=(uKnob2.x-0.5)*kHalfTurn;
    if (abs(angle)>1e-4) { normal=turn(normal,angle); tangent=turn(tangent,angle); }
    float along=dot(q,tangent), across=dot(q,normal);
    float t=kTurn*uPhase;
    float chain=sin(along*83.0-t*2.0);
    // Tooth Size, the fifth control: straight cuts at the left, the chain at its middle, big fangs
    // at the right (sawtooth-2, 12 Nov 2026).
    float line=across*count+chain*0.1*uDetail;
    // The kerf sits on the strip edge, where the strips slip apart (sawtooth-1, 12 Nov 2026).
    float seam=0.5-abs(fract(line)-0.5);
    float width=mix(0.015,0.24,extendedReach(uKnob.z,1.53));
    float kerf=1.0-smoothstep(width,width+0.035,seam);
    float strip=floor(line), side=mod(strip,2.0)*2.0-1.0;
    vec2 a=uv+normal*side*extendedReach(uKnob.y,4.0)*0.035+ tangent*sin(t+strip)*extendedReach(uKnob.y,4.0)*0.045;
    float tooth=pow(0.5+0.5*chain,mix(2.0,9.0,uDetail));
    vec3 c=fetch(uPicture,a).rgb*mix(vec3(1.0),vec3(0.16,0.035,0.02),kerf*(0.73+0.2*tooth));
    // Kerf Shows, knob 7 (effect upgrades, train 3, 12 Nov 2026): nothing at its middle. To the right
    // the kerf opens onto the picture as it was up to a second ago (the fast history), dimmed toward
    // the cut's dark, so the past shows through the cuts; to the left the kerf is a bevelled groove,
    // its one wall lit by the picture's own light and the other sunk darker, so the cut has depth.
    float kerfShows=(uKnob2.y-0.5)*2.0;
    if (kerfShows>1e-4) {
        vec3 then=pastFast(uv,kerfShows)*mix(vec3(1.0),vec3(0.5,0.25,0.2),0.5);
        c=mix(c,then,kerf*kerfShows*0.9);
    } else if (kerfShows<-1e-4) {
        float wall=sign(fract(line)-0.5);  // which side of the cut this pixel is on
        float bevel=kerf*(1.0-kerf)*4.0;   // the kerf's slopes, none at its floor or outside it
        c*=1.0+(-kerfShows)*bevel*(wall*0.9-0.3);
    }
    return fadeIn(base,c,uAmount);
}
