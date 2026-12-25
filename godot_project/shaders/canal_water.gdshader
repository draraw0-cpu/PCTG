shader_type spatial;
render_mode cull_back, specular_schlick_ggx;

uniform float night_factor : hint_range(0.0, 1.0) = 0.0;
uniform float is_pond : hint_range(0.0, 1.0) = 0.0;
uniform float wave_amp : hint_range(0.0, 0.1) = 0.007;
uniform float ripple_scale : hint_range(0.2, 4.0) = 1.4;
uniform float use_planar : hint_range(0.0, 1.0) = 1.0;
uniform sampler2D reflection_tex : source_color, filter_linear;
uniform vec2 purple_spots[9];

varying vec3 v_world;

float wave_h(vec2 p, float t) {
	float h = 0.0;
	h += sin(p.x * 2.1 + p.y * 0.7 + t * 0.95) * 0.36;
	h += cos(p.y * 2.6 - p.x * 1.4 - t * 0.78) * 0.34;
	h += sin(p.x * 4.3 - p.y * 3.1 + t * 1.25) * 0.18;
	h += cos(p.y * 5.1 + p.x * 2.9 - t * 1.05) * 0.12;
	return h;
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 wp = v_world;
	vec2 p = wp.xz * ripple_scale;
	float t = TIME * 0.85;
	float amp = is_pond > 0.5 ? min(wave_amp, 0.0045) : min(wave_amp, 0.008);

	float e = 0.08;
	float hc = wave_h(p, t);
	float hx = wave_h(p + vec2(e, 0.0), t);
	float hz = wave_h(p + vec2(0.0, e), t);
	vec3 wn = normalize(vec3((hc - hx) * amp * 20.0, 1.0, (hc - hz) * amp * 20.0));

	vec3 N = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	vec3 V = normalize(VIEW);
	float ndv = clamp(dot(N, V), 0.0, 0.9999);
	float fresnel = 0.34 + 0.64 * pow(max(1.0 - ndv, 1e-4), 2.4);

	// Analytical sky mirror fallback (always ready for Low mobile mode or edges)
	vec3 I = -normalize((INV_VIEW_MATRIX * vec4(V, 0.0)).xyz);
	vec3 R = normalize(reflect(I, wn));
	float ry = max(clamp(R.y, 0.0, 1.0), 1e-4);
	vec3 sky_sun = mix(vec3(0.95, 0.56, 0.16), vec3(0.55, 0.40, 0.34), pow(max(ry, 1e-4), 0.7));
	vec3 sky_night = mix(vec3(0.09, 0.14, 0.24), vec3(0.03, 0.05, 0.12), pow(max(ry, 1e-4), 0.8));
	vec3 refl_ana = mix(sky_sun, sky_night, smoothstep(0.1, 0.9, night_factor));

	// REAL-TIME PLANAR MIRROR REFLECTION (glassy, crisp mirrored buildings & sky!)
	vec3 refl = refl_ana;
	if (use_planar > 0.5) {
		vec2 r_uv = vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y);
		r_uv += vec2(wn.x, wn.z) * (is_pond > 0.5 ? 0.012 : 0.022);
		r_uv = clamp(r_uv, vec2(0.004), vec2(0.996));
		vec3 p_col = texture(reflection_tex, r_uv).rgb;
		refl = mix(refl_ana * 0.12, p_col * 1.04, 0.94);
	}

	// Subtle shoreline reflection tint & jewel magenta pond uplight tightly hugging far bank (f_24!)
	if (is_pond > 0.5) {
		float mag_d = length((wp.xz - vec2(-7.5, -41.5)) * vec2(0.20, 0.85));
		float mag = exp(-mag_d * mag_d) * (0.85 + 0.15 * sin(wp.x * 3.4 + wn.z * 14.0));
		refl += vec3(0.98, 0.08, 0.42) * mag * (0.78 + 0.48 * night_factor);
	} else {
		float bank = smoothstep(0.55, 1.72, abs(wp.x));
		refl += vec3(1.0, 0.52, 0.10) * bank * (0.14 + 0.26 * night_factor);
	}

	vec3 deep_sun = vec3(0.035, 0.050, 0.042);
	vec3 deep_night = vec3(0.018, 0.022, 0.048);
	vec3 base = mix(deep_sun, deep_night, night_factor);

	// Soft diffused violet-indigo underwater canal light pools at dusk/night (f_26!)
	vec3 emit_col = vec3(0.0);
	if (is_pond < 0.5 && night_factor > 0.14) {
		float spot_acc = 0.0;
		for (int i = 0; i < 9; i++) {
			vec2 offset = wp.xz - purple_spots[i];
			vec2 d = offset * vec2(0.82, 1.38);
			d.x += sin(wp.z * 2.2 + t * 0.9) * 0.08;
			float r2 = dot(d, d);
			float shimmer = 0.90 + 0.10 * sin(wp.x * 3.1 + wp.z * 2.4 - t * 1.6);
			spot_acc += exp(-r2 * 0.72) * shimmer;
		}
		float n_str = smoothstep(0.18, 0.88, night_factor);
		emit_col += vec3(0.56, 0.16, 0.95) * 0.85 * min(spot_acc, 1.25) * n_str;
	}

	vec3 final_col = mix(base, refl, clamp(fresnel * 0.88 + 0.12, 0.0, 0.97));
	ALBEDO = final_col * 0.14;
	EMISSION = final_col * 0.90 + emit_col;
	NORMAL = N;
	ROUGHNESS = 0.04;
	METALLIC = 0.12;
}
