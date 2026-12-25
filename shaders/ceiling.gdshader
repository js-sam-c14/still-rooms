shader_type spatial;

void fragment() {
	vec3 world = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 tile = fract(world.xz * 0.62);
	float line = max(step(0.94, tile.x), step(0.94, tile.y));
	vec3 tile_col = mix(vec3(0.32, 0.3, 0.26), vec3(0.18, 0.17, 0.15), line);
	float stain = fract(sin(dot(floor(world.xz * 0.62), vec2(9.2, 4.7))) * 200.0);
	tile_col *= 0.88 + stain * 0.1;
	ALBEDO = tile_col;
	ROUGHNESS = 0.9;
}
