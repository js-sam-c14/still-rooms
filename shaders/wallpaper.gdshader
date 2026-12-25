shader_type spatial;

uniform float shift = 0.0;

void fragment() {
	vec3 world = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 paper = vec3(0.34, 0.29, 0.18) + vec3(shift, shift * 0.35, -shift);
	float seam = smoothstep(0.46, 0.5, fract((world.x + world.z) * 0.72));
	paper = mix(paper, paper * vec3(0.72, 0.7, 0.64), seam);
	if (world.y < 0.18) {
		paper = vec3(0.18, 0.13, 0.08);
	} else if (world.y > 2.72 && world.y < 2.8) {
		paper = vec3(0.26, 0.21, 0.12);
	}
	float grime = fract(sin(dot(floor(world.xz * 2.4), vec2(12.9, 78.2))) * 43758.5);
	paper *= 0.86 + grime * 0.08;
	ALBEDO = paper;
	ROUGHNESS = 0.94;
	METALLIC = 0.0;
}
