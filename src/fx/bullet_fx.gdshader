shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// Trazos de bala: color de vértice, brillante (pasa del 1 para el resplandor).

void fragment() {
	ALBEDO = COLOR.rgb * 2.5;
}
