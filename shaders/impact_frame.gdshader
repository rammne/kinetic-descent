shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_nearest;
uniform float strength : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec4 screen_col = texture(screen_texture, SCREEN_UV);
	float lum = dot(screen_col.rgb, vec3(0.299, 0.587, 0.114));
	float inv = 1.0 - lum;
	float bw = smoothstep(0.32, 0.68, inv);
	vec3 impact_rgb = vec3(bw);
	COLOR = vec4(mix(screen_col.rgb, impact_rgb, strength), 1.0);
}
