shader_type sky;

uniform float night_factor : hint_range(0.0, 1.0) = 0.0;
uniform vec3 sun_dir = vec3(-0.22, 0.16, -0.96);

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

float fbm3(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 3; i++) {
		v += a * vnoise(p);
		p = p * 2.05 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	vec3 sd = normalize(sun_dir);
	float h = clamp(dir.y, 0.0, 0.9999);
	float horizon_band = pow(max(1.0 - h, 1e-4), 2.8);
	float dusk_d = (night_factor - 0.44) / 0.25;
	float dusk_peak = exp(-(dusk_d * dusk_d));

	// Palette-calibrated directly from aim.mp4 frame RGB means!
	// Golden hour: soft dusty lavender-grey upper fading to liquid amber-gold horizon (f_03, f_17, f_24)
	vec3 sun_zenith = vec3(0.54, 0.48, 0.46);
	vec3 sun_mid = vec3(0.92, 0.56, 0.22);
	vec3 sun_horizon = vec3(0.98, 0.64, 0.16);
	vec3 col_sunset = mix(sun_zenith, sun_mid, pow(max(1.0 - h, 1e-4), 1.35));
	col_sunset = mix(col_sunset, sun_horizon, horizon_band);

	// Dusk cool dusty slate-lavender sky contrasting blazing vermilion-orange painted clouds (f_22 Tea House!)
	vec3 dusk_zenith = vec3(0.28, 0.32, 0.44);
	vec3 dusk_horizon = vec3(0.64, 0.46, 0.46);
	vec3 col_dusk = mix(dusk_zenith, dusk_horizon, pow(max(1.0 - h, 1e-4), 1.55));

	// Blue Hour twilight sky (f_26!)
	vec3 night_zenith = vec3(0.06, 0.11, 0.21);
	vec3 night_horizon = vec3(0.16, 0.22, 0.33);
	vec3 col_night = mix(night_zenith, night_horizon, pow(max(1.0 - h, 1e-4), 1.75));

	vec3 sky_col = mix(col_sunset, col_night, smoothstep(0.08, 0.92, night_factor));
	sky_col = mix(sky_col, col_dusk, dusk_peak * 0.88);

	// Dramatic fiery painted dusk cloud billows (f_22!)
	if (dir.y > 0.02) {
		vec2 drift = vec2(TIME * 0.0035, -TIME * 0.0018);
		vec2 cuv_macro = dir.xz / (dir.y + 0.26) * 0.52 + drift;
		vec2 cuv_detail = dir.xz / (dir.y + 0.20) * 1.38 + drift * 1.6;
		float warp = fbm3(cuv_macro * 1.1 + vec2(3.1, 1.7));
		float n_macro = fbm3(cuv_macro + vec2(warp * 0.42, -warp * 0.28));
		float n_fine = fbm3(cuv_detail + vec2(warp * 0.30));
		float n = mix(n_macro, n_fine, 0.36);

		// Broad painterly billowing mask, stronger in the upper twilight arc at dusk
		float dusk_billow = smoothstep(0.30, 0.64, n) * smoothstep(0.03, 0.18, dir.y);
		float sunset_wisp = smoothstep(0.42, 0.78, n) * smoothstep(0.02, 0.14, dir.y);
		float cloud_mask = mix(sunset_wisp, dusk_billow, dusk_peak);

		vec3 c_sunset = mix(vec3(0.95, 0.48, 0.16), vec3(1.0, 0.76, 0.26), smoothstep(0.42, 0.84, n));
		vec3 c_dusk = mix(vec3(0.94, 0.22, 0.03), vec3(1.0, 0.48, 0.05), smoothstep(0.34, 0.74, n));
		vec3 c_night = vec3(0.09, 0.13, 0.22);

		vec3 cloud_col = mix(c_sunset, c_night, smoothstep(0.28, 0.88, night_factor));
		cloud_col = mix(cloud_col, c_dusk, dusk_peak * 0.96);

		float base_alpha = mix(0.38, 0.20, night_factor);
		float cloud_alpha = mix(base_alpha, 0.92, dusk_peak);
		sky_col = mix(sky_col, cloud_col, cloud_mask * cloud_alpha);
	}

	// Soft luminous Mie sun halo & disc (f_03!)
	float mu = max(dot(dir, sd), 1e-4);
	float sun_vis = 1.0 - smoothstep(0.18, 0.56, night_factor);
	float halo = pow(max(mu, 1e-4), 8.0) * 0.48 + pow(max(mu, 1e-4), 120.0) * 1.45;
	float disk = smoothstep(0.9966, 0.9986, mu) * 2.45;
	sky_col += vec3(1.0, 0.78, 0.34) * (halo + disk) * sun_vis;

	// Subtle soft twilight stars (rare & poetic)
	if (night_factor > 0.62 && dir.y > 0.22) {
		vec2 suv = floor(dir.xz / max(dir.y, 0.20) * 200.0);
		float st = hash21(suv);
		float twinkle = 0.75 + 0.25 * sin(TIME * 1.6 + st * 40.0);
		float star_val = smoothstep(0.9984, 0.9999, st) * twinkle * smoothstep(0.62, 0.98, night_factor);
		sky_col += vec3(0.84, 0.90, 1.0) * star_val * smoothstep(0.22, 0.48, dir.y) * 0.45;
	}

	if (dir.y < 0.0) {
		vec3 bounce = mix(vec3(0.32, 0.20, 0.12), vec3(0.09, 0.08, 0.13), night_factor);
		sky_col = mix(sky_col, bounce, smoothstep(0.0, -0.35, dir.y));
	}
	COLOR = sky_col;
}
