shader_type spatial;
render_mode unshaded, cull_disabled;
// Lava: costra oscura con grietas brillantes que se mueven despacio y laten. Brilla sola (sin luz).

uniform vec4 hot : source_color = vec4(1.0, 0.45, 0.08, 1.0);
uniform vec4 core : source_color = vec4(1.0, 0.85, 0.4, 1.0);
uniform vec4 crust : source_color = vec4(0.12, 0.03, 0.02, 1.0);
uniform float scale = 0.7;
uniform float energy = 2.2;
// Borde irregular (0 = rectángulo).
uniform float ragged = 0.35;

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
	vec2 p = world_pos.xz * scale;
	vec2 e = abs(UV - 0.5) * 2.0;
	float border = max(e.x, e.y);
	if (border > 1.0 - ragged * noise(p * 1.7)) {
		discard;
	}
	float n = noise(p + vec2(TIME * 0.05, TIME * 0.03)) * 0.6 + noise(p * 2.7 - TIME * 0.08) * 0.4;
	float cracks = 1.0 - smoothstep(0.0, 0.12, abs(n - 0.5));
	float pulse = 0.8 + 0.2 * sin(TIME * 2.0 + p.x);
	vec3 c = mix(crust.rgb, hot.rgb * energy * pulse, smoothstep(0.35, 0.9, n));
	c = mix(c, core.rgb * energy * 1.3, cracks * 0.8);
	c = floor(c * 8.0 + 0.5) / 8.0;
	ALBEDO = c;
}
