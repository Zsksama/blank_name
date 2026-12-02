shader_type canvas_item;
render_mode unshaded;

uniform vec2 travel;
uniform vec4 far_cloud : source_color;
uniform vec4 near_cloud : source_color;
uniform float cloud_height;
uniform float cloud_density;

float cloud_lobe(vec2 p, vec2 radius) {
	vec2 q = p / radius;
	return 1.0 - smoothstep(0.76, 1.0, dot(q, q));
}

vec4 cloud_layer(vec2 uv, float count, float height, float thickness, vec4 tint) {
	float column = uv.x * count;
	float index = mod(floor(column), count);
	float variation = cos(index * 2.3);
	vec2 p = vec2(fract(column) - 0.5, (uv.y - height) / thickness);
	p.y += 0.14 * variation + 0.04 * sin(p.x * 18.0 + variation);
	p.x /= 1.0 + 0.10 * variation;

	float body = cloud_lobe(p - vec2(0.0, 0.16), vec2(0.43, 0.36));
	body = max(body, cloud_lobe(p + vec2(0.15, 0.04), vec2(0.22, 0.45)));
	body = max(body, cloud_lobe(p - vec2(0.035, -0.17), vec2(0.21, 0.48)));
	body = max(body, cloud_lobe(p - vec2(0.21, 0.01), vec2(0.20, 0.34)));
	float shade = mix(1.0, 0.71, smoothstep(-0.37, 0.45, p.y));
	return vec4(tint.rgb * shade, tint.a * body);
}

void fragment() {
	// A coarse grid matches the silhouettes in the pixel-art battle scene.
	vec2 p = floor(UV * vec2(480.0, 56.0)) / vec2(480.0, 56.0);
	vec4 far_color = cloud_layer(p - vec2(travel.x + 0.17, 0.0), 3.0,
		cloud_height - 0.19, 0.19 * cloud_density, far_cloud);
	vec4 near_color = cloud_layer(p - vec2(travel.y + 0.51, 0.0), 2.0,
		cloud_height, 0.28 * cloud_density, near_cloud);
	float far_alpha = far_color.a * (1.0 - near_color.a);
	float alpha = near_color.a + far_alpha;
	COLOR = vec4((near_color.rgb * near_color.a + far_color.rgb * far_alpha) / max(alpha, 0.001), alpha);
}
