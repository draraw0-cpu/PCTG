shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform float sway_amp : hint_range(0.0, 0.25) = 0.045;
uniform float sway_speed : hint_range(0.1, 4.0) = 1.25;
uniform float has_sway : hint_range(0.0, 1.0) = 1.0;
uniform float night_factor : hint_range(0.0, 1.0) = 0.0;
uniform vec3 warm_rim : source_color = vec3(1.0, 0.56, 0.18);

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float amp = sway_amp * has_sway;
	float phase = wp.x * 0.7 + wp.z * 0.5 + TIME * sway_speed;
	float sway = sin(phase) * amp + cos(phase * 1.7 + wp.y) * amp * 0.35;
	// glTF flips V so UV.y=0 is top (branch anchor) and UV.y=1 is bottom tip
	float weight = clamp(UV.y, 0.0, 1.0);
	VERTEX.x += sway * (0.35 + 0.65 * weight);
	VERTEX.z += cos(phase * 0.85) * amp * 0.45 * weight;
}

void fragment() {
	vec4 tex = texture(albedo_tex, UV);
	if (tex.a < 0.38) {
		discard;
	}
	vec3 col = tex.rgb;
	// Subtle sunset golden warmth on foliage edges during golden hour
	float rim = pow(max(1.0 - abs(dot(NORMAL, VIEW)), 1e-4), 2.5);
	col += warm_rim * rim * 0.14 * (1.0 - night_factor * 0.75);
	ALBEDO = col;
	ROUGHNESS = 0.82;
	METALLIC = 0.0;
}
