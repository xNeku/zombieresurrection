shader_type spatial;
render_mode unshaded, cull_disabled, world_vertex_coords, shadows_disabled;
// Partículas planas del Gore (gotas, chispas, polvo, ascuas): cuadrado de cara a la cámara con el color de la
// instancia; se desvanecen con tramado (sin transparencias: barato y sin problemas de orden).

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float s = length(MODEL_MATRIX[1].xyz);
	vec2 local = (inverse(mat3(MODEL_MATRIX)) * (VERTEX - origin)).xy * s;
	VERTEX = origin + INV_VIEW_MATRIX[0].xyz * local.x + INV_VIEW_MATRIX[1].xyz * local.y;
}

void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float dither = fract(sin(dot(floor(FRAGCOORD.xy), vec2(12.9898, 78.233))) * 43758.5453);
	if (d > 1.0 || dither > COLOR.a) {
		discard;
	}
	ALBEDO = COLOR.rgb;
}
