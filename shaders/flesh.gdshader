shader_type spatial;

uniform vec3 base_color : source_color = vec3(0.012, 0.011, 0.013);
uniform float wetness = 0.4;

void fragment() {
	vec3 world = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float pore = fract(sin(dot(floor(world * 46.0), vec3(17.1, 9.2, 4.7))) * 43758.5);
	float blot = fract(sin(dot(floor(world * 5.5), vec3(3.3, 12.9, 8.1))) * 1900.0);
	float rib = smoothstep(0.42, 0.5, fract(world.y * 6.5 + world.x * 1.7));
	vec3 col = base_color * (0.62 + blot * 0.55);
	col *= mix(vec3(1.0), vec3(0.45, 0.42, 0.44), pore * 0.45);
	col = mix(col, col * vec3(1.35, 1.05, 1.0), rib * 0.18);
	ALBEDO = col;
	ROUGHNESS = mix(0.78, 0.22, wetness * (1.0 - pore * 0.65));
	METALLIC = 0.0;
}
