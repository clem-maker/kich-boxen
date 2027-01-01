shader_type spatial;
uniform float transparancy : hint_range(0.0, 1.0, 0.1);
uniform float wooble_speed = 3;
uniform float wooble_size = .5;
void vertex() {
	VERTEX.y *= 1. +(wooble_size*sin(TIME*wooble_speed));
}

void fragment() {
	ALPHA = transparancy;
}
