shader_type canvas_item;

uniform vec2 poly_min = vec2(0.0);
uniform vec2 poly_size = vec2(1.0);
uniform float progress : hint_range(0.0, 1.0) = 0.5;
uniform float edge_width : hint_range(0.0, 0.3) = 0.05;
uniform vec4 edge_color : source_color = vec4(1.0, 0.6, 0.1, 1.0);
uniform float noise_scale = 8.0;
varying vec2 local_uv;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x),
			mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	local_uv = (VERTEX - poly_min) / poly_size;
}

void fragment() {
	vec4 base = COLOR * texture(TEXTURE, UV);
	float n = vnoise(local_uv * noise_scale);
	float cut = progress * (1.0 + edge_width);
	if (n < cut - edge_width) {
		base.a = 0.0;
	} else if (n < cut) {
		base = vec4(edge_color.rgb, base.a);
	}
	COLOR = base;
}
