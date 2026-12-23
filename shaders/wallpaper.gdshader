shader_type spatial;

uniform float shift = 0.0;

void fragment() {
	vec3 world = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 paper = vec3(0.8, 0.68, 0.3) + vec3(shift, shift * 0.4, -shift);
	float seam = smoothstep(0.46, 0.5, fract((world.x + world.z) * 0.72));
	paper = mix(paper, paper * vec3(0.78, 0.74, 0.66), seam);
	if (world.y < 0.18) {
		paper = vec3(0.4, 0.29, 0.13);
	} else if (world.y > 2.72 && world.y < 2.8) {
		paper = vec3(0.55, 0.44, 0.2);
	}
	float grime = fract(sin(dot(floor(world.xz * 2.4), vec2(12.9, 78.2))) * 43758.5);
	paper *= 0.93 + grime * 0.09;
	ALBEDO = paper;
	ROUGHNESS = 0.92;
	METALLIC = 0.0;
}
