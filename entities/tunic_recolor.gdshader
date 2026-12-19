shader_type canvas_item;
// Troca a cor da roupa (túnica mostarda) do explorador pela cor escolhida,
// mantendo luz e sombra. Pele e cabelo têm saturação menor e ficam iguais.
uniform vec3 target_hsv = vec3(0.1, 0.74, 0.70);

vec3 rgb2hsv(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	float e = 1.0e-10;
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}

vec3 hsv2rgb(vec3 c) {
	vec4 K = vec4(1.0, 2.0 / 3.0, 1.0 / 3.0, 3.0);
	vec3 p = abs(fract(c.xxx + K.xyz) * 6.0 - K.www);
	return c.z * mix(K.xxx, clamp(p - K.xxx, 0.0, 1.0), c.y);
}

void fragment() {
	vec4 c = COLOR; // no Godot 4 já vem textura x modulate
	vec3 h = rgb2hsv(c.rgb);
	if (h.x > 0.055 && h.x < 0.145 && h.y > 0.62 && h.z < 0.83 && h.z > 0.15) {
		float k = smoothstep(0.62, 0.68, h.y);
		vec3 n = hsv2rgb(vec3(target_hsv.x, clamp(h.y * target_hsv.y / 0.74, 0.0, 1.0), clamp(h.z * target_hsv.z / 0.70, 0.0, 1.0)));
		c.rgb = mix(c.rgb, n, k);
	}
	COLOR = c;
}
