class_name CreditsRoll
extends CanvasLayer

signal credits_finished
signal main_menu_requested
signal codex_requested

const PAPER_THEME := preload("res://Scenes/Management/management_theme.tres")
const SCROLL_SPEED := 64.0
const FAST_MULTIPLIER := 4.0
const WHEEL_STEP := 44.0

const TITLE_CN := "潮落灯明"
const TITLE_EN := "Tide Ebbs, Lamps Hold"
const SUBTITLE := "永昌堡海防录"

## 制作名单文案占位：文字内容待主策划定稿后直接替换下列数组即可。
const SECTIONS: Array[Dictionary] = [
	{
		"heading": "策划与叙事",
		"entries": [
			"主策划 / 世界观与叙事 · 待主策划填入",
			"系统与数值设计 · 待主策划填入",
		],
	},
	{
		"heading": "程序与工程",
		"entries": [
			"核心玩法与战斗系统 · 待主策划填入",
			"经营、界面与表现系统 · 待主策划填入",
		],
	},
	{
		"heading": "美术与动效",
		"entries": [
			"场景、界面与插画美术 · 待主策划填入",
			"船只、特效与动画素材 · 待主策划填入",
		],
	},
	{
		"heading": "音频与音效",
		"entries": [
			"配乐与音效制作 · 待主策划填入",
		],
	},
	{
		"heading": "史料考据与开源致谢",
		"entries": [
			"永昌堡与明代海防史料考据 · 待主策划填入",
			"游戏引擎 · Godot Engine (MIT License)",
			"源码协议 · GNU AGPL-3.0   |   素材协议 · CC-BY-4.0",
		],
	},
	{
		"heading": "特别鸣谢",
		"entries": [
			"感谢每一位在夜潮中守望灯火的你 · 待主策划填入",
		],
	},
]

const GOLD := Color("#e8c882")
const CREAM := Color("#f5ebd4")
const MUTED := Color("#a8b4b8")
const RULE := Color(0.84, 0.72, 0.45, 0.42)


class EdgeMask extends Control:
	func _draw() -> void:
		var band := minf(84.0, size.y * 0.16)
		var steps := 14
		for i in range(steps):
			var t0 := float(i) / float(steps)
			var t1 := float(i + 1) / float(steps)
			var alpha_top := pow(1.0 - (t0 + t1) * 0.5, 1.8) * 0.94
			draw_rect(Rect2(0.0, band * t0, size.x, band / float(steps) + 1.0),
				Color(0.04, 0.07, 0.10, alpha_top))
			var alpha_bot := pow((t0 + t1) * 0.5, 1.8) * 0.94
			draw_rect(Rect2(0.0, size.y - band + band * t0, size.x, band / float(steps) + 1.0),
				Color(0.04, 0.07, 0.10, alpha_bot))


var _active := false
var _completed := false
var _fast_forward := false
var _scroll_y := 0.0
var _start_y := 0.0
var _end_y := 0.0

var _root: Control
var _viewport_clip: Control
var _content: VBoxContainer
var _credit_lines: Array[Label] = []
var _ending_caption: Label
var _skip_button: Button
var _hint_label: Label
var _actions_box: VBoxContainer
var _main_menu_btn: Button
var _codex_btn: Button
var _fade_tween: Tween


func _ready() -> void:
	layer = 32
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	hide()


