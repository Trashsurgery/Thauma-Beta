// Spyhole (door spyhole and fisheye): the picture photographed again through another lens, or
// fisheye footage pressed flat. Each pixel is a ray at an angle off the middle of the screen; a
// lens decides how far out that ray lands. The corners stay where they are, so the frame is
// always full and only the inside is pushed about. Knob A field of view (0 to 170 degrees, the
// square of the knob; nothing at 0), knob B lens (the "natural" fisheye family: an ordinary lens
// at the far left, stereographic, equidistant in the middle, equisolid, the mirror ball at the
// far right), knob C fish or defish (the same lens the other way round, which undoes a fisheye),
// knob D fringe (red and blue split at the rim). Past the frame (only when defishing) the read
// folds back in, never black. The amount fades it in. Maths after Porthole by Stoatworks Labs
// (MIT); Thauma's own shader.
#define kSpyFringe (0.07 * exp2((uDetail - 0.5) * 3.0))  // red and blue apart at the corners at full fringe, a share of the radius

// The lens: how far out (in its own units) a ray at angle `t` lands, for lens parameter k
// (tan(k t) / k above nothing, t at nothing, sin(k t) / k below). Near nothing the first terms
// of the series stand in, so there is no division by a tiny number.
float spyLens(float t, float k) {
    if (abs(k) < 0.01) return t + (k > 0.0 ? 1.0 / 3.0 : -1.0 / 6.0) * k * k * t * t * t;
    return k > 0.0 ? tan(k * t) / k : sin(k * t) / k;
}

// The angle of a ray that lands `y` out: the lens turned round.
float spyAngle(float y, float k) {
    if (abs(k) < 0.01) return y - (k > 0.0 ? 1.0 / 3.0 : -1.0 / 6.0) * k * k * y * y * y;
    return k > 0.0 ? atan(k * y) / k : asin(clamp(k * y, -1.0, 1.0)) / k;
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    // Half the field of view: the knob squared from 0.4 up, as before; below 0.4 a straight line
    // to nothing, so the bottom of the knob opens the lens visibly instead of doing nothing
    // (spyhole-1, 12 Nov 2026). Looks with the knob at 0.4 or above are unchanged.
    float fov = uKnob.x < 0.4 ? 0.4 * uKnob.x : uKnob.x * uKnob.x;
    float tMax = radians(170.0) * 0.5 * fov;
    if (tMax < 1e-4) return base;
    float k = 1.0 - 2.0 * uKnob.y;
    vec2 p = toPlane(uv);
    float corner = 0.5 * length(vec2(uAspect, 1.0));  // half the diagonal: the fixed point
    float rho = length(p) / corner;
    if (rho < 1e-5) return base;
    float rhoS;
    if (uChoice.z == 0) {
        // Fish: the screen is the fisheye's picture, the source an ordinary lens.
        float t = spyAngle(rho * spyLens(tMax, k), k);
        rhoS = tan(t) / tan(tMax);
    } else {
        // Defish: the screen is an ordinary lens's picture, the source the fisheye.
        float t = atan(rho * tan(tMax));
        rhoS = spyLens(t, k) / spyLens(tMax, k);
    }
    vec2 dir = p / (rho * corner);
    float split = kSpyFringe * uKnob.w * rho * rho;
    vec3 full = mirrored(toUV(dir * rhoS * corner));
    if (split > 0.0) {
        full.r = mirrored(toUV(dir * rhoS * (1.0 + split) * corner)).r;
        full.b = mirrored(toUV(dir * rhoS * (1.0 - split) * corner)).b;
    }
    return fadeIn(base, full, uAmount);
}
