shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Niebla pegada al suelo: varias capas planas (GroundFog) con ruido que se mueve en coordenadas del mundo
// (no "nada" con la cámara). Se nota más lejos del jugador y en las zonas oscuras.

uniform vec4 fog_color : source_color = vec4(0.22, 0.2, 0.24, 1.0);
uniform float density : hint_range(0.0, 1.0) = 0.35;
uniform float scale = 0.08;
uniform vec2 wind = vec2(0.4, 0.15);
// Hueco alrededor de los jugadores (m).
uniform float clear_radius = 3.0;
global uniform vec3 occlusion_point;

varying vec3 world_pos;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz * scale + wind * TIME * scale;
	float n = noise(p) * 0.55 + noise(p * 2.3 - wind * TIME * 0.1) * 0.3 + noise(p * 5.1) * 0.15;
	float around = smoothstep(clear_radius * 0.4, clear_radius * 1.6, distance(world_pos.xz, occlusion_point.xz));
	float a = smoothstep(0.35, 0.85, n) * density * mix(0.35, 1.0, around);
	// bandas de transparencia (como el pixel art: pocos niveles)
	a = floor(a * 6.0 + 0.5) / 6.0;
	ALBEDO = fog_color.rgb;
	ALPHA = a;
}
