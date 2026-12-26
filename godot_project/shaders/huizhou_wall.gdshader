shader_type spatial;
render_mode cull_back, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D arm_tex : filter_linear_mipmap_anisotropic;
uniform float normal_scale : hint_range(0.0, 2.0) = 0.95;
uniform float night_factor : hint_range(0.0, 1.0) = 0.0;
uniform float is_aged : hint_range(0.0, 1.0) = 0.0;
uniform vec3 eave_glow_color : source_color = vec3(1.0, 0.54, 0.12);

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 alb = texture(albedo_tex, UV).rgb;
	vec3 arm = texture(arm_tex, UV).rgb;

	// Baked vertex colors from Blender Col (R=eave wall-wash, G=contact AO, B=wetness/moss)
	float eave_glow = clamp(COLOR.r, 0.0, 1.0);
	float v_ao = clamp(COLOR.g, 0.30, 1.0);
	float v_wet = clamp(COLOR.b, 0.0, 1.0);

	// Procedural damp vertical streak breakup along plaster walls
	float streak = 0.86 + 0.14 * sin(v_world.x * 2.1 + v_world.z * 1.9 + sin(v_world.y * 0.85));
	float base_damp = v_wet * (0.45 + 0.55 * (1.0 - is_aged));
	alb *= mix(vec3(1.0), vec3(0.64, 0.66, 0.58), base_damp * streak * 0.68);

	// Subtle cool dusk bounce rim so whitewashed walls stay sculptural at night
	vec3 N = normalize(NORMAL);
	vec3 V = normalize(VIEW);
	float rim = pow(max(1.0 - clamp(dot(N, V), 0.0, 1.0), 1e-4), 3.0);
	vec3 rim_tint = mix(vec3(1.0, 0.72, 0.42), vec3(0.28, 0.40, 0.68), night_factor) * rim * 0.10;

	ALBEDO = alb * v_ao * arm.r;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = normal_scale;
	ROUGHNESS = clamp(arm.g * mix(0.95, 0.64, base_damp), 0.30, 1.0);
	METALLIC = 0.0;

	// Analytical Warm Amber Eave LED Wall-Wash (zero dynamic lights needed!)
	float glow_boost = mix(0.76, 2.02, smoothstep(0.02, 0.85, night_factor));
	float shaped = pow(max(eave_glow, 1e-4), 1.42) * (0.88 + 0.12 * alb.r);
	EMISSION = eave_glow_color * shaped * glow_boost * 0.96 + rim_tint * (0.45 + 0.55 * v_ao);
}
