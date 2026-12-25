shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, blend_mix, depth_draw_never, world_vertex_coords;
// Falling rain or snow in a box that travels with the camera. Each instance's position is a random point in a unit cube.

uniform float snow = 0.0;
uniform float bright = 1.0;
uniform float gap = 0.6; // nothing is drawn closer than this

const float BOX = 26.0;

varying float fade;

void vertex() {
	vec3 seed = MODEL_MATRIX[3].xyz;
	vec3 fall = snow > 0.5 ? vec3(0.9, -1.9 - seed.x * 0.8, 0.4) : vec3(1.6, -19.0 - seed.x * 5.0, 0.7);
	vec3 drift = snow > 0.5 ? vec3(sin(TIME * 0.9 + seed.z * 30.0), 0.0, cos(TIME * 0.7 + seed.x * 30.0)) * 0.5 : vec3(0.0);
	vec3 p = seed * BOX + fall * TIME + drift;
	p = CAMERA_POSITION_WORLD + (fract((p - CAMERA_POSITION_WORLD) / BOX) - 0.5) * BOX;
	vec3 look = normalize(p - CAMERA_POSITION_WORLD);
	vec3 along = snow > 0.5 ? vec3(0.0, 1.0, 0.0) : normalize(fall);
	vec3 side = normalize(cross(look, along));
	if (snow > 0.5) {
		along = normalize(cross(side, look));
	}
	float far = distance(p, CAMERA_POSITION_WORLD);
	vec2 size = snow > 0.5 ? vec2(0.035 + far * 0.0012) : vec2(0.008 + far * 0.0008, 0.62);
	p += side * (UV.x - 0.5) * size.x + along * (0.5 - UV.y) * size.y;
	fade = smoothstep(gap, gap + 0.8, far) * (1.0 - smoothstep(BOX * 0.32, BOX * 0.5, far));
	VERTEX = p;
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float shape = snow > 0.5 ? 1.0 - smoothstep(0.3, 1.0, length(q)) : (1.0 - q.x * q.x) * (1.0 - q.y * q.y);
	ALBEDO = (snow > 0.5 ? vec3(0.95, 0.97, 1.0) : vec3(0.72, 0.78, 0.85)) * bright;
	ALPHA = shape * fade * (snow > 0.5 ? 0.85 : 0.30);
}
