shader_type spatial;
render_mode specular_disabled, depth_draw_opaque, cull_disabled, shadows_disabled;
// Mancha de sangre del Gore en el suelo: forma de salpicadura hecha con ruido (cada una distinta por su semilla,
// INSTANCE_CUSTOM.x). INSTANCE_CUSTOM.y = 1 para los charcos grandes (más redondos y oscuros).

uniform vec4 blood : source_color = vec4(0.32, 0.02, 0.02, 1.0);
uniform vec4 dark : source_color = vec4(0.14, 0.01, 0.01, 1.0);

varying vec2 info;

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
	info = INSTANCE_CUSTOM.xy;
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float seed = info.x;
	float angle = atan(p.y, p.x);
	// borde irregular + gotitas alrededor
	float edge = 0.55 + 0.25 * noise(vec2(angle * 2.5 + seed, seed)) + 0.15 * noise(p * 6.0 + seed);
	edge = mix(edge, 0.8 + 0.1 * noise(p * 3.0 + seed), info.y);
	float r = length(p);
	float drops = step(0.82, noise(p * 9.0 + seed * 3.0)) * step(r, 0.95);
	if (r > edge && drops < 0.5) {
		discard;
	}
	ALBEDO = mix(blood.rgb, dark.rgb, clamp(info.y * 0.6 + noise(p * 4.0 + seed) * 0.5, 0.0, 1.0));
	ROUGHNESS = 0.3;
}

void light() {
	DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI;
}
