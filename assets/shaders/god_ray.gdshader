shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

uniform vec3 beam_color : source_color = vec3(1.0, 0.76, 0.56);
uniform float intensity = 0.11;

void fragment() {
	float v_fade = smoothstep(0.0, 0.25, UV.y) * smoothstep(1.0, 0.08, UV.y);
	float rim = pow(clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 1.6);
	ALBEDO = beam_color * intensity * v_fade * rim;
	ALPHA = clamp(intensity * v_fade * rim * 2.2, 0.0, 0.55);
}
