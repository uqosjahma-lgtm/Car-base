shader_type sky;
uniform sampler3D noise : repeat_enable, filter_linear;

void sky() {
	vec3 d = EYEDIR;
	vec3 s = LIGHT0_DIRECTION;
	float mu = dot(d, s);
	// تشتت رايلي و مي (تقريب)
	vec3 beta = vec3(0.07, 0.16, 0.40);
	float air = 1.0 / (max(d.y, 0.0) + 0.15);
	vec3 sunlight = exp(-beta * 0.6 / (max(s.y, 0.0) + 0.08));
	vec3 col = (1.0 - exp(-beta * air * 0.5)) * (0.25 + sunlight) * 0.6 * (1.0 + mu * mu);
	float mie = 0.42 / pow(1.58 - 1.52 * mu, 1.5) * 0.04;
	col += sunlight * mie * (0.5 + air * 0.15);
	col += sunlight * smoothstep(0.9995, 0.9998, mu) * 8.0;
	if (d.y > 0.02) {
		// سحب حجمية: مسير أشعة داخل طبقة
		float a = 0.0;
		vec3 cloud = vec3(0.0);
		for (int i = 0; i < 14; i++) {
			vec3 p = d * ((1.0 + float(i) * 0.03) / (d.y + 0.05));
			vec3 q = p * vec3(0.11, 0.45, 0.11);
			float dens = smoothstep(0.58, 0.82, texture(noise, q).r);
			float shade = smoothstep(0.58, 0.82, texture(noise, q + s * 0.05).r);
			vec3 lit = mix(vec3(1.0, 0.72, 0.5), vec3(0.32, 0.28, 0.38), shade);
			float w = dens * 0.3 * (1.0 - a);
			cloud += lit * w;
			a += w;
		}
		float fade = smoothstep(0.02, 0.2, d.y);
		col = mix(col, cloud + col * (1.0 - a), fade);
	}
	COLOR = mix(col, vec3(0.16, 0.14, 0.15), clamp(-d.y * 8.0, 0.0, 1.0));
}
