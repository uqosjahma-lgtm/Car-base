shader_type spatial;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D bumps : repeat_enable, filter_linear_mipmap_anisotropic;
// دقة عالية: الإحداثيات الكبيرة ترتعش على الهاتف بالدقة المتوسطة
varying highp vec3 wp;
varying highp vec3 wn;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = NORMAL;
}

float tri(vec3 p, vec3 w) {
	return texture(grain, p.yz).r * w.x + texture(grain, p.xz).r * w.y + texture(grain, p.xy).r * w.z;
}

void fragment() {
	vec3 w = pow(abs(normalize(wn)), vec3(4.0));
	w /= w.x + w.y + w.z;
	float fine = tri(wp * 0.035, w);
	float broad = tri(wp * 0.0031, w);
	// تلاشي التفاصيل البعيدة يمنع الوميض
	float far = smoothstep(700.0, 3000.0, length(VERTEX));
	fine = mix(fine, 0.5, far);
	float slope = 1.0 - normalize(wn).y;
	float h = wp.y + (broad - 0.5) * 60.0;
	vec3 col = mix(vec3(0.55, 0.47, 0.30), vec3(0.09, 0.19, 0.05), smoothstep(10.0, 24.0, h));
	col = mix(col, vec3(0.17, 0.25, 0.08), smoothstep(0.45, 0.65, broad));
	vec3 rock = mix(vec3(0.20, 0.17, 0.14), vec3(0.36, 0.31, 0.26), fine);
	col = mix(col, rock, max(smoothstep(0.14, 0.34, slope), smoothstep(170.0, 240.0, h)));
	col = mix(col, vec3(0.85, 0.87, 0.9), smoothstep(255.0, 310.0, h) * (1.0 - smoothstep(0.25, 0.5, slope)));
	ALBEDO = col * (0.6 + fine * 0.5 + broad * 0.3) * COLOR.r;
	vec2 n = texture(bumps, wp.xz * 0.025).rg * 2.0 - 1.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(wn + vec3(n.x, 0.0, n.y) * 0.7 * (1.0 - far), 0.0)).xyz);
	ROUGHNESS = 0.95;
}
