extends TextureRect

const ART := preload("res://Assets/Art/UI/Management/denghuo.png")
const FRAME_X := {"faint": 0, "warm": 64, "bright": 128}
const FRAME_WIDTH := 64.0
const CONTENT_HEIGHT := 24.0
const MARGIN_Y := 16.0
const TINTS := {
	"faint": Color("#d4cec8"), "warm": Color("#ffd594"), "bright": Color("#fff3c9"),
}
const SPRITE_TINTS := {
	"faint": Color("#c9c3be"), "warm": Color("#fff0d6"), "bright": Color("#fffdf2"),
}
const AURA_COLORS := {
	"faint": Color("#7c8791"), "warm": Color("#f3a548"), "bright": Color("#ffd86b"),
}
const RIM_COLORS := {
	"faint": Color("#5d6d78"), "warm": Color("#c89a56"), "bright": Color("#f2ce78"),
}
const LIGHT_UP_SECONDS := 0.34


class LanternPlaque extends Control:
	var tier := "warm"
	var clock := 0.0
	var blend := 1.0
	var compact := false
	var icon_center_x := 30.0
	var flare := 0.0
	var body_enabled := true

	func _draw() -> void:
		if size.x <= 2.0 or size.y <= 2.0:
			return
		var rim_col: Color = RIM_COLORS.get(tier, Color("#c89a56"))
		var aura_col: Color = AURA_COLORS.get(tier, Color("#f3a548"))
		var breath := 0.5 + 0.5 * sin(clock * TAU / 2.6)
		var shimmer := 0.5 + 0.5 * sin(clock * 7.3 + 0.8)
		var pad_y := 4.0 if not compact else 2.0
		var box := Rect2(Vector2(0.0, pad_y), Vector2(size.x, size.y - pad_y * 2.0))

		# Lacquered sea-ink plaque body with double brass hairline trim
		var bg := Color("#0f1c26ee")
		var border := rim_col.darkened(0.24 - 0.14 * breath)
		if body_enabled:
			draw_rect(box, bg, true)
			draw_rect(box, Color(aura_col, 0.06 + 0.05 * breath), true)
			draw_rect(box, border, false, 1.5, true)
			var inner := box.grow(-3.0)
			if inner.size.x > 4.0 and inner.size.y > 4.0:
				draw_rect(inner, Color(rim_col, 0.28 + 0.12 * breath), false, 1.0, true)
			# Ming corner L-brackets
			var corner_col := rim_col.lightened(0.22)
			var c := 6.0
			for corner in [
				[box.position, Vector2(1, 0), Vector2(0, 1)],
				[Vector2(box.end.x, box.position.y), Vector2(-1, 0), Vector2(0, 1)],
				[Vector2(box.position.x, box.end.y), Vector2(1, 0), Vector2(0, -1)],
				[box.end, Vector2(-1, 0), Vector2(0, -1)],
			]:
				var p: Vector2 = corner[0]
				draw_line(p, p + corner[1] * c, corner_col, 2.0, true)
				draw_line(p, p + corner[2] * c, corner_col, 2.0, true)

		# Radial candlelight aura behind the lantern icon
		var center := Vector2(icon_center_x, size.y * 0.5)
		var base_r := (16.0 if tier == "faint" else (24.0 if tier == "warm" else 31.0)) * (0.94 + 0.10 * breath + 0.03 * shimmer)
		var alpha_scale := (0.12 if tier == "faint" else (0.28 if tier == "warm" else 0.42)) * lerpf(0.25, 1.0, blend)
		draw_circle(center, base_r, Color(aura_col, alpha_scale * 0.34), true, -1.0, true)
		draw_circle(center, base_r * 0.68, Color(aura_col, alpha_scale * 0.55), true, -1.0, true)
		draw_circle(center, base_r * 0.38, Color(Color("#fff5d4"), alpha_scale * 0.65), true, -1.0, true)

		# Subtle floating warm ember motes on warm/bright tiers
		if tier != "faint":
			var mote_count := 2 if tier == "warm" else 4
			for i in range(mote_count):
				var phase := fposmod(clock * (0.45 + i * 0.11) + i * 0.37, 1.0)
				var mx := center.x + sin(clock * 2.5 + i * 2.1) * (8.0 + i * 2.5)
				var my := center.y + 10.0 - phase * 26.0
				var ma := sin(phase * PI) * (0.45 if tier == "warm" else 0.78) * blend
				draw_circle(Vector2(mx, my), 1.3 if tier == "warm" else 1.6, Color("#ffe8a6", ma), true, -1.0, true)

		# Expanding light-up halo ring on tier transition
		if flare > 0.01:
			var ring_r := lerpf(10.0, 32.0, 1.0 - flare)
			draw_arc(center, ring_r, 0.0, TAU, 32, Color("#fff0be", flare * 0.72), 2.0 * flare + 0.5, true)


