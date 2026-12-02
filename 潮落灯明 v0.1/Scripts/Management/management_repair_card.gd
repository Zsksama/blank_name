extends Button

const HAMMER_FRAMES: Array[Texture2D] = [
	preload("res://Assets/Art/UI/Management/hammer_1.png"),
	preload("res://Assets/Art/UI/Management/hammer_2.png"),
	preload("res://Assets/Art/UI/Management/hammer_3.png"),
	preload("res://Assets/Art/UI/Management/hammer_4.png"),
]

var _value := Label.new()
var _hammer := AnimatedSprite2D.new()


func setup(title: String, art: Texture2D) -> void:
	theme_type_variation = &"Choice"
	size_flags_horizontal = SIZE_EXPAND_FILL
	custom_minimum_size.y = 142
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	accessibility_name = title

	var column := VBoxContainer.new()
	column.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(column)
	column.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	column.offset_top = 10
	column.offset_bottom = -16
	column.add_theme_constant_override("separation", 3)

	var caption := Label.new()
	caption.theme_type_variation = &"Heading"
	caption.add_theme_font_size_override("font_size", 20)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.text = title
	column.add_child(caption)

	var silhouette := TextureRect.new()
	silhouette.texture = art
	silhouette.self_modulate = Color("#291b16")
	silhouette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	silhouette.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	silhouette.size_flags_vertical = SIZE_EXPAND_FILL
	silhouette.mouse_filter = MOUSE_FILTER_IGNORE
	column.add_child(silhouette)

	_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_value)

	var overlay := Control.new()
	overlay.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(overlay)
	overlay.set_anchors_and_offsets_preset(PRESET_CENTER_RIGHT)
	_hammer.name = "Hammer"
	_hammer.position = Vector2(-45, -3)
	_hammer.scale = Vector2.ONE * 1.35
	# 部分原始帧带白底，用正片叠底保留锤子和纸面底色。
	var ink := CanvasItemMaterial.new()
	ink.blend_mode = CanvasItemMaterial.BLEND_MODE_MUL
	_hammer.material = ink
	var frames := SpriteFrames.new()
	frames.set_animation_speed(&"default", 14.0)
	frames.set_animation_loop(&"default", false)
	for frame in HAMMER_FRAMES:
		frames.add_frame(&"default", frame)
	_hammer.sprite_frames = frames
	overlay.add_child(_hammer)
	_hammer.hide()
	_hammer.animation_finished.connect(_hammer.hide)


func update_damage(current: int, maximum: int, can_afford: bool, detail: String = "") -> void:
	disabled = not can_afford or current == maximum
	var prompt := "已修满" if current == maximum else ("点击修理" if can_afford else "材料不足")
	_value.text = "%d / %d   ·   %s" % [current, maximum, prompt]
	accessibility_description = _value.text
	tooltip_text = detail if not detail.is_empty() else _value.text


func play_hammer() -> void:
	_hammer.stop()
	_hammer.show()
	_hammer.play(&"default")
