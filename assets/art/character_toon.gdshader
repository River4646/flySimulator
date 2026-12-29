shader_type spatial;
render_mode cull_disabled, specular_disabled;
// 001C Compatibility adapter for the imported MToon texture atlas.
// Keep base/shade textures, alpha cutout and vertex skinning; no spring animation.
uniform sampler2D base_texture : source_color, filter_linear_mipmap;
uniform sampler2D shade_texture : source_color, filter_linear_mipmap;
uniform vec4 base_color : source_color = vec4(1.0);
uniform float cutoff = 0.5;
varying vec3 shade_ratio;

void fragment() {
	vec4 base = texture(base_texture, UV) * base_color;
	if (base.a < cutoff) { discard; }
	ALBEDO = base.rgb;
	shade_ratio = clamp(texture(shade_texture, UV).rgb / max(base.rgb, vec3(0.001)), vec3(0.45), vec3(1.0));
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	float band = smoothstep(-0.12, 0.32, dot(NORMAL, LIGHT));
	DIFFUSE_LIGHT += mix(shade_ratio * 0.52, vec3(1.0), band) * LIGHT_COLOR * ATTENUATION / PI;
}
