shader_type spatial;
render_mode cull_disabled;
// Trees. UV.x 11 is bark, anything else is leaf; UV.y is how freely that part moves in the wind.

uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform float snow = 0.0;

varying vec3 at;
varying vec3 face_up;
varying float own;

float hash(float n) {
	return fract(sin(n * 12.9898) * 43758.5453);
}

// Random values at whole numbers, blended between. They sit in a small texture (view/grain.gd), so this is one lookup.
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return textureLod(noise_map, (i + f + 0.5) / 256.0, 0.0).r;
}

void vertex() {
	own = hash(float(INSTANCE_ID) + 1.0);
	vec3 where = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float upright = clamp(MODEL_MATRIX[1].y, 0.0, 1.0);
	float gust = noise(where.xz * 0.05 + vec2(TIME * 0.45, TIME * 0.2));
	float lean = VERTEX.y * VERTEX.y * 0.0022 * (0.4 + gust * 1.3);
	VERTEX.x += upright * (lean + UV.y * 0.055 * sin(TIME * 2.3 + own * 6.0 + VERTEX.y * 1.3 + VERTEX.z * 2.0));
	VERTEX.z += upright * (lean * 0.5 + UV.y * 0.045 * sin(TIME * 1.9 + own * 9.0 + VERTEX.x * 2.0));
	at = VERTEX;
	face_up = mat3(MODEL_MATRIX) * NORMAL;
}

void fragment() {
	vec3 c = pow(COLOR.rgb, vec3(2.2));
	bool bark = UV.x > 10.5 && UV.x < 11.5;
	if (bark) {
		c *= 0.70 + 0.55 * noise(vec2(atan(at.x, at.z) * 7.0, at.y * 2.6));
		ROUGHNESS = 0.95;
	} else {
		c *= mix(vec3(0.82, 0.88, 0.80), vec3(1.22, 1.10, 0.95), own);
		vec2 q = vec2(at.x + at.y * 0.7, at.z - at.y * 0.5);
		// Clusters of leaves, light on dark.
		float leaves = noise(q * 3.7) * 0.5 + noise(q * 9.1 + 4.0) * 0.5;
		c *= 0.50 + 0.95 * leaves;
		c = mix(c, c * vec3(1.25, 1.12, 0.70), smoothstep(0.62, 0.85, leaves));
		// Needles or twigs hanging outwards from the trunk.
		c *= 0.80 + 0.34 * noise(vec2(atan(at.x, at.z) * 13.0, at.y * 2.0 - length(at.xz) * 1.4));
		// Darker towards the trunk, where little light gets in.
		c *= 0.62 + 0.38 * smoothstep(0.2, 1.5, length(at.xz));
		ROUGHNESS = 0.82;
		BACKLIGHT = c * 0.55;
	}
	if (snow > 0.0) {
		float lying = smoothstep(0.25, 0.65, normalize(face_up).y + (noise(at.xz * 5.0) - 0.5) * 0.5);
		c = mix(c, vec3(0.80, 0.86, 0.93), lying * snow);
	}
	ALBEDO = c;
	SPECULAR = 0.2;
}
