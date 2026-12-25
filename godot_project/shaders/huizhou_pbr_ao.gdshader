shader_type spatial;
render_mode cull_back, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D arm_tex : filter_linear_mipmap_anisotropic;
uniform float has_normal : hint_range(0.0, 1.0) = 1.0;
uniform float has_arm : hint_range(0.0, 1.0) = 1.0;
uniform float normal_scale : hint_range(0.0, 2.0) = 0.95;
uniform float base_rough : hint_range(0.05, 1.0) = 0.75;
uniform float night_factor : hint_range(0.0, 1.0) = 0.0;
uniform float is_roof : hint_range(0.0, 1.0) = 0.0;
uniform vec3 eave_glow_color : source_color = vec3(1.0, 0.56, 0.14);

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 alb = texture(albedo_tex, UV).rgb;
	vec3 arm = has_arm > 0.5 ? texture(arm_tex, UV).rgb : vec3(1.0, base_rough, 0.0);

	float eave_glow = clamp(COLOR.r, 0.0, 1.0);
	float v_ao = clamp(COLOR.g, 0.32, 1.0);
	// World-space glossy wet shoreline stones right along canal & pond banks (y < 0.05m!)
	float wet_line = smoothstep(0.10, -0.45, v_world.y) * (1.0 - is_roof);

	alb *= mix(1.0, 0.52, wet_line);
	ALBEDO = alb * v_ao * mix(1.0, arm.r, has_arm);
	if (has_normal > 0.5) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
		NORMAL_MAP_DEPTH = normal_scale;
	}
	ROUGHNESS = clamp(mix(arm.g, base_rough, 1.0 - has_arm), 0.15, 1.0);
	ROUGHNESS = mix(ROUGHNESS, 0.22, wet_line);
	METALLIC = 0.0;

	// Subtle warm bounce grazing under eaves/rafters/bridge edges
	float glow_boost = mix(0.42, 1.25, smoothstep(0.02, 0.85, night_factor));
	EMISSION = eave_glow_color * pow(max(eave_glow, 1e-4), 1.45) * glow_boost * 0.48;
}
