shader_type canvas_item;
render_mode unshaded;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;

uniform float threat = 0.0;
uniform float rage = 0.0;

void fragment() {
	float stress = clamp(threat + rage * 0.55, 0.0, 1.0);
	vec2 centered = SCREEN_UV * 2.0 - 1.0;
	float r2 = dot(centered, centered);
	centered *= 1.0 + r2 * (0.055 + stress * 0.04) + r2 * r2 * 0.02;
	vec2 uv = centered * 0.5 + 0.5;
	uv = clamp(uv, vec2(0.001), vec2(0.999));
	float wobble = sin(uv.y * 8.0 + TIME * 1.7) * (0.0014 + stress * 0.0025);
	uv.x += wobble;
	float chroma = 0.0022 + stress * 0.005;
	float r = texture(screen_texture, uv + vec2(chroma, 0.0)).r;
	float g = texture(screen_texture, uv).g;
	float b = texture(screen_texture, uv - vec2(chroma, 0.001)).b;
	vec3 col = vec3(r, g, b);
	float scan = sin(uv.y / SCREEN_PIXEL_SIZE.y * 1.35 + TIME * 8.0);
	col += scan * (0.028 + stress * 0.02);
	float band = smoothstep(0.0, 0.08, fract(uv.y * 0.35 - TIME * 0.04)) * (0.04 + stress * 0.05);
	col += band;
	float grain = fract(sin(dot(uv + fract(TIME * 13.0), vec2(12.9898, 78.233))) * 43758.5453);
	col += (grain - 0.5) * (0.07 + stress * 0.09);
	float vig = smoothstep(0.98, 0.38 - stress * 0.08, length((uv - 0.5) * vec2(1.2, 1.05)));
	col *= mix(0.28 - stress * 0.1, 1.0, vig);
	col = mix(col, col * vec3(0.9, 1.02, 0.86), 0.28);
	col = mix(col, col * vec3(1.05, 0.62, 0.5), stress * 0.38);
	COLOR = vec4(col, 1.0);
}
