shader_type spatial;

void fragment() {
	vec3 world = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 tile = fract(world.xz * 0.62);
	float line = max(step(0.94, tile.x), step(0.94, tile.y));
	vec3 tile_col = mix(vec3(0.88, 0.86, 0.76), vec3(0.58, 0.55, 0.46), line);
	float stain = fract(sin(dot(floor(world.xz * 0.62), vec2(9.2, 4.7))) * 200.0);
	tile_col *= 0.9 + stain * 0.12;
	ALBEDO = tile_col;
	ROUGHNESS = 0.84;
}
