shader_type spatial;
uniform sampler2D waves : hint_normal, repeat_enable;
uniform sampler2D mirror : source_color, filter_linear;
uniform float reflect_amount = 0.0;
uniform sampler2D depth : hint_depth_texture, filter_nearest;
varying vec3 w;
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec3 a = texture(waves, w.xz * 0.008 + TIME * vec2(0.02, 0.01)).rgb;
	vec3 b = texture(waves, w.xz * 0.021 - TIME * vec2(0.015, 0.03)).rgb;
	NORMAL_MAP = (a + b) * 0.5;
	NORMAL_MAP_DEPTH = 0.8;
	ALBEDO = vec3(0.01, 0.22, 0.38);
	ROUGHNESS = 0.3;  // انعكاس أهدأ بلا توهج
	// عمق الماء: رغوة وشفافية عند الشاطئ
	vec4 scene = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth, SCREEN_UV).r * 2.0 - 1.0, 1.0);
	float deep = VERTEX.z - scene.z / scene.w;
	float foam = (1.0 - smoothstep(0.0, 5.0, deep)) * smoothstep(0.35, 0.7, a.x + 0.15 * sin(TIME * 2.0 + w.x * 0.1));
	ALPHA = mix(0.55, 1.0, smoothstep(0.0, 10.0, deep));
	METALLIC = 0.0;
	vec2 uv = vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y) + (a.xy + b.xy - 1.0) * 0.04;
	float fresnel = 0.15 + 0.85 * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = mix(ALBEDO, vec3(0.9), foam);
	EMISSION = texture(mirror, uv).rgb * fresnel * reflect_amount + vec3(0.0, 0.05, 0.09);
}
