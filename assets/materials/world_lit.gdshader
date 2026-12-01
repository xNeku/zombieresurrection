shader_type spatial;
render_mode specular_disabled;
// Material de TODO el juego (lo pone el script de importación y los materiales hechos a mano).
// Luz suave (lambert) o por bandas según el ajuste global `light_bands` (0 = suave, 4 = cuatro bandas; solo la luz
// del sol/la luna, las antorchas y los hechizos siempre suaves):
// lo cambia el ciclo de día y noche (de día suave, de noche por bandas, como eligió el dueño en el Look Lab).

global uniform float light_bands;
// Dónde está el jugador local (lo pone la cámara): lo que lo tape (montañas) se recorta alrededor de él.
global uniform vec3 occlusion_point;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform sampler2D albedo_texture : source_color, filter_nearest_mipmap, hint_default_white;
// Multiplica por el color de cada vértice (el terreno generado pinta así sus biomas).
uniform bool use_vertex_color = false;
// Desgaste pintado en Blender en los colores por vértice (tools/blender/make_clothes.py):
// R = mugre, G = sangre, B = dibujo de cuadros. Así una prenda vale limpia o ensangrentada.
uniform bool use_wear_mask = false;
uniform float grime_amount : hint_range(0.0, 1.0) = 0.5;
uniform float blood_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 blood_color : source_color = vec4(0.32, 0.02, 0.02, 1.0);
// Color de las rayas de los cuadros (franela); con alfa 0 no hay cuadros.
uniform vec4 pattern_color : source_color = vec4(0.1, 0.08, 0.06, 0.0);
// Brillo propio (ojos de zombi, lava, runas): se suma sin luz.
uniform vec4 emission_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy = 0.0;
// Manchas en coordenadas del mundo (suelos y paredes sin textura): mezcla hacia `noise_color`.
uniform float noise_amount : hint_range(0.0, 1.0) = 0.0;
uniform float noise_scale = 0.6;
uniform vec4 noise_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
// Recortar este material cuando tapa al jugador (terreno y montañas).
uniform bool occlusion_cutout = false;
// Radio (m) del recorte alrededor del jugador, visto desde la cámara.
uniform float occlusion_radius = 4.5;

varying vec3 world_position;

float hash3(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

float value_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), f.x), mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x), mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (occlusion_cutout) {
		// hacia la cámara (en ortográfica, la misma dirección para toda la pantalla)
		vec3 to_camera = INV_VIEW_MATRIX[2].xyz;
		vec3 rel = world_position - occlusion_point;
		float in_front = dot(rel, to_camera);
		float side = length(rel - to_camera * in_front);
		// solo de los pies hacia arriba en pantalla: por debajo, la montaña sigue tapando el vacío que hay bajo ella
		float above_feet = dot(rel, INV_VIEW_MATRIX[1].xyz);
		if (in_front > 1.5 && world_position.y > occlusion_point.y + 1.0 && side < occlusion_radius && above_feet > 0.0) {
			discard;
		}
	}
	vec4 c = texture(albedo_texture, UV) * albedo_color;
	if (use_vertex_color) {
		c *= COLOR;
	}
	if (noise_amount > 0.0) {
		vec3 q = world_position * noise_scale;
		float n = value_noise(q) * 0.6 + value_noise(q * 3.1) * 0.3 + hash3(floor(q * 12.0)) * 0.1;
		c.rgb = mix(c.rgb, noise_color.rgb, smoothstep(0.35, 0.8, n) * noise_amount);
	}
	if (use_wear_mask) {
		c.rgb = mix(c.rgb, pattern_color.rgb, COLOR.b * pattern_color.a);
		c.rgb *= 1.0 - COLOR.r * grime_amount * 0.6;
		float blood = smoothstep(0.35, 0.55, COLOR.g * blood_amount * 1.6);
		c.rgb = mix(c.rgb, blood_color.rgb, blood);
	}
	EMISSION = emission_color.rgb * emission_energy;
	ALBEDO = c.rgb;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ROUGHNESS = 1.0;
}

void light() {
	float amount = clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION;
	// las bandas solo para el sol/la luna: antorchas y hechizos siempre con luz suave
	if (light_bands >= 1.0 && LIGHT_IS_DIRECTIONAL) {
		amount = floor(amount * light_bands + 0.5) / light_bands;
	}
	DIFFUSE_LIGHT += amount * LIGHT_COLOR / PI;
}
