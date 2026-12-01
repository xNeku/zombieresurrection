shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;
// Skin de las armas forjadas (capa encima del arma, `material_overlay`): vetas de lava que corren por el metal,
// con runas que laten. En coordenadas del propio modelo, así las vetas van pegadas al arma.

uniform vec4 vein_color : source_color = vec4(1.0, 0.35, 0.05, 1.0);
uniform vec4 glow_color : source_color = vec4(0.55, 0.05, 0.25, 1.0);
uniform float scale = 22.0;
uniform float speed = 1.2;

varying vec3 local_pos;

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	vec3 p = local_pos * scale + vec3(0.0, 0.0, -TIME * speed);
	float n = noise(p) * 0.65 + noise(p * 2.3) * 0.35;
	float vein = 1.0 - smoothstep(0.0, 0.06, abs(n - 0.5));
	float pulse = 0.6 + 0.4 * sin(TIME * 4.0 + local_pos.z * 30.0);
	ALBEDO = vein_color.rgb * vein * 2.2 * pulse + glow_color.rgb * 0.25;
}
