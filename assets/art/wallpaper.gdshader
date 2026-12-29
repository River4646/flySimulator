shader_type spatial;

uniform vec4 base_tint : source_color = vec4(0.79, 0.81, 0.80, 1.0);
uniform vec4 print_tint : source_color = vec4(0.52, 0.62, 0.62, 1.0);
varying vec3 room_position;
varying vec3 room_normal;

void vertex() {
	room_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	room_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	// World coordinates keep the wallpaper the same scale on all four walls.
	float horizontal = abs(room_normal.x) > 0.5 ? room_position.z : room_position.x;
	vec2 wall = vec2(horizontal, room_position.y);
	float column = floor(wall.x / 0.66);
	vec2 repeat_uv = fract(vec2(wall.x / 0.66, wall.y / 0.72 + 0.5 * mod(column, 2.0))) - 0.5;
	float diamond = abs(repeat_uv.x) * 1.08 + abs(repeat_uv.y);
	float aa = clamp(fwidth(diamond), 0.001, 0.026);
	float outline = 1.0 - smoothstep(0.014, 0.014 + aa, abs(diamond - 0.29));
	float dot_center = 1.0 - smoothstep(0.031, 0.047, length(repeat_uv));
	float seam = 1.0 - smoothstep(0.008, 0.02, abs(fract(wall.x / 1.32) - 0.5));
	vec2 grain_uv = wall * vec2(95.0, 87.0);
	float grain = sin(grain_uv.x) * sin(grain_uv.y) * (1.0 - smoothstep(0.35, 2.5, length(fwidth(grain_uv))));
	float print = 0.25 * outline + 0.34 * dot_center + 0.12 * seam;
	vec3 wallpaper = mix(base_tint.rgb, print_tint.rgb, print);
	bool paneled_wall = room_position.z < -7.95 || room_position.x > 9.95;
	ALBEDO = (paneled_wall && wall.y < 2.92 ? mix(base_tint.rgb, print_tint.rgb, 0.45) : wallpaper) * (0.98 + grain * 0.023);
	ROUGHNESS = 0.92;
}
