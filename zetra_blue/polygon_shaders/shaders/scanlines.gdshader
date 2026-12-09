shader_type canvas_item;

uniform vec2 poly_min = vec2(0.0);
uniform vec2 poly_size = vec2(1.0);
uniform float line_count = 30.0;
uniform float scroll_speed = 0.2;
uniform float intensity : hint_range(0.0, 1.0) = 0.4;
uniform vec4 glow_color : source_color = vec4(0.4, 0.9, 1.0, 1.0);
varying vec2 local_uv;

void vertex() {
	local_uv = (VERTEX - poly_min) / poly_size;
}

void fragment() {
	vec4 base = COLOR * texture(TEXTURE, UV);
	float line = 0.5 + 0.5 * sin((local_uv.y + TIME * scroll_speed) * line_count * 6.2831);
	base.rgb = mix(base.rgb, glow_color.rgb, line * intensity);
	base.a *= 1.0 - (1.0 - line) * intensity * 0.5;
	COLOR = base;
}
