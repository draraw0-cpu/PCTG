shader_type spatial;
render_mode cull_back, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D arm_tex : filter_linear_mipmap_anisotropic;
uniform float has_normal : hint_range(0.0, 1.0) = 1.0;
uniform float has_arm : hint_range(0.0, 1.0) = 1.0;
uniform float normal_scale : hint_range(0.0, 2.0) = 1.0;
uniform float base_rough : hint_range(0.05, 1.0) = 0.75;
uniform float night_factor : hint_range(0.0, 1.0) = 0.0;
uniform float is_roof : hint_range(0.0, 1.0) = 0.0;
uniform float is_paving : hint_range(0.0, 1.0) = 0.0;
uniform vec3 albedo_tint = vec3(1.0, 1.0, 1.0);
uniform vec3 eave_glow_color : source_color = vec3(1.0, 0.56, 0.14);

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 alb = texture(albedo_tex, UV).rgb;
	vec3 arm = has_arm > 0.5 ? texture(arm_tex, UV).rgb : vec3(1.0, base_rough, 0.0);

	float eave_glow = clamp(COLOR.r, 0.0, 1.0);
	float v_ao = clamp(COLOR.g, 0.30, 1.0);
	// Wet shoreline stones right along canal & pond banks
	float wet_line = smoothstep(0.10, -0.45, v_world.y) * (1.0 - is_roof);

	// Subtle glossy rain puddles on bluestone paving catching lantern & sunset sheen!
	float puddle = 0.0;
	if (is_paving > 0.5) {
		float pn = sin(v_world.x * 0.85 + cos(v_world.z * 0.65) * 1.4) * cos(v_world.z * 0.92 - sin(v_world.x * 0.55) * 1.1);
		puddle = smoothstep(0.42, 0.78, pn * 0.5 + 0.5) * smoothstep(-0.08, 0.06, v_world.y) * (1.0 - smoothstep(0.08, 0.25, v_world.y));
	}

	float wet_amt = max(wet_line, puddle * 0.65);
	alb *= albedo_tint * mix(1.0, 0.52, wet_line) * mix(1.0, 0.78, puddle);
	ALBEDO = clamp(alb * v_ao * mix(1.0, arm.r, has_arm), vec3(0.0), vec3(1.0));
	if (has_normal > 0.5) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
		NORMAL_MAP_DEPTH = normal_scale * mix(1.0, 0.35, puddle);
	}
	ROUGHNESS = clamp(mix(arm.g, base_rough, 1.0 - has_arm), 0.14, 1.0);
	ROUGHNESS = mix(ROUGHNESS, 0.14, wet_amt);
	METALLIC = puddle * 0.08;

	// Subtle warm bounce grazing under eaves/rafters/bridge edges
	float glow_boost = mix(0.44, 1.32, smoothstep(0.02, 0.85, night_factor));
	EMISSION = eave_glow_color * pow(max(eave_glow, 1e-4), 1.45) * glow_boost * 0.50;
}
