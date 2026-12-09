shader_type spatial;
//@RENDER_MODE
// Default lit shader with SPS deformation. SpsMaterials builds variants of this
// file by replacing the two //@ marker lines (cull mode and alpha handling),
// because Godot cannot switch those with uniforms. Opaque by default.

#include "res://addons/zetra_blue/sps/shaders/sps_deform.gdshaderinc"

uniform vec4 albedo_color : source_color = vec4(1.0);
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 uv1_scale = vec3(1.0, 1.0, 1.0);
uniform vec3 uv1_offset = vec3(0.0);

uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform float roughness : hint_range(0.0, 1.0) = 0.7;

uniform bool use_normal_map = false;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float normal_scale : hint_range(-4.0, 4.0) = 1.0;

uniform bool use_emission = false;
uniform vec4 emission_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform sampler2D emission_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform float emission_energy = 1.0;

uniform float alpha_scissor : hint_range(0.0, 1.0) = 0.5;


void vertex() {
	sps_apply(VERTEX, NORMAL);
}

void fragment() {
	vec2 uv = UV * uv1_scale.xy + uv1_offset.xy;
	vec4 albedo = albedo_color * texture(albedo_texture, uv);
	ALBEDO = albedo.rgb;
	METALLIC = metallic;
	ROUGHNESS = roughness;

	if (use_normal_map) {
		NORMAL_MAP = texture(normal_texture, uv).rgb;
		NORMAL_MAP_DEPTH = normal_scale;
	}
	if (use_emission) {
		EMISSION = (emission_color.rgb * texture(emission_texture, uv).rgb) * emission_energy;
	}
	//@ALPHA_CODE
}
