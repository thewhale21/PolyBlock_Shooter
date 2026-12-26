shader_type spatial;
// Sea and rivers: moving ripples, clear shallows, foam where the ground comes up to meet it.

uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform sampler2D height_map : filter_linear, hint_default_black;
uniform float map_size = 480.0;
uniform vec3 deep : source_color = vec3(0.07, 0.20, 0.27);
uniform vec3 shallow : source_color = vec3(0.24, 0.47, 0.48);

varying vec3 at;

// Random values at whole numbers, blended between. They sit in a small texture (view/grain.gd), so this is one lookup.
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return texture(noise_map, (i + f + 0.5) / 256.0).r;
}

float swell(vec2 p) {
	return noise(p * 0.35 + vec2(TIME * 0.30, TIME * 0.12)) * 0.6 + noise(p * 0.9 - vec2(TIME * 0.35, TIME * 0.42)) * 0.3 + noise(p * 2.6 + vec2(TIME * 0.7, -TIME * 0.5)) * 0.12;
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = at.xz;
	float far = length(CAMERA_POSITION_WORLD - at);
	float calm = clamp(1.0 - far / 260.0, 0.06, 1.0);
	float h = swell(p);
	vec3 bump = normalize(vec3((h - swell(p + vec2(0.35, 0.0))) * 1.5 * calm, 1.0, (h - swell(p + vec2(0.0, 0.35))) * 1.5 * calm));
	vec2 uv = (p / map_size + 0.5);
	bool inside = uv.x > 0.0 && uv.y > 0.0 && uv.x < 1.0 && uv.y < 1.0;
	float depth = inside ? at.y - texture(height_map, uv).r : 8.0;
	float d = smoothstep(0.0, 5.5, depth);
	vec3 c = mix(shallow, deep, d);
	float shore = 1.0 - smoothstep(0.0, 1.1, depth + (noise(p * 0.8 + TIME * 0.2) - 0.5) * 0.7);
	float bands = smoothstep(0.62, 0.80, sin(depth * 5.0 + TIME * 1.1 + noise(p * 0.5) * 4.0) * 0.5 + 0.5 + (noise(p * 3.5) - 0.5) * 0.5);
	float foam = clamp(shore * (0.35 + 0.65 * bands), 0.0, 1.0);
	c = mix(c, vec3(0.80, 0.86, 0.86), foam * 0.8);
	ALBEDO = c;
	ALPHA = clamp(mix(0.55, 0.96, d) + foam * 0.4, 0.0, 1.0);
	ROUGHNESS = mix(0.07, 0.6, foam) + 0.10 * (1.0 - calm);
	METALLIC = 0.0;
	SPECULAR = 0.7;
	NORMAL = normalize((VIEW_MATRIX * vec4(bump, 0.0)).xyz);
}
