shader_type spatial;
// بلا قراءة عمق أو شاشة: العمق محفوظ في لون الرأس (COLOR.r = عمق/40 م)
uniform float t = 0.0;
uniform float reflect_amount = 1.0;
varying highp vec3 wp;
varying float depth_m;

// نفس معادلة water_fx.gd
float wave(vec2 p) {
	return sin(dot(p, vec2(0.021, 0.009)) + t * 1.1) * 0.55 + sin(dot(p, vec2(-0.012, 0.026)) + t * 1.5) * 0.35;
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	depth_m = COLOR.r * 40.0;
	VERTEX.y += wave(wp.xz) * smoothstep(0.5, 4.0, depth_m);
}

vec2 slope(vec2 p, vec2 dir, float len, float speed, float amp) {
	float k = 6.2831 / len;
	return normalize(dir) * cos(dot(p, normalize(dir)) * k + t * speed) * amp * k;
}

void fragment() {
	float far = smoothstep(300.0, 2000.0, length(VERTEX));
	vec2 g = slope(wp.xz, vec2(1.0, 0.4), 43.0, 1.6, 0.35) + slope(wp.xz, vec2(-0.3, 1.0), 27.0, 2.1, 0.2) + slope(wp.xz, vec2(0.7, -0.8), 15.0, 2.7, 0.1);
	g *= 1.0 - far;
	vec3 n = normalize((VIEW_MATRIX * vec4(-g.x, 1.0, -g.y, 0.0)).xyz);
	NORMAL = n;
	// امتصاص بير-لامبرت: من فيروزي ضحل إلى أزرق عميق
	float absorb = 1.0 - exp(-depth_m * 0.12);
	vec3 col = mix(vec3(0.10, 0.42, 0.40), vec3(0.01, 0.07, 0.17), absorb);
	// انعكاسات قاع (caustics) في الضحل القريب فقط
	vec2 q = wp.xz * 0.22;
	float c = 1.0 - abs(sin(q.x + sin(q.y * 1.3 + t)) + sin(q.y - sin(q.x * 1.1 - t * 0.8))) * 0.5;
	col += vec3(0.22, 0.30, 0.22) * pow(clamp(c, 0.0, 1.0), 6.0) * exp(-depth_m * 0.35) * (1.0 - far);
	// رغوة الساحل
	col = mix(col, vec3(0.85, 0.9, 0.92), (1.0 - smoothstep(0.0, 1.8, depth_m + sin(t * 1.7 + wp.x * 0.05) * 0.5)) * 0.8);
	ALBEDO = col;
	ROUGHNESS = 0.35;
	// فرينل (Schlick)
	float f = 0.02 + 0.98 * pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 5.0);
	EMISSION = vec3(0.30, 0.45, 0.68) * f * 0.6 * reflect_amount;
}
