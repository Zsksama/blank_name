uniform vec4 weather_tint : source_color = vec4(1.0);
// Saturation, brightness, contrast.
uniform vec3 weather_adjust = vec3(1.0);

vec3 grade_weather(vec3 color) {
	float luminance = dot(color, vec3(0.2126, 0.7152, 0.0722));
	vec3 saturated = mix(vec3(luminance), color, weather_adjust.x);
	vec3 contrasted = (saturated - 0.5) * weather_adjust.z + 0.5;
	return clamp(contrasted * weather_tint.rgb * weather_adjust.y, 0.0, 1.0);
}
