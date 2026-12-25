shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;
// A glowing streak: bright head, fading tail. UV.y runs from tail to head.

void fragment() {
	float across = 1.0 - abs(UV.x * 2.0 - 1.0);
	float along = pow(UV.y, 1.6);
	ALBEDO = mix(vec3(1.0, 0.32, 0.06), vec3(1.0, 0.86, 0.55), across * along) * (0.5 + 2.6 * across) * along;
	ALPHA = across * along;
}
