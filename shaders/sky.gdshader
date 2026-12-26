shader_type sky;
// Gradient sky with a sun and drifting cloud. The clouds do not animate, so the sky only needs lighting up once.

uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform vec3 top : source_color = vec3(0.30, 0.47, 0.68);
uniform vec3 horizon : source_color = vec3(0.79, 0.80, 0.76);
uniform vec3 below : source_color = vec3(0.35, 0.33, 0.27);
uniform float cloud = 0.45; // how much of the sky is covered
uniform float night = 0.0;
uniform float seed_offset = 0.0;

// Whole-number arithmetic: the usual fract() trick runs out of digits far from the middle of the map and draws stripes.
float hash(vec2 p) {
	uvec2 q = uvec2(ivec2(floor(p + 0.5)));
	uint h = q.x * 1597334677u ^ q.y * 3812015801u;
	h = (h ^ (h >> 15u)) * 2246822519u;
	h = h ^ (h >> 13u);
	return float(h & 16777215u) / 16777215.0;
}

// Random values at whole numbers, blended between. They sit in a small texture (view/grain.gd), so this is one lookup.
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return textureLod(noise_map, (i + f + 0.5) / 256.0, 0.0).r;
}

float billow(vec2 p) {
	return noise(p) * 0.52 + noise(p * 2.1 + 4.0) * 0.26 + noise(p * 4.3 + 9.0) * 0.14 + noise(p * 8.9 + 2.0) * 0.08;
}

void sky() {
	float h = EYEDIR.y;
	vec3 c = mix(horizon, top, pow(clamp(h, 0.0, 1.0), 0.52));
	vec3 sun = LIGHT0_ENABLED ? LIGHT0_DIRECTION : vec3(0.4, 0.7, 0.5);
	float to_sun = max(dot(EYEDIR, sun), 0.0);
	vec3 sunlight = LIGHT0_ENABLED ? LIGHT0_COLOR : vec3(1.0);
	c += sunlight * (0.10 * pow(to_sun, 6.0) + 0.22 * pow(to_sun, 90.0)) * step(0.0, h);
	if (night > 0.5 && h > 0.0) {
		// One star at most in each cell of a grid wrapped round the sky.
		vec2 grid = vec2(atan(EYEDIR.z, EYEDIR.x) * 60.0, h * 110.0);
		vec2 cell = floor(grid);
		vec2 spot = vec2(hash(cell), hash(cell + 71.0)) * 0.7 + 0.15;
		float star = (1.0 - smoothstep(0.02, 0.09, length(fract(grid) - spot))) * step(0.91, hash(cell + 19.0));
		c += vec3(0.75, 0.82, 1.0) * star * smoothstep(0.02, 0.25, h) * 0.8;
	}
	if (h > 0.015) {
		vec2 p = EYEDIR.xz / (h + 0.14) * 1.25 + seed_offset;
		float body = billow(p);
		float edge = 1.0 - cloud;
		float amount = smoothstep(edge, edge + 0.24, body) * smoothstep(0.015, 0.16, h);
		// Sample a little towards the sun: thicker cloud that way means this part is in shade.
		float shade = clamp((billow(p + sun.xz * 0.16) - body) * 2.6 + 0.35, 0.0, 1.0);
		vec3 lit = mix(mix(vec3(1.0), horizon, 0.25 + 0.65 * smoothstep(0.7, 0.92, cloud)), horizon * 1.25, night) * (0.94 + 0.30 * pow(to_sun, 5.0));
		vec3 dark = mix(top, horizon, 0.62) * 0.80;
		c = mix(c, mix(lit, dark, shade), amount * 0.92);
	}
	c += sunlight * mix(7.0, 1.6, night) * smoothstep(mix(0.99955, 0.99925, night), mix(0.99975, 0.99935, night), to_sun) * step(0.0, h);
	if (h < 0.0) {
		c = mix(horizon, below, smoothstep(0.0, -0.25, h));
	}
	COLOR = c;
}
