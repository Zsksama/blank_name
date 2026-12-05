shader_type canvas_item;

uniform vec2 frame_origin;
uniform float wind_time;
uniform float wind_strength;

varying vec2 art_point;
varying vec4 art_tint;

void vertex() {
	art_point = VERTEX + vec2(32.0);
	art_tint = COLOR;
}

void fragment() {
	// The existing 64px frames include the sail, flag and hull. Move only the
	// fabric above its attachment points so the deck and its hitboxes stay put.
	float sail = (1.0 - smoothstep(29.0, 33.0, art_point.x))
		* (1.0 - smoothstep(32.0, 41.0, art_point.y));
	float flag = smoothstep(48.0, 59.0, art_point.x)
		* (1.0 - smoothstep(24.0, 29.0, art_point.y));
	vec2 fabric_motion = vec2(
		sin(wind_time * 5.0 - art_point.y * 0.14) * sail,
		sin(wind_time * 7.5 - art_point.x * 0.27) * flag * 1.7
	);
	vec2 pixel = clamp(art_point - fabric_motion * wind_strength, vec2(0.5), vec2(63.5));
	COLOR = texture(TEXTURE, (frame_origin + pixel) * TEXTURE_PIXEL_SIZE) * art_tint;
}
