shader_type spatial;
uniform sampler2D waves : hint_normal, repeat_enable;
varying vec3 w;
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec3 a = texture(waves, w.xz * 0.008 + TIME * vec2(0.02, 0.01)).rgb;
	vec3 b = texture(waves, w.xz * 0.021 - TIME * vec2(0.015, 0.03)).rgb;
	NORMAL_MAP = (a + b) * 0.5;
	NORMAL_MAP_DEPTH = 0.8;
	ALBEDO = vec3(0.02, 0.12, 0.18);
	ROUGHNESS = 0.12;
	METALLIC = 0.2;
}
