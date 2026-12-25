shader_type spatial;
render_mode cull_back, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D arm_tex : filter_linear_mipmap_anisotropic;
uniform float normal_scale : hint_range(0.0, 2.0) = 0.90;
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
	float v_ao = clamp(COLOR.g, 0.32, 1.0);
	float v_wet = clamp(COLOR.b, 0.0, 1.0);

	// Subtle procedural vertical damp rain-streak breakup along plaster walls
	float streak = 0.88 + 0.12 * sin(v_world.x * 2.1 + v_world.z * 1.9 + sin(v_world.y * 0.8));
	float base_damp = v_wet * (0.45 + 0.55 * (1.0 - is_aged));
	alb *= mix(vec3(1.0), vec3(0.68, 0.69, 0.60), base_damp * streak * 0.65);

	// Soft Contact AO multiplies ambient + diffuse realistically
	ALBEDO = alb * v_ao * arm.r;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = normal_scale;
	ROUGHNESS = clamp(arm.g * mix(0.95, 0.72, base_damp), 0.35, 1.0);
	METALLIC = 0.0;

	// Analytical Warm Amber Eave LED Wall-Wash (ZERO dynamic lights needed!)
	float glow_boost = mix(0.75, 1.95, smoothstep(0.02, 0.85, night_factor));
	float shaped = pow(max(eave_glow, 1e-4), 1.45) * (0.88 + 0.12 * alb.r);
	EMISSION = eave_glow_color * shaped * glow_boost * 0.94;
}
