shader_type canvas_item;
render_mode unshaded;

#include "res://Scripts/Combat/weather_grade.gdshaderinc"

void fragment() {
	COLOR.rgb = grade_weather(COLOR.rgb);
}
