shader_type spatial;
render_mode cull_back;

uniform sampler2D albedo_texture : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform vec4 shadow_color : source_color = vec4(0.6, 0.55, 0.7, 1.0);
uniform float shade_edge : hint_range(0.0, 1.0) = 0.5;
uniform float shade_softness : hint_range(0.0, 0.5) = 0.04;

void fragment() {
	vec4 tex = texture(albedo_texture, UV) * albedo_color;
	ALBEDO = tex.rgb;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	// Two-tone cel shading: lit side vs. tinted shadow side.
	float ndl = dot(NORMAL, LIGHT) * 0.5 + 0.5;
	float band = smoothstep(shade_edge - shade_softness, shade_edge + shade_softness, ndl);
	vec3 tint = mix(shadow_color.rgb, vec3(1.0), band);
	DIFFUSE_LIGHT += tint * LIGHT_COLOR * ATTENUATION;
}
