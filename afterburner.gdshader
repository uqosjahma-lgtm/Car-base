shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;

uniform vec3 core_color : source_color = vec3(0.75, 0.90, 1.0);
uniform vec3 outer_color : source_color = vec3(1.0, 0.42, 0.08);
uniform float power : hint_range(0.0, 2.5) = 1.0;
uniform float speed_ratio : hint_range(0.0, 2.0) = 0.5;
uniform float boost_mix : hint_range(0.0, 1.0) = 0.0;
uniform float is_core : hint_range(0.0, 1.0) = 0.0;
uniform float phase = 0.0;

varying float v_t;
varying float v_ang;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	// CylinderMesh spans y = -0.5 (nozzle exit) to y = +0.5 (tail tip)
	v_t = clamp(VERTEX.y + 0.5, 0.0, 1.0);
	v_ang = atan(VERTEX.z, VERTEX.x);

	float flicker = sin(TIME * (28.0 + speed_ratio * 22.0) + phase + v_t * 14.0);
	float breath = 1.0 + v_t * 0.06 * flicker * (0.4 + boost_mix * 0.6);
	VERTEX.xz *= breath;
	VERTEX.x += v_t * v_t * 0.03 * sin(TIME * 37.0 + phase);
}

void fragment() {
	// Smooth view-aligned radial falloff prevents hard geometric edges from any angle
	float ndv = abs(dot(normalize(NORMAL), VIEW));
	float edge_soft = pow(ndv, mix(1.35, 0.9, is_core));

	// Fade out smoothly at both nozzle root seam and plume tip
	float root_fade = smoothstep(0.0, 0.06, v_t);
	float tip_fade = pow(1.0 - v_t, mix(1.6, 1.15, is_core + boost_mix * 0.25));

	// Scrolling plasma turbulence along exhaust axis
	float flow_speed = 10.0 + speed_ratio * 16.0 + boost_mix * 14.0;
	vec2 n_uv = vec2(v_ang * 1.4, v_t * 5.0 - TIME * flow_speed + phase);
	float turb = 0.72 + 0.28 * vnoise(n_uv);
	float turb_fine = 0.84 + 0.16 * vnoise(n_uv * 2.3 + vec2(3.7, -TIME * 7.0));

	// Mach shock diamonds sharpen and repeat with thrust & speed
	float diamond_freq = 16.0 + speed_ratio * 10.0 + boost_mix * 8.0;
	float wave = sin(v_t * diamond_freq - TIME * (8.0 + flow_speed * 0.25) + phase * 0.3);
	float diamonds = pow(max(0.0, wave), 4.0) * (1.0 - v_t * 0.78);
	float diamond_strength = mix(0.22, 1.0, boost_mix) * clamp(0.35 + speed_ratio * 0.65, 0.0, 1.2) * is_core;

	// Color shifts from hot white-blue at the nozzle core to amber-orange/violet-blue downstream
	vec3 hot_white = vec3(1.0, 0.97, 0.92);
	vec3 base_col = mix(hot_white, core_color, smoothstep(0.05, 0.42, v_t));
	vec3 tail_col = mix(outer_color, core_color * vec3(0.85, 0.92, 1.25), boost_mix * 0.42 * is_core);
	vec3 col = mix(base_col, tail_col, smoothstep(mix(0.08, 0.26, is_core), mix(0.68, 0.92, is_core), v_t));
	col += vec3(0.75, 0.88, 1.0) * diamonds * diamond_strength * 0.85;

	float flicker = 0.92 + 0.08 * sin(TIME * 52.0 + phase * 1.7 + v_t * 18.0);
	float alpha = edge_soft * root_fade * tip_fade * turb * turb_fine * flicker;
	alpha *= clamp(power * mix(0.62, 0.88, is_core), 0.0, 1.4);

	ALBEDO = col;
	ALPHA = clamp(alpha, 0.0, 1.0);
}
