shader_type spatial;
render_mode cull_disabled, world_vertex_coords;
// A patch of grass that follows the camera. Each tuft keeps its place in the world: as the camera moves, tufts that
// fall off one side reappear on the other. Height and bare patches come from textures, so the CPU does nothing.

uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform sampler2D height_map : filter_nearest, hint_default_black;
uniform sampler2D ground_map : filter_linear, hint_default_black;
uniform float map_size = 480.0;
uniform float patch_size = 64.0;
uniform float water_level = -1000.0;
uniform float cover = 1.0;
uniform float tall = 1.0;
uniform vec3 grass : source_color = vec3(0.36, 0.45, 0.22);
uniform vec3 dry : source_color = vec3(0.52, 0.50, 0.29);

varying vec3 tint;
varying float height_up;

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

// Same triangle split as MapData.terrain_at.
float ground(vec2 p) {
	vec2 g = clamp((p / map_size + 0.5) * float(textureSize(height_map, 0).x - 1), vec2(0.0), vec2(float(textureSize(height_map, 0).x) - 1.001));
	ivec2 i = ivec2(g);
	vec2 f = g - vec2(i);
	float b = texelFetch(height_map, i + ivec2(1, 0), 0).r;
	float c = texelFetch(height_map, i + ivec2(0, 1), 0).r;
	if (f.x + f.y <= 1.0) {
		float a = texelFetch(height_map, i, 0).r;
		return a + (b - a) * f.x + (c - a) * f.y;
	}
	float d = texelFetch(height_map, i + ivec2(1, 1), 0).r;
	return d + (c - d) * (1.0 - f.x) + (b - d) * (1.0 - f.y);
}

void vertex() {
	vec2 home = MODEL_MATRIX[3].xz;
	vec3 blade = VERTEX - MODEL_MATRIX[3].xyz;
	vec2 eye = CAMERA_POSITION_WORLD.xz;
	vec2 spot = home + patch_size * floor((eye - home) / patch_size + 0.5);
	float away = length(spot - eye);
	float own = hash(spot * 0.37);

	vec2 wear = texture(ground_map, spot / map_size + 0.5).rg;
	float y = ground(spot);
	float steep = abs(ground(spot + vec2(1.5, 0.0)) - y) + abs(ground(spot + vec2(0.0, 1.5)) - y);
	float clump = noise(spot * 0.13);
	float grows = step(own, cover * smoothstep(0.18, 0.62, clump + cover * 0.25));
	grows *= 1.0 - smoothstep(0.20, 0.42, wear.r);
	grows *= 1.0 - smoothstep(0.35, 0.8, wear.g) * 0.7;
	grows *= 1.0 - smoothstep(0.7, 1.2, steep);
	grows *= step(water_level + 1.4, y);
	grows *= step(abs(spot.x), map_size * 0.5 - 6.0) * step(abs(spot.y), map_size * 0.5 - 6.0);
	float size = grows * (1.0 - smoothstep(patch_size * 0.34, patch_size * 0.49, away)) * mix(0.6, 1.25, own) * mix(0.75, 1.2, clump) * tall;

	float bend = blade.y * blade.y * 1.6;
	float gust = noise(spot * 0.08 + vec2(TIME * 0.55, TIME * 0.3));
	float flutter = sin(TIME * 3.1 + own * 6.3 + spot.x * 0.7) * 0.25;
	vec2 push = vec2(0.8, 0.45) * (gust * 1.1 + flutter * 0.35) * bend;
	// Step aside from somebody walking through.
	push += (spot - eye) / max(away, 0.3) * (1.0 - smoothstep(0.3, 1.1, away)) * bend * 2.2;

	height_up = clamp(blade.y / 0.55, 0.0, 1.0);
	VERTEX = vec3(spot.x + blade.x * size + push.x * size, y - 0.03 + blade.y * size, spot.y + blade.z * size + push.y * size);
	NORMAL = normalize(vec3(blade.x * 0.6, 1.0, blade.z * 0.6));
	float patchy = noise(spot * 0.021) * 0.6 + noise(spot * 0.057 + 9.0) * 0.4;
	tint = mix(grass, dry, smoothstep(0.30, 0.72, patchy + (own - 0.5) * 0.4)) * mix(0.85, 1.2, own);
}

void fragment() {
	ALBEDO = tint * mix(0.45, 1.05, height_up) * 0.84;
	ROUGHNESS = 0.85;
	SPECULAR = 0.15;
	// Lit like the ground beneath, whichever way a blade faces.
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	BACKLIGHT = tint * 0.35 * height_up;
}
