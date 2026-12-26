shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rough_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float uv_scale = 0.22;
uniform float wetness : hint_range(0.0, 1.0) = 0.55;
uniform vec3 road_tint : source_color = vec3(0.72, 0.72, 0.78);
uniform float lane_line_strength : hint_range(0.0, 1.0) = 0.85;
uniform float guide_mode = 1.0; // 1.0 = show subtle glowing centerline arrows

varying vec3 world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uvr = vec2(UV.x * 2.2, UV.y * uv_scale);
	vec3 col = texture(albedo_tex, uvr).rgb * road_tint;
	vec3 nrm = texture(normal_tex, uvr).rgb;
	float rgh = texture(rough_tex, uvr).r;

	// Natural organic rain puddles across asphalt
	float p1 = vnoise(world_pos.xz * 0.075);
	float p2 = vnoise(world_pos.xz * 0.21 + 3.7);
	float puddle = smoothstep(0.46, 0.72, p1 * 0.72 + p2 * 0.28) * wetness;

	// Darken wet asphalt & turn puddles into glossy mirror sky reflectors!
	col *= mix(1.0, 0.44, wetness * 0.45 + puddle * 0.55);
	float final_rough = mix(clamp(rgh * 0.88, 0.28, 0.92), 0.05, puddle);
	NORMAL_MAP = mix(nrm, vec3(0.5, 0.5, 1.0), puddle * 0.85);
	NORMAL_MAP_DEPTH = 1.15;

	// Crisp Japanese touge white shoulder stripes + dashed golden-amber center line
	float edge_l = smoothstep(0.075, 0.055, abs(UV.x - 0.055));
	float edge_r = smoothstep(0.075, 0.055, abs(UV.x - 0.945));
	float shoulder = max(edge_l, edge_r);
	float center_dash = smoothstep(0.022, 0.008, abs(UV.x - 0.5)) * step(0.42, fract(UV.y * 0.11));
	vec3 line_col = vec3(0.92, 0.91, 0.87) * shoulder + vec3(0.95, 0.68, 0.20) * center_dash;
	col = mix(col, line_col, clamp((shoulder + center_dash) * lane_line_strength, 0.0, 0.92));

	// Subtle sakura petals resting near road shoulders
	float sh = smoothstep(0.28, 0.02, min(UV.x, 1.0 - UV.x));
	float pet = step(0.84, vnoise(world_pos.xz * 2.8)) * sh;
	col = mix(col, vec3(0.95, 0.66, 0.76), pet * 0.65);

	ALBEDO = col;
	ROUGHNESS = final_rough;
	METALLIC = puddle * 0.18;
	SPECULAR = mix(0.5, 0.95, puddle);
}