func _build_ui() -> void:
	_root = Control.new()
	_root.name = "CreditsRoot"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.theme = PAPER_THEME
	add_child(_root)

	var bg := ColorRect.new()
	bg.name = "Backdrop"
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.04, 0.07, 0.10, 0.94)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(bg)

	_viewport_clip = Control.new()
	_viewport_clip.name = "CreditsViewport"
	_viewport_clip.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_viewport_clip.offset_top = 24.0
	_viewport_clip.offset_bottom = -112.0
	_viewport_clip.clip_contents = true
	_viewport_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_viewport_clip)

	_content = VBoxContainer.new()
	_content.name = "CreditsContent"
	_content.anchor_left = 0.5
	_content.anchor_right = 0.5
	_content.offset_left = -360.0
	_content.offset_right = 360.0
	_content.add_theme_constant_override(&"separation", 18)
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_viewport_clip.add_child(_content)

	_ending_caption = _make_label("", 17, GOLD, &"Heading")
	_content.add_child(_ending_caption)
	_content.add_child(_make_label(TITLE_CN, 42, CREAM, &"Heading"))
	_content.add_child(_make_label("%s  ·  %s" % [SUBTITLE, TITLE_EN], 16, MUTED))
	_content.add_child(_make_rule())

	for section in SECTIONS:
		var block := VBoxContainer.new()
		block.add_theme_constant_override(&"separation", 8)
		block.mouse_filter = Control.MOUSE_FILTER_IGNORE
		block.add_child(_make_label(section.heading, 22, GOLD, &"Heading"))
		for entry: String in section.entries:
			var line := _make_label(entry, 17, CREAM)
			line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			block.add_child(line)
			_credit_lines.append(line)
		_content.add_child(block)
		_content.add_child(_make_spacer(14.0))

	_content.add_child(_make_rule())
	_content.add_child(_make_spacer(8.0))
	_content.add_child(_make_label("灯在，人就在", 26, GOLD, &"Heading"))
	_content.add_child(_make_label("感谢游玩", 16, MUTED))

	var mask := EdgeMask.new()
	mask.name = "EdgeMask"
	mask.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_viewport_clip.add_child(mask)

	var footer := Control.new()
	footer.name = "Footer"
	footer.anchor_left = 0.0
	footer.anchor_right = 1.0
	footer.anchor_top = 1.0
	footer.anchor_bottom = 1.0
	footer.offset_top = -104.0
	footer.offset_bottom = -16.0
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(footer)

	_hint_label = _make_label("按住空格或左键加速 · 滚轮微调", 14, MUTED)
	_hint_label.anchor_left = 0.0
	_hint_label.anchor_right = 0.0
	_hint_label.anchor_top = 0.5
	_hint_label.anchor_bottom = 0.5
	_hint_label.offset_left = 28.0
	_hint_label.offset_right = 340.0
	_hint_label.offset_top = -14.0
	_hint_label.offset_bottom = 14.0
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	footer.add_child(_hint_label)

	_skip_button = Button.new()
	_skip_button.name = "SkipCredits"
	_skip_button.text = "跳过 · Esc"
	_skip_button.anchor_left = 1.0
	_skip_button.anchor_right = 1.0
	_skip_button.anchor_top = 0.5
	_skip_button.anchor_bottom = 0.5
	_skip_button.offset_left = -152.0
	_skip_button.offset_right = -28.0
	_skip_button.offset_top = -19.0
	_skip_button.offset_bottom = 19.0
	_skip_button.focus_mode = Control.FOCUS_NONE
	_skip_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_skip_button.pressed.connect(finish_roll)
	GameAudio.bind_button(_skip_button)
	footer.add_child(_skip_button)

	_actions_box = VBoxContainer.new()
	_actions_box.name = "PostCreditsActions"
	_actions_box.anchor_left = 0.5
	_actions_box.anchor_right = 0.5
	_actions_box.anchor_top = 0.5
	_actions_box.anchor_bottom = 0.5
	_actions_box.offset_left = -210.0
	_actions_box.offset_right = 210.0
	_actions_box.offset_top = -34.0
	_actions_box.offset_bottom = 34.0
	_actions_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_actions_box.add_theme_constant_override(&"separation", 8)
	_actions_box.hide()
	footer.add_child(_actions_box)

	var choice_row := HBoxContainer.new()
	choice_row.alignment = BoxContainer.ALIGNMENT_CENTER
	choice_row.add_theme_constant_override(&"separation", 20)
	_actions_box.add_child(choice_row)

	_main_menu_btn = Button.new()
	_main_menu_btn.name = "CreditsMainMenu"
	_main_menu_btn.text = "主界面"
	_main_menu_btn.theme_type_variation = &"Seal"
	_main_menu_btn.custom_minimum_size = Vector2(168, 44)
	_main_menu_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_main_menu_btn.pressed.connect(main_menu_requested.emit)
	GameAudio.bind_button(_main_menu_btn)
	choice_row.add_child(_main_menu_btn)

	_codex_btn = Button.new()
	_codex_btn.name = "CreditsCodex"
	_codex_btn.text = "图鉴"
	_codex_btn.custom_minimum_size = Vector2(168, 44)
	_codex_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_codex_btn.pressed.connect(codex_requested.emit)
	GameAudio.bind_button(_codex_btn)
	choice_row.add_child(_codex_btn)


