shader_type spatial;
render_mode cull_disabled, shadows_disabled, vertex_lighting;
// Smoke, dust, fire, flashes and sparks on camera-facing squares.
// INSTANCE_CUSTOM: x kind (0 smoke, 1 fire, 2 flash, 3 spark), y age 0-1, z a random number per puff. COLOR is tint and strength.

uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable, hint_default_white;

varying vec4 info;
varying vec4 tint;

// Random values at whole numbers, blended between. They sit in a small texture (view/grain.gd), so this is one lookup.
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return textureLod(noise_map, (i + f + 0.5) / 256.0, 0.0).r;
}

void vertex() {
	info = INSTANCE_CUSTOM;
	tint = COLOR;
	bool smoke = info.x < 0.5;
	vec3 middle = MODEL_MATRIX[3].xyz;
	float size = length(MODEL_MATRIX[0].xyz);
	if (smoke) {
		// A puff right in front of the eyes would cover the whole screen, which is slow and shows nothing. It thins out and goes.
		float near = smoothstep(0.22, 0.55, length(INV_VIEW_MATRIX[3].xyz - middle) / max(size, 0.001));
		tint.a *= near;
		size *= step(0.01, near);
	}
	float turn = info.z * 6.283 + (info.x < 0.5 ? info.y * (info.z - 0.5) * 1.6 : 0.0);
	vec2 corner = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * VERTEX.xy * size;
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 above = INV_VIEW_MATRIX[1].xyz;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(1.0, 0.0, 0.0, 0.0), vec4(0.0, 1.0, 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	VERTEX = middle + right * corner.x + above * corner.y;
	NORMAL = normalize(vec3(0.0, 1.0, 0.0) + INV_VIEW_MATRIX[2].xyz * 0.6);
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r = length(q);
	float n = noise(q * 2.1 + info.z * 40.0 + vec2(0.0, -info.y * 0.8)) * 0.62 + noise(q * 4.9 + info.z * 71.0) * 0.38;
	vec3 colour = pow(tint.rgb, vec3(2.2));
	if (info.x < 0.5) {
		float a = 1.0 - smoothstep(0.15, 0.96 - info.y * 0.08, r + (n - 0.5) * 0.72);
		ALBEDO = colour * (0.72 + 0.55 * n);
		ALPHA = tint.a * a;
	} else if (info.x < 1.5) {
		float heat = clamp(1.25 - r - info.y * 0.75 + (n - 0.5) * 1.3, 0.0, 1.0);
		ALBEDO = vec3(0.02);
		EMISSION = mix(vec3(0.9, 0.12, 0.01), vec3(1.0, 0.72, 0.28), smoothstep(0.25, 0.9, heat)) * heat * 5.0;
		ALPHA = tint.a * smoothstep(0.08, 0.45, heat);
	} else if (info.x < 2.5) {
		float a = atan(q.y, q.x);
		float star = 0.42 + 0.34 * abs(sin(a * 2.5 + info.z * 9.0)) + 0.18 * sin(a * 7.0 + info.z * 20.0);
		float core = clamp(1.0 - r / star, 0.0, 1.0);
		ALBEDO = vec3(0.0);
		EMISSION = colour * (core * 7.0 + 0.7 * clamp(1.0 - r, 0.0, 1.0));
		ALPHA = tint.a * clamp(core * 2.2 + 0.25 * clamp(1.0 - r, 0.0, 1.0), 0.0, 1.0);
	} else {
		ALBEDO = vec3(0.0);
		EMISSION = colour * 7.0;
		ALPHA = tint.a * (1.0 - smoothstep(0.2, 1.0, r));
	}
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
