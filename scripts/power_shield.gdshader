shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled;

// A staggered honeycomb, faded towards the poles and the center of the view.
void fragment() {
	vec2 cell = vec2(1.0, 1.73205);
	vec2 uv = UV * vec2(24.0, 12.0);
	vec2 a = mod(uv, cell) - cell * 0.5;
	vec2 b = mod(uv + cell * 0.5, cell) - cell * 0.5;
	vec2 p = abs(dot(a,a) < dot(b,b) ? a : b);
	float edge = max(p.x, dot(p, vec2(0.5, 0.866025)));
	float line = smoothstep(0.46, 0.50, edge) * sin(UV.y * PI);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.4);
	float pulse = 0.5 + 0.5 * cos(uv.y * 1.5 + TIME * 3.0);
	ALBEDO = mix(vec3(0.025, 0.35, 1.0), vec3(0.6, 1.0, 1.5), rim + line * 0.24);
	ALPHA = 0.06 + rim * 0.62 + line * (0.08 + 0.14 * pulse);
}
