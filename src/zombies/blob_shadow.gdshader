shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// Sombra redonda bajo los sprites (los rectángulos no proyectan una sombra creíble).

uniform float strength : hint_range(0.0, 1.0) = 0.55;

void fragment() {
	float d = length(UV - 0.5) * 2.0;
	ALBEDO = vec3(0.0);
	ALPHA = strength * (1.0 - smoothstep(0.55, 1.0, d));
}
