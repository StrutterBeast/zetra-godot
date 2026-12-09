shader_type canvas_item;

uniform vec2 poly_min = vec2(0.0);
uniform vec2 poly_size = vec2(1.0);
uniform float amplitude = 6.0;
uniform float frequency = 3.0;
uniform float speed = 2.0;
varying vec2 local_uv;

void vertex() {
	local_uv = (VERTEX - poly_min) / poly_size;
	// Bottom of the polygon sways, top stays anchored.
	VERTEX.x += sin(local_uv.y * frequency * 6.2831 + TIME * speed) * amplitude * local_uv.y;
	VERTEX.y += cos(local_uv.x * frequency * 6.2831 + TIME * speed) * amplitude * 0.5 * local_uv.y;
}

void fragment() {
	COLOR *= texture(TEXTURE, UV);
}
