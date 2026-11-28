shader_type canvas_item;

uniform sampler2D screen : hint_screen_texture, filter_nearest, repeat_disable;
uniform float shades = 20.0;
uniform float dither = 1.0;
//looks good as it is now
const float pattern[16] = float[16](
	0.0, 8.0, 2.0, 10.0,
	12.0, 4.0, 14.0, 6.0,
	3.0, 11.0, 1.0, 9.0,
	15.0, 7.0, 13.0, 5.0);

void fragment() {
	vec3 colour = texture(screen, SCREEN_UV).rgb;
	ivec2 p = ivec2(FRAGCOORD.xy) % 4;
	float nudge = (pattern[p.x + p.y * 4] / 16.0 - 0.5) * dither;
	colour = floor(colour * shades + nudge + 0.5) / shades;
	COLOR = vec4(colour, 1.0);
}