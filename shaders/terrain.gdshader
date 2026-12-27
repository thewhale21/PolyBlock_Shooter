shader_type spatial;
// The ground: grass, dry grass, bare earth, rock and beach, blended by slope, height and a map of roads and worn areas.

uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform sampler2D ground_map : filter_linear, hint_default_black; // R roads and bare earth, G trampled or shaded
uniform float map_size = 480.0;
uniform float water_level = -1000.0;
uniform vec3 grass : source_color = vec3(0.36, 0.45, 0.22);
uniform vec3 dry : source_color = vec3(0.52, 0.50, 0.29);
uniform vec3 dirt : source_color = vec3(0.46, 0.38, 0.27);
uniform vec3 rock : source_color = vec3(0.43, 0.42, 0.40);
uniform vec3 beach : source_color = vec3(0.70, 0.64, 0.48);
uniform float detail = 1.0; // 0 on the lowest settings: no relief, no litter
uniform float ripples = 0.0; // wind-blown sand or snow

varying vec3 at;
varying vec3 up;

// Random values at whole numbers, blended between. They sit in a small texture (view/grain.gd), so this is one lookup.
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return texture(noise_map, (i + f + 0.5) / 256.0).r;
}

// Tilts a surface by a height worked out per pixel, so bricks, ruts and grit catch the light. No extra textures.
vec3 dented(vec3 n, vec3 sx, vec3 sy, vec2 rise) {
	vec3 a = cross(sy, n);
	vec3 b = cross(n, sx);
	float det = dot(sx, a);
	vec3 slope = sign(det) * (rise.x * a + rise.y * b);
	// Never steeper than about 35 degrees, or sharp edges turn into black specks.
	slope *= min(1.0, 0.7 * abs(det) / max(length(slope), 1e-9));
	return normalize(abs(det) * n - slope);
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up = NORMAL;
}

void fragment() {
	vec2 p = at.xz;
	float far = length(CAMERA_POSITION_WORLD - at);
	float close = clamp(1.0 - far / 70.0, 0.0, 1.0);
	float broad = noise(p * 0.021) * 0.6 + noise(p * 0.057 + 9.0) * 0.4;
	float middle = noise(p * 0.31 + 3.0);
	float fine = noise(p * 1.9) * 0.6 + noise(p * 4.7) * 0.4;
	// Three turned layers, so no grid shows through when you look at your feet.
	vec2 q = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80)) * p;
	vec2 w = mat2(vec2(0.45, -0.89), vec2(0.89, 0.45)) * p;
	float near_by = clamp(1.0 - far / 18.0, 0.0, 1.0);
	float grit = noise(q * 7.3) * 0.45 + noise(w * 17.0) * 0.33 + mix(0.5, noise(q * 43.0), near_by) * 0.22;

	vec2 wear = texture(ground_map, p / map_size + 0.5).rg;
	float slope = 1.0 - normalize(up).y;

	vec3 c = mix(grass, dry, smoothstep(0.30, 0.72, broad + (middle - 0.5) * 0.35));
	c *= 0.80 + 0.26 * middle + 0.18 * fine;
	c = mix(c, c * (0.70 + 0.60 * grit), close);
	c = mix(c, c * vec3(0.62, 0.60, 0.52), wear.g * (0.45 + 0.55 * middle));

	float stony = smoothstep(0.075, 0.17, slope + (fine - 0.5) * 0.07);
	// Scrub clings to all but the steepest rock.
	stony *= 1.0 - 0.62 * smoothstep(0.42, 0.62, noise(p * 0.083 + 21.0) * 0.6 + middle * 0.4) * (1.0 - smoothstep(0.22, 0.42, slope));
	vec3 stone = rock * (0.66 + 0.30 * noise(vec2(p.x + p.y, at.y * 2.2) * 0.9) + 0.30 * fine);
	c = mix(c, stone, stony);

	// Noise breaks up the edge of the road, and leaves a hint of a verge down the middle.
	float road = smoothstep(0.34, 0.62, wear.r + (fine - 0.5) * 0.34);
	vec3 earth = dirt * (0.74 + 0.26 * middle + 0.22 * fine);
	earth = mix(earth, earth * (0.70 + 0.60 * grit), close);
	c = mix(c, earth, road);

	if (detail > 0.5) {
		// Tufts and clods in the grass, stones and wheel ruts in the earth, both only close by.
		float blades = noise(q * vec2(9.0, 3.1)) * noise(w * vec2(3.7, 11.0));
		c = mix(c, c * (0.72 + 1.05 * blades), close * (1.0 - road) * (1.0 - stony));
		float stones = smoothstep(0.86, 0.92, noise(w * 13.0 + 40.0)) * smoothstep(0.35, 0.7, noise(q * 0.9)) * close;
		c = mix(c, mix(dirt, rock, 0.6) * (0.75 + 0.5 * grit), stones * max(road, stony) * 0.6);
		// Damp hollows in the roads.
		float damp = smoothstep(0.58, 0.80, noise(p * 0.23 + 60.0)) * road * (1.0 - ripples);
		c *= 1.0 - 0.38 * damp;
		float high = grit * mix(0.030, 0.050, road) + fine * 0.05 * (0.3 + road) + middle * 0.10 * stony;
		high *= close * (1.0 - damp * 0.7);
		NORMAL = dented(NORMAL, dFdx(VERTEX), dFdy(VERTEX), vec2(dFdx(high), dFdy(high)));
	}
	if (water_level > -900.0) {
		float height = at.y - water_level;
		float sand = 1.0 - smoothstep(0.5, 2.0, height + (middle - 0.5) * 1.1);
		c = mix(c, beach * (0.82 + 0.20 * fine + 0.10 * grit), sand);
		c *= mix(0.55, 1.0, smoothstep(-0.05, 0.55, height + (fine - 0.5) * 0.25));
	}
	if (ripples > 0.0) {
		float wave = sin((p.x * 0.75 + p.y * 0.45 + noise(p * 0.12) * 9.0) * 3.4);
		c *= 1.0 + 0.055 * wave * ripples * (1.0 - road) * (1.0 - stony) * clamp(1.0 - far / 120.0, 0.0, 1.0);
	}
	ALBEDO = mix(vec3(dot(c, vec3(0.3, 0.59, 0.11))), c, 0.86) * 0.80;
	ROUGHNESS = 0.96;
	SPECULAR = 0.18;
}
