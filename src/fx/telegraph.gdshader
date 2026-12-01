shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
// Aviso en el suelo de un ataque que viene: círculo (shape 0) o franja (shape 1) roja que se llena con `progress`.

uniform vec4 color : source_color = vec4(0.9, 0.08, 0.02, 1.0);
uniform float progress = 0.0;
uniform int shape = 0;

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float a = 0.0;
	if (shape == 0) {
		float r = length(p);
		if (r > 1.0) {
			discard;
		}
		a = 0.25 + 0.75 * step(0.92, r) + 0.6 * step(r, progress) * 0.5;
	} else {
		a = 0.25 + 0.75 * step(0.85, abs(p.x)) + 0.3 * step(UV.y, progress);
	}
	ALBEDO = color.rgb * a * (0.8 + 0.2 * sin(TIME * 20.0));
}
