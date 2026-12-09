shader_type canvas_item;

uniform vec2 poly_min = vec2(0.0);
uniform vec2 poly_size = vec2(1.0);
uniform vec4 color_a : source_color = vec4(1.0, 0.3, 0.4, 1.0);
uniform vec4 color_b : source_color = vec4(0.3, 0.4, 1.0, 1.0);
uniform float angle_degrees : hint_range(0.0, 360.0) = 90.0;
uniform float scroll_speed = 0.0;
varying vec2 local_uv;

void vertex() {
	local_uv = (VERTEX - poly_min) / poly_size;
}

void fragment() {
	vec2 dir = vec2(cos(radians(angle_degrees)), sin(radians(angle_degrees)));
	float t = dot(local_uv - 0.5, dir) + 0.5 + TIME * scroll_speed;
	t = scroll_speed != 0.0 ? abs(fract(t * 0.5) * 2.0 - 1.0) : clamp(t, 0.0, 1.0);
	COLOR *= texture(TEXTURE, UV) * mix(color_a, color_b, t);
}
