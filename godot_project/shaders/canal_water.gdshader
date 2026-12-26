shader_type spatial;
render_mode cull_back, specular_schlick_ggx;

uniform float night_factor : hint_range(0.0, 1.0) = 0.0;
uniform float is_pond : hint_range(0.0, 1.0) = 0.0;
uniform float wave_amp : hint_range(0.0, 0.1) = 0.007;
uniform float ripple_scale : hint_range(0.2, 4.0) = 1.4;
uniform float use_planar : hint_range(0.0, 1.0) = 1.0;
uniform float quality_tier : hint_range(0.0, 2.0) = 2.0; // 0=ultra-light, 1=balanced, 2=high
uniform vec3 boat_pos = vec3(-2.8, -0.55, -30.2);
uniform sampler2D reflection_tex : source_color, filter_linear;
uniform vec2 purple_spots[9];

varying vec3 v_world;

float wave_h_fast(vec2 p, float t) {
	float h = sin(p.x * 2.1 + p.y * 0.7 + t * 0.95) * 0.55;
	h += cos(p.y * 2.6 - p.x * 1.4 - t * 0.78) * 0.45;
	return h;
}

float wave_h(vec2 p, float t) {
	float h = wave_h_fast(p, t) * 0.70;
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
	float amp = is_pond > 0.5 ? min(wave_amp, 0.0048) : min(wave_amp, 0.0085);

	float e = 0.08;
	float hc;
	float hx;
	float hz;
	if (quality_tier < 0.5) {
		hc = wave_h_fast(p, t);
		hx = wave_h_fast(p + vec2(e, 0.0), t);
		hz = wave_h_fast(p + vec2(0.0, e), t);
	} else {
		hc = wave_h(p, t);
		hx = wave_h(p + vec2(e, 0.0), t);
		hz = wave_h(p + vec2(0.0, e), t);
	}

	// Dynamic boat ripple rings across the lotus pond
	float wake = 0.0;
	if (is_pond > 0.5) {
		float bd = length(wp.xz - boat_pos.xz);
		if (bd > 0.6 && bd < 6.5) {
			float env = exp(-(bd - 0.6) * 0.52);
			wake = sin(bd * 7.2 - TIME * 3.6) * env * 0.18;
			hc += wake;
			hx += wake * 0.6;
		}
	}

	vec3 wn = normalize(vec3((hc - hx) * amp * 20.0, 1.0, (hc - hz) * amp * 20.0));
	vec3 N = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	vec3 V = normalize(VIEW);
	float ndv = clamp(dot(N, V), 0.0, 0.9999);
	float fresnel = 0.32 + 0.66 * pow(max(1.0 - ndv, 1e-4), 2.5);

	// Analytical sky mirror fallback (always crisp on ultra-light mobile mode & grazing edges)
	vec3 I = -normalize((INV_VIEW_MATRIX * vec4(V, 0.0)).xyz);
	vec3 R = normalize(reflect(I, wn));
	float ry = max(clamp(R.y, 0.0, 1.0), 1e-4);
	vec3 sky_sun = mix(vec3(0.96, 0.58, 0.18), vec3(0.56, 0.42, 0.36), pow(max(ry, 1e-4), 0.72));
	vec3 sky_night = mix(vec3(0.10, 0.15, 0.26), vec3(0.03, 0.05, 0.12), pow(max(ry, 1e-4), 0.80));
	vec3 refl_ana = mix(sky_sun, sky_night, smoothstep(0.1, 0.9, night_factor));

	// Specular sun/moon sparkle glint along water direction
	vec3 light_dir = normalize(vec3(-0.22, mix(0.22, 0.45, night_factor), -0.96));
	float spec_pow = pow(max(dot(R, light_dir), 1e-4), 64.0);
	vec3 glint_col = mix(vec3(1.0, 0.78, 0.38), vec3(0.68, 0.82, 1.0), night_factor);
	refl_ana += glint_col * spec_pow * mix(0.75, 0.35, night_factor);

	// REAL-TIME PLANAR MIRROR REFLECTION
	vec3 refl = refl_ana;
	if (use_planar > 0.5) {
		vec2 r_uv = vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y);
		r_uv += vec2(wn.x, wn.z) * (is_pond > 0.5 ? 0.011 : 0.020);
		r_uv = clamp(r_uv, vec2(0.004), vec2(0.996));
		vec3 p_col = texture(reflection_tex, r_uv).rgb;
		refl = mix(refl_ana * 0.14, p_col * 1.06, 0.94);
		refl += glint_col * spec_pow * 0.28;
	}

	// Shoreline amber bounce & jewel magenta pond uplight
	if (is_pond > 0.5) {
		float mag_d = length((wp.xz - vec2(-7.5, -41.5)) * vec2(0.20, 0.85));
		float mag = exp(-mag_d * mag_d) * (0.85 + 0.15 * sin(wp.x * 3.4 + wn.z * 14.0));
		refl += vec3(0.98, 0.08, 0.42) * mag * (0.78 + 0.48 * night_factor);
		if (abs(wake) > 0.02) {
			refl += vec3(0.65, 0.74, 0.82) * abs(wake) * 0.45;
		}
	} else {
		float bank = smoothstep(0.55, 1.72, abs(wp.x));
		refl += vec3(1.0, 0.52, 0.10) * bank * (0.14 + 0.28 * night_factor);
	}

	vec3 deep_sun = vec3(0.032, 0.052, 0.044);
	vec3 deep_night = vec3(0.016, 0.022, 0.050);
	vec3 base = mix(deep_sun, deep_night, night_factor);

	// Subtle caustic shimmer on high quality tier
	if (quality_tier > 1.5) {
		float caust = sin(wp.x * 5.2 + t * 1.1) * cos(wp.z * 4.8 - t * 0.9);
		caust = pow(max(caust * 0.5 + 0.5, 1e-4), 4.0);
		base += mix(vec3(0.18, 0.14, 0.06), vec3(0.05, 0.09, 0.18), night_factor) * caust * 0.28;
	}

	// Violet-indigo underwater canal light pools: full 9-tap on High/Balanced, cheap 3-tap sine on Ultra-light mobile
	vec3 emit_col = vec3(0.0);
	if (is_pond < 0.5 && night_factor > 0.14) {
		float n_str = smoothstep(0.18, 0.88, night_factor);
		float spot_acc = 0.0;
		if (quality_tier < 0.5) {
			float band = 0.5 + 0.5 * sin(wp.z * 0.92 + sin(wp.x * 1.7) * 0.5);
			float center_m = max(0.0, 1.0 - abs(wp.x) * 0.65);
			spot_acc = band * center_m * 0.82;
		} else {
			for (int i = 0; i < 9; i++) {
				vec2 offset = wp.xz - purple_spots[i];
				vec2 d = offset * vec2(0.82, 1.38);
				d.x += sin(wp.z * 2.2 + t * 0.9) * 0.08;
				float r2 = dot(d, d);
				float shimmer = 0.90 + 0.10 * sin(wp.x * 3.1 + wp.z * 2.4 - t * 1.6);
				spot_acc += exp(-r2 * 0.72) * shimmer;
			}
		}
		emit_col += vec3(0.56, 0.16, 0.95) * 0.86 * min(spot_acc, 1.25) * n_str;
	}

	vec3 final_col = mix(base, refl, clamp(fresnel * 0.88 + 0.12, 0.0, 0.97));
	ALBEDO = final_col * 0.14;
	EMISSION = final_col * 0.90 + emit_col;
	NORMAL = N;
	ROUGHNESS = 0.04;
	METALLIC = 0.12;
}
