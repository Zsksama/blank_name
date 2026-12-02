extends Control

const Rules := preload("res://Scripts/Combat/battle_notice_rules.gd")
const MAX_VISIBLE := 2
const REGULAR_TOP := 132.0
const FADE_IN := 0.15
const FADE_OUT := 0.30
const DEBUG_STEP := 1.10

var _rules := Rules.new()
var _boss_hint: Panel
var _regular: VBoxContainer
var _important: VBoxContainer
var _visible_notices: Array[PanelContainer] = []
var _advance_delta := 0.0
var _fort_hp := 0
var _debug_cycle: Tween


func configure(boss_hint: Panel) -> void:
	_boss_hint = boss_hint
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_regular = _make_column("Regular", 0.0, 48.0, REGULAR_TOP, 252.0)
	_important = _make_column("Important", 0.5, -180.0, 134.0, 360.0)
	_boss_hint.visibility_changed.connect(_fit_regular_column)
	_fit_regular_column()


func notify(topic: StringName) -> bool:
	if _debug_cycle != null:
		return false
	var id := _rules.request(topic)
	if id == &"":
		return false
	_show_notice(id)
	return true


func dismiss(id: StringName) -> void:
	if _debug_cycle != null:
		return
	for popup in _visible_notices:
		if popup.name == id:
			_remove_notice(popup)
			return


func advance(delta: float, fort_hp: float) -> void:
	if _advance_delta == 0.0:
		_flush_advance.call_deferred()
	_advance_delta += delta
	_fort_hp = ceili(fort_hp)


func stop() -> void:
	_rules.stop()


func _flush_advance() -> void:
	# Keep this frame's combat events ahead of its idle draw.
	var delta := _advance_delta
	_advance_delta = 0.0
	var id := _rules.advance(delta, _fort_hp)
	if id != &"" and _debug_cycle == null:
		_show_notice(id)


func _make_column(id: String, anchor: float, left: float, top: float, width: float) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.name = id
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override(&"separation", 5)
	add_child(column)
	column.anchor_left = anchor
	column.anchor_right = anchor
	column.offset_left = left
	column.offset_right = left + width
	column.offset_top = top
	column.offset_bottom = top
	return column


func _fit_regular_column() -> void:
	var top := REGULAR_TOP
	if _boss_hint.is_visible_in_tree():
		top = maxf(top, _boss_hint.get_rect().end.y + 8.0)
	_regular.position.y = top


func _show_notice(id: StringName) -> void:
	if _visible_notices.size() >= MAX_VISIBLE:
		_remove_notice(_visible_notices.front())

	var important: bool = id in Rules.IMPORTANT
	var popup := PanelContainer.new()
	popup.name = id
	popup.mouse_filter = Control.MOUSE_FILTER_IGNORE
	popup.modulate.a = 0.0
	var style := _boss_hint.get_theme_stylebox(&"panel").duplicate() as StyleBoxFlat
	style.bg_color.a = 0.88
	style.content_margin_top = 6.0
	style.content_margin_bottom = 6.0
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	popup.add_theme_stylebox_override(&"panel", style)

	var label := Label.new()
	label.name = "Text"
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text = Rules.TEXT[id]
	label.add_theme_font_size_override(&"font_size", 28 if important else 20)
	var hint_text := _boss_hint.get_node("Text") as Label
	label.add_theme_color_override(&"font_color", hint_text.get_theme_color(&"font_color"))
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if important:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	popup.add_child(label)
	var column := _important if important else _regular
	column.add_child(popup)
	_visible_notices.append(popup)

	var lifetime := 3.0 if important else 2.5
	var fade := popup.create_tween().set_ignore_time_scale(true)
	fade.tween_property(popup, "modulate:a", 1.0, FADE_IN)
	fade.tween_interval(lifetime - FADE_IN - FADE_OUT)
	fade.tween_property(popup, "modulate:a", 0.0, FADE_OUT)
	fade.tween_callback(_remove_notice.bind(popup))


func _remove_notice(popup: PanelContainer) -> void:
	_visible_notices.erase(popup)
	popup.queue_free()
	popup.get_parent().remove_child(popup)


func _unhandled_key_input(event: InputEvent) -> void:
	if not OS.is_debug_build() or not event is InputEventKey:
		return
	if not event.pressed or event.echo or event.keycode != KEY_F8:
		return
	get_viewport().set_input_as_handled()
	if _debug_cycle != null:
		_debug_cycle.kill()
		_debug_cycle = null
		_clear_notices()
		return
	_clear_notices()
	var ids := Rules.TEXT.keys()
	_show_notice(ids[0])
	_debug_cycle = create_tween().set_ignore_time_scale(true)
	for index in range(1, ids.size()):
		_debug_cycle.tween_interval(DEBUG_STEP)
		_debug_cycle.tween_callback(_show_notice.bind(ids[index]))
	_debug_cycle.tween_interval(DEBUG_STEP)
	_debug_cycle.tween_callback(func(): _debug_cycle = null)


func _clear_notices() -> void:
	while not _visible_notices.is_empty():
		_remove_notice(_visible_notices.back())
