shader_type spatial;

uniform vec3 tint = vec3(1.0);

void fragment() {
	vec3 world = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 cell = floor(world.xz * 1.6);
	float n = fract(sin(dot(cell, vec2(19.1, 73.4))) * 1400.0);
	vec3 pile = vec3(0.46, 0.34, 0.15) * (0.82 + n * 0.28);
	float worn = smoothstep(0.72, 0.95, fract(sin(dot(world.xz, vec2(3.1, 8.7))) * 90.0));
	pile = mix(pile, pile * vec3(0.7, 0.62, 0.45), worn * 0.35);
	ALBEDO = pile * tint;
	ROUGHNESS = 1.0;
}