shader_type spatial;
render_mode specular_disabled, cull_disabled, world_vertex_coords;
// Sprites de zombi (MultiMesh del ZombieRenderer): un rectángulo de cara a la cámara, apoyado en los pies,
// que enseña un fotograma de la hoja horneada. Datos por zombi (INSTANCE_CUSTOM):
//   x = celda de la hoja, y = destello blanco (golpe), z = opacidad (morir), w = hundido en el suelo (salir)
// El color por instancia (COLOR) tiñe (élites).

uniform sampler2D sheet : source_color, filter_nearest;
// columnas y filas de la hoja
uniform vec2 grid = vec2(8.0, 80.0);
// tamaño del fotograma en metros
uniform vec2 frame_meters = vec2(2.0, 2.25);
// dónde están los pies en el fotograma (0 arriba, 1 abajo)
uniform float feet_v = 0.9;

varying vec4 data;
varying vec4 tint;
varying float sink_v;

void vertex() {
	data = INSTANCE_CUSTOM;
	tint = COLOR;
	vec3 origin = MODEL_MATRIX[3].xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	// el QuadMesh va de -0.5 a 0.5: lo pasamos a "por encima de los pies"
	vec2 local = (VERTEX - origin).xy / s;
	float above_feet = (local.y + 0.5) - (1.0 - feet_v);
	float sink = data.w * frame_meters.y * feet_v;
	VERTEX = origin + right * local.x * frame_meters.x * s + up * (above_feet * frame_meters.y * s - sink);
	NORMAL = INV_VIEW_MATRIX[2].xyz;
	sink_v = sink / (frame_meters.y * s);
	float cell = data.x;
	vec2 cr = vec2(mod(cell, grid.x), floor(cell / grid.x));
	UV = (cr + UV) / grid;
}

void fragment() {
	vec4 c = texture(sheet, UV);
	// al salir del suelo, lo que está bajo tierra no se ve
	if (c.a < 0.5 || (1.0 - fract(UV.y * grid.y)) < (1.0 - feet_v) + sink_v) {
		discard;
	}
	// desvanecerse con tramado (sigue siendo opaco: barato y sin problemas de orden)
	float dither = fract(sin(dot(floor(FRAGCOORD.xy), vec2(12.9898, 78.233))) * 43758.5453);
	if (dither > data.z) {
		discard;
	}
	// alfa del color de instancia = 1 - ardiendo (fuego): se tiñe de naranja y brilla con parpadeo
	float burn = 1.0 - tint.a;
	ALBEDO = mix(mix(c.rgb * tint.rgb, vec3(1.0, 0.45, 0.1), burn * 0.45), vec3(1.0, 0.95, 0.9), data.y);
	EMISSION = vec3(1.0, 0.9, 0.8) * data.y * 0.8 + vec3(1.0, 0.35, 0.05) * burn * (0.7 + 0.5 * sin(TIME * 23.0 + data.x));
}

void light() {
	float amount = (0.55 + 0.45 * clamp(dot(NORMAL, LIGHT), 0.0, 1.0)) * ATTENUATION;
	DIFFUSE_LIGHT += amount * LIGHT_COLOR / PI;
}