func start_roll(ending_title: String = "") -> void:
	_ending_caption.text = ending_title
	_ending_caption.visible = not ending_title.is_empty()
	_completed = false
	_active = true
	_fast_forward = false
	_actions_box.hide()
	_skip_button.show()
	_hint_label.show()
	show()
	_recompute_bounds(true)
	if _fade_tween != null:
		_fade_tween.kill()
	_root.modulate.a = 0.0
	_fade_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_fade_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_fade_tween.tween_property(_root, "modulate:a", 1.0, 0.45)
	_recompute_bounds.call_deferred(true)


func is_completed() -> bool:
	return _completed


func scroll_progress() -> float:
	var span := _start_y - _end_y
	if span <= 1.0:
		return 1.0 if _completed else 0.0
	return clampf((_start_y - _scroll_y) / span, 0.0, 1.0)


func advance_roll(seconds: float) -> void:
	if not _active or _completed:
		return
	var mult := FAST_MULTIPLIER if _fast_forward else 1.0
	_scroll_y -= SCROLL_SPEED * mult * maxf(seconds, 0.0)
	_apply_scroll()
	if _scroll_y <= _end_y:
		finish_roll()


func finish_roll() -> void:
	if _completed:
		return
	_completed = true
	_fast_forward = false
	_recompute_bounds(false)
	_scroll_y = _end_y
	_apply_scroll()
	_skip_button.hide()
	_hint_label.hide()
	_actions_box.show()
	_actions_box.modulate.a = 0.0
	var reveal := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	reveal.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	reveal.tween_property(_actions_box, "modulate:a", 1.0, 0.35)
	_main_menu_btn.grab_focus()
	credits_finished.emit()


func _process(delta: float) -> void:
	if visible and _active and not _completed:
		advance_roll(delta)


func _input(event: InputEvent) -> void:
	if not visible or not _active:
		return
	if event is InputEventKey:
		var key_event := event as InputEventKey
		if (key_event.keycode == KEY_ESCAPE or key_event.physical_keycode == KEY_ESCAPE) \
			and key_event.pressed and not key_event.echo:
			if not _completed:
				get_viewport().set_input_as_handled()
				finish_roll()
			return
		if key_event.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
			_fast_forward = key_event.pressed
			if not _completed:
				get_viewport().set_input_as_handled()
			return
		if key_event.pressed and key_event.keycode in [KEY_UP, KEY_DOWN]:
			var dir := 1.0 if key_event.keycode == KEY_UP else -1.0
			_nudge_scroll(dir * WHEEL_STEP)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mouse_event := event as InputEventMouseButton
		if mouse_event.button_index == MOUSE_BUTTON_LEFT:
			if not _completed:
				_fast_forward = mouse_event.pressed
		elif mouse_event.pressed and mouse_event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_nudge_scroll(WHEEL_STEP)
			get_viewport().set_input_as_handled()
		elif mouse_event.pressed and mouse_event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_nudge_scroll(-WHEEL_STEP)
			get_viewport().set_input_as_handled()


func _nudge_scroll(delta_y: float) -> void:
	_recompute_bounds(false)
	_scroll_y = clampf(_scroll_y + delta_y, _end_y, _start_y)
	_apply_scroll()
	if not _completed and _scroll_y <= _end_y + 1.0:
		finish_roll()


func _recompute_bounds(reset_to_start: bool) -> void:
	var clip_h := maxf(_viewport_clip.size.y, 480.0)
	var content_h := maxf(_content.get_combined_minimum_size().y, _content.size.y)
	_content.size.y = content_h
	_start_y = clip_h + 24.0
	_end_y = minf(clip_h * 0.5 - content_h + 72.0, clip_h - content_h - 36.0)
	if reset_to_start:
		_scroll_y = _start_y
	else:
		_scroll_y = clampf(_scroll_y, _end_y, _start_y)
	_apply_scroll()


func _apply_scroll() -> void:
	_content.position.y = _scroll_y
	var bottom := _viewport_clip.get_global_rect().end.y
	for line in _credit_lines:
		line.modulate.a = smoothstep(0.0, 88.0, bottom - line.global_position.y)


func _make_label(text: String, font_size: int, color: Color, variation: StringName = &"") -> Label:
	var label := Label.new()
	label.text = text
	if variation != &"":
		label.theme_type_variation = variation
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _make_rule() -> ColorRect:
	var rule := ColorRect.new()
	rule.custom_minimum_size = Vector2(220.0, 2.0)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	rule.color = RULE
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rule


func _make_spacer(height: float) -> Control:
	var spacer := Control.new()
	spacer.custom_minimum_size.y = height
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return spacer