@export var icon_left_pad := 10.0
@export var plaque_body := true
# 允许非等比拉伸（横向拉宽场景用）；开时去掉 Atlas 边距，贴图铺满整个矩形
@export var stretch_art := false

var _plaque := LanternPlaque.new()
var _outgoing := TextureRect.new()
var _outgoing_alpha := 0.0
var _tier := ""
var _clock := 0.0
var _blend := 0.0
var _flare := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_SCALE if stretch_art else TextureRect.STRETCH_KEEP_ASPECT
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	_plaque.name = "Plaque"
	_plaque.show_behind_parent = true
	_plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_plaque)
	_plaque.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_outgoing.expand_mode = expand_mode
	_outgoing.stretch_mode = stretch_mode
	_outgoing.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_outgoing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_outgoing.hide()
	add_child(_outgoing)
	_outgoing.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func show_tier(tier: String) -> void:
	if tier == _tier:
		return
	if not _outgoing.visible or self_modulate.a >= _outgoing.self_modulate.a:
		_outgoing.texture = texture
		_outgoing.self_modulate = self_modulate
	_outgoing_alpha = _outgoing.self_modulate.a if _outgoing.texture != null else 0.0
	_outgoing.visible = _outgoing_alpha > 0.0
	var inset_frame := frame(tier)
	if not stretch_art:
		inset_frame.margin = Rect2(icon_left_pad, MARGIN_Y, icon_left_pad + 8.0, MARGIN_Y * 2.0)
	texture = inset_frame
	_tier = tier
	_blend = 0.0
	_flare = 1.0
	_process(0.0)


func _process(delta: float) -> void:
	if _tier.is_empty() or not is_visible_in_tree():
		return
	_clock = fposmod(_clock + delta, 26.0)
	_blend = minf(1.0, _blend + delta / LIGHT_UP_SECONDS)
	_flare = maxf(0.0, _flare - delta / 0.48)
	var transition := ease(_blend, 0.45)
	var breath := lerpf(0.0, 1.0, (1.0 + sin(_clock * TAU / 2.6)) * 0.5)
	var flicker := 1.0 + (0.025 if _tier == "faint" else 0.015) * sin(_clock * 9.5)
	var tint: Color = SPRITE_TINTS.get(_tier, TINTS[_tier])
	self_modulate = Color(tint * flicker * lerpf(0.93, 1.0, breath), 1.0)
	_outgoing.self_modulate.a = _outgoing_alpha * (1.0 - transition)
	_outgoing.visible = _outgoing.self_modulate.a > 0.0

	var virtual_h := CONTENT_HEIGHT + MARGIN_Y * 2.0
	var scale_ratio := size.y / maxf(virtual_h, 1.0)
	_plaque.tier = _tier
	_plaque.clock = _clock
	_plaque.blend = transition
	_plaque.flare = ease(_flare, 0.5)
	_plaque.body_enabled = plaque_body
	if stretch_art:
		# 非等比拉伸时贴图铺满整块矩形，光晕/余烬/光环要跟着居中
		_plaque.icon_center_x = size.x * 0.5
	else:
		_plaque.icon_center_x = (icon_left_pad + FRAME_WIDTH * 0.5) * scale_ratio
	_plaque.queue_redraw()


static var _opaque_atlas: Texture2D = null


static func _opaque_art() -> Texture2D:
	if _opaque_atlas != null:
		return _opaque_atlas
	var img: Image = ART.get_image()
	if img == null:
		_opaque_atlas = ART
		return _opaque_atlas
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	# 原图里灯罩部分带半透明像素，这里统一压成实心，避免灯看起来是透明的
	for y in range(img.get_height()):
		for x in range(img.get_width()):
			var col := img.get_pixel(x, y)
			if col.a > 0.04 and col.a < 1.0:
				col.a = 1.0
				img.set_pixel(x, y, col)
	_opaque_atlas = ImageTexture.create_from_image(img)
	return _opaque_atlas


static func frame(tier: String) -> AtlasTexture:
	var atlas_tex := AtlasTexture.new()
	atlas_tex.atlas = _opaque_art()
	atlas_tex.region = Rect2(FRAME_X[tier], 0, FRAME_WIDTH, CONTENT_HEIGHT)
	atlas_tex.filter_clip = true
	return atlas_tex
