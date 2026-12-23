shader_type canvas_item;
render_mode unshaded;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;

void fragment() {
	vec2 uv = SCREEN_UV;
	float wobble = sin(uv.y * 8.0 + TIME * 1.7) * 0.0008;
	uv.x += wobble;
	float chroma = 0.0022;
	float r = texture(screen_texture, uv + vec2(chroma, 0.0)).r;
	float g = texture(screen_texture, uv).g;
	float b = texture(screen_texture, uv - vec2(chroma, 0.001)).b;
	vec3 col = vec3(r, g, b);
	float scan = sin(uv.y / SCREEN_PIXEL_SIZE.y * 1.35 + TIME * 8.0);
	col += scan * 0.028;
	float band = smoothstep(0.0, 0.08, fract(uv.y * 0.35 - TIME * 0.04)) * 0.04;
	col += band;
	float grain = fract(sin(dot(uv + fract(TIME * 13.0), vec2(12.9898, 78.233))) * 43758.5453);
	col += (grain - 0.5) * 0.07;
	float vig = smoothstep(0.98, 0.38, length((uv - 0.5) * vec2(1.2, 1.05)));
	col *= mix(0.28, 1.0, vig);
	col = mix(col, col * vec3(0.9, 1.02, 0.86), 0.28);
	COLOR = vec4(col, 1.0);
}
