shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

uniform vec3 guide_color : source_color = vec3(0.18, 1.0, 0.62);
uniform float speed = 2.4;

void fragment() {
	// Animated glowing racing-line chevron arrows pointing forward along the road!
	float cx = abs(UV.x - 0.5) * 2.0;
	float wave = fract(UV.y * 0.22 - TIME * speed * 0.25 - cx * 0.34);
	float chevron = smoothstep(0.32, 0.14, abs(wave - 0.5)) * smoothstep(1.0, 0.12, cx);
	float edge_fade = smoothstep(0.0, 0.08, UV.y);
	ALBEDO = guide_color * (0.9 + 0.65 * chevron);
	ALPHA = clamp(chevron * 0.78 * edge_fade, 0.0, 0.85);
}
