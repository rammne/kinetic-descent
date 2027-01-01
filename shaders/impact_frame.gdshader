shader_type canvas_item;
// Two-tone impact frame: silhouettes plus ink speed lines converging on the hit.

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_nearest;
uniform vec2 focus = vec2(0.5);
uniform float aspect = 1.7778;
uniform float line_seed = 0.0;
uniform bool inverted = true;
uniform vec4 paper : source_color = vec4(1.0);
uniform vec4 ink : source_color = vec4(0.02, 0.027, 0.043, 1.0);

float hash(float n) {
	return fract(sin(n * 12.9898 + line_seed * 78.233) * 43758.5453);
}

void fragment() {
	float lum = dot(texture(screen_texture, SCREEN_UV).rgb, vec3(0.299, 0.587, 0.114));
	float subject = step(0.31, lum);

	vec2 from_focus = (SCREEN_UV - focus) * vec2(aspect, 1.0);
	float sector = (atan(from_focus.y, from_focus.x) / 6.2831853 + 0.5) * 84.0;
	float cell = floor(sector);
	float across = abs(fract(sector) - 0.5) * 2.0;
	// Each line starts at its own distance and widens toward the screen edge.
	float start = mix(0.2, 0.62, hash(cell));
	float width = clamp((length(from_focus) - start) * 1.5, 0.0, 0.92) * step(0.42, hash(cell + 31.0));
	subject = max(subject, step(across, width));

	float lit = inverted ? 1.0 - subject : subject;
	COLOR = vec4(mix(ink.rgb, paper.rgb, lit), 1.0);
}
