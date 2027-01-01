shader_type spatial;
uniform float transparancy : hint_range(0.0, 1.0, 0.1);
uniform vec3 emmision_color : source_color;
uniform float emmision_strength = 0;
uniform float wooble_speed = 12;
uniform float wooble_size = .05;
uniform vec3 body_color : source_color;
uniform bool is_dead;
void vertex() {
	VERTEX.y *= 1. +(wooble_size*sin(TIME*wooble_speed));
}

void fragment() {
	ALBEDO = body_color;
	ALPHA = transparancy;
	EMISSION = emmision_color * emmision_strength;
}
