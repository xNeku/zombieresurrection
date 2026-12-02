shader_type spatial;
render_mode specular_disabled;
// Zombis 3D con la animación guardada en texturas (VAT, ver tools/blender/bake_zombies.py). Cada vértice lee su
// posición y su normal en la fila del fotograma (columna = su índice, en UV2.x). Sin esqueleto: la tarjeta gráfica
// hace todo y el ZombieRenderer dibuja todos los zombis de un tipo de una vez (MultiMesh).
// Datos por zombi (INSTANCE_CUSTOM): x = fotograma actual, y = fotograma de la animación anterior,
// z = mezcla con la anterior (0 = solo la anterior, 1 = solo la actual),
// w = 4 * opacidad en décimas (morir: se deshace con tramado) + 2 si arde + destello (0..0.99).
// El tinte (élites) va en el material de cada tipo (`tint`).
// Mismo estilo de luz que world_lit (bandas de noche según `light_bands`).

global uniform float light_bands;
uniform sampler2D pos_hi : filter_nearest;
uniform sampler2D pos_lo : filter_nearest;
uniform sampler2D normals : filter_nearest;
// caja de las posiciones horneadas (en coordenadas de Blender: Z arriba)
uniform vec3 bounds_min;
uniform vec3 bounds_max;
uniform vec4 tint : source_color = vec4(1.0);

varying vec4 data;
varying float glow;

vec3 read_pos(int vertex, float frame) {
	ivec2 a = ivec2(vertex, int(floor(frame)));
	ivec2 b = ivec2(vertex, int(floor(frame)) + 1);
	vec3 pa = (texelFetch(pos_hi, a, 0).rgb * 65280.0 + texelFetch(pos_lo, a, 0).rgb * 255.0) / 65535.0;
	vec3 pb = (texelFetch(pos_hi, b, 0).rgb * 65280.0 + texelFetch(pos_lo, b, 0).rgb * 255.0) / 65535.0;
	vec3 p = mix(bounds_min, bounds_max, mix(pa, pb, fract(frame)));
	return vec3(p.x, p.z, -p.y); // Blender (Z arriba) -> Godot (Y arriba)
}

vec3 read_normal(int vertex, float frame) {
	vec3 n = texelFetch(normals, ivec2(vertex, int(floor(frame) + 0.5)), 0).rgb * 2.0 - 1.0;
	return vec3(n.x, n.z, -n.y);
}

void vertex() {
	data = INSTANCE_CUSTOM;
	glow = UV.x; // brillo propio (ojos), lo pone el horneador
	int id = int(UV2.x * float(textureSize(pos_hi, 0).x));
	vec3 p = read_pos(id, data.x);
	vec3 n = read_normal(id, data.x);
	if (data.z < 0.999) {
		p = mix(read_pos(id, data.y), p, data.z);
		n = mix(read_normal(id, data.y), n, data.z);
	}
	VERTEX = p;
	NORMAL = normalize(n);
}

void fragment() {
	float dither = fract(sin(dot(floor(FRAGCOORD.xy), vec2(12.9898, 78.233))) * 43758.5453);
	float tenths = floor(data.w / 4.0);
	float rest = data.w - tenths * 4.0;
	if (dither > tenths / 10.0) {
		discard;
	}
	float burning = step(1.5, rest);
	float flash = rest - burning * 2.0;
	vec3 c = COLOR.rgb * tint.rgb;
	c = mix(c, vec3(1.0, 0.45, 0.1), burning * 0.4);
	ALBEDO = mix(c, vec3(1.0, 0.95, 0.9), flash);
	EMISSION = COLOR.rgb * glow * 2.5 + vec3(1.0, 0.9, 0.8) * flash * 0.8
			+ vec3(1.0, 0.35, 0.05) * burning * (0.6 + 0.4 * sin(TIME * 23.0));
	ROUGHNESS = 1.0;
}

void light() {
	float amount = clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION;
	if (light_bands >= 1.0 && LIGHT_IS_DIRECTIONAL) {
		amount = floor(amount * light_bands + 0.5) / light_bands;
	}
	DIFFUSE_LIGHT += amount * LIGHT_COLOR / PI;
}
