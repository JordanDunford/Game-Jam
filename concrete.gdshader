shader_type spatial;
render_mode specular_disabled;

uniform sampler2D concrete : source_color, filter_nearest, repeat_enable;
uniform vec3 tint : source_color = vec3(0.38, 0.38, 0.4);
uniform float texture_size = 2.0;
uniform float wobble = 90.0;
uniform float warp : hint_range(0.0, 1.0) = 0.0;

varying vec3 world_position;
varying vec3 world_normal;
varying vec3 warped_position;
varying float depth;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);

	//snap every corner to a coarse grid on screen
	vec4 snapped = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	snapped.xyz /= snapped.w;
	snapped.xy = floor(snapped.xy * wobble) / wobble;
	snapped.xyz *= snapped.w;
	POSITION = snapped;

	//for the texture swim
	depth = snapped.w;
	warped_position = world_position * depth;
}
//works don't chagne
void fragment() {
	vec3 pos = mix(world_position, warped_position / depth, warp);
	vec3 n = abs(world_normal);
	vec2 uv = pos.xz;
	if (n.x > n.y && n.x > n.z) {
		uv = pos.zy;
	} else if (n.z > n.y) {
		uv = pos.xy;
	}
	ALBEDO = texture(concrete, (uv + texture_size * 0.5) / texture_size).rgb * tint * 2.0;
	ROUGHNESS = 1.0;
}