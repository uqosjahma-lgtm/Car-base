shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled;
uniform sampler2D screen : hint_screen_texture, filter_linear;
uniform float power = 1.0;
varying float t;
void vertex() { t = VERTEX.y + 0.5; }
void fragment() {
	vec2 wob = vec2(sin(t * 38.0 - TIME * 40.0), cos(t * 29.0 - TIME * 33.0)) * 0.006 * power * (1.0 - t);
	ALBEDO = texture(screen, SCREEN_UV + wob).rgb;
	ALPHA = pow(abs(dot(normalize(NORMAL), VIEW)), 2.0) * (1.0 - t);
}
