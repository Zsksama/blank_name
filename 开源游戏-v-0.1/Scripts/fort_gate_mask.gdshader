shader_type canvas_item;

// 开启水门时在 FortVisual（z=50，位于船前）上精准镂空水门洞与远侧石柱，
// 让水门后层（z=18）承接暗渠、升起木闸门与远侧石柱，使主角船（z=19）真正从门洞中穿出/驶入。
uniform sampler2D gate_cutout : filter_nearest;
uniform vec4 gate_uv_rect = vec4(0.5357143, 0.5111111, 0.1785714, 0.1333333);
uniform float gate_open : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec4 tex = COLOR;
	if (gate_open > 0.001) {
		vec2 local_uv = (UV - gate_uv_rect.xy) / gate_uv_rect.zw;
		if (local_uv.x >= 0.0 && local_uv.x <= 1.0 && local_uv.y >= 0.0 && local_uv.y <= 1.0) {
			float cut = texture(gate_cutout, local_uv).a;
			if (cut > 0.5) {
				tex.a = 0.0;
			}
		}
	}
	COLOR = tex;
}
