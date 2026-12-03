extends CanvasLayer

signal intro_finished
signal ending_finished
signal restart_requested
signal retry_requested

const PAPER_THEME := preload("res://Scenes/Management/management_theme.tres")
const CHARACTERS_PER_SECOND := 34.0
const PARAGRAPH_INDENT := "　　"

var _pages := PackedStringArray()
var _page := 0
var _revealed := 0.0
var _is_intro := true
var _can_retry := false
var _veil: ColorRect
var _panel: PanelContainer
var _title: Label
var _body: Label
var _next: Button
var _skip: Button
var _retry: Button
var _restart: Button


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	var screen := Control.new()
	add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.theme = PAPER_THEME
	screen.mouse_filter = Control.MOUSE_FILTER_STOP

	_veil = ColorRect.new()
	_veil.color = Color(0.08, 0.08, 0.09, 0.78)
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(_veil)
	_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel = PanelContainer.new()
	_panel.theme_type_variation = &"Story"
	_panel.gui_input.connect(_on_panel_input)
	screen.add_child(_panel)
	_panel.anchor_left = 0.17
	_panel.anchor_right = 0.83
	var inset := MarginContainer.new()
	inset.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inset.add_theme_constant_override(&"margin_left", 16)
	inset.add_theme_constant_override(&"margin_right", 16)
	inset.add_theme_constant_override(&"margin_top", 9)
	inset.add_theme_constant_override(&"margin_bottom", 9)
	_panel.add_child(inset)
	var content := VBoxContainer.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_theme_constant_override(&"separation", 10)
	inset.add_child(content)

	_title = Label.new()
	_title.theme_type_variation = &"Heading"
	_title.add_theme_font_size_override(&"font_size", 24)
	content.add_child(_title)
	_body = Label.new()
	_body.name = "DialogueText"
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.autowrap_trim_flags = TextServer.BREAK_TRIM_END_EDGE_SPACES
	_body.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	_body.custom_minimum_size.y = 58.0
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_theme_font_size_override(&"font_size", 19)
	content.add_child(_body)
	var buttons := HBoxContainer.new()
	buttons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	buttons.alignment = BoxContainer.ALIGNMENT_END
	content.add_child(buttons)
	_next = _button(buttons, "继续 · 任意键", _advance)
	_skip = _button(buttons, "跳过 · Esc", _close_intro)
	_retry = _button(buttons, "重守此战", retry_requested.emit)
	_retry.name = "RetryBattle"
	_restart = _button(buttons, "重新开始", restart_requested.emit)
	_restart.name = "RestartCampaign"
	hide()


func open_intro(pages: PackedStringArray) -> void:
	_present("望楼 · 叶阿六", pages, true)


func open_ending(title: String, pages: PackedStringArray, can_retry: bool, won: bool) -> void:
	_can_retry = can_retry
	_restart.text = "再玩一次" if won else "重新开始"
	_present(title, pages, false)


func _present(title: String, pages: PackedStringArray, is_intro: bool) -> void:
	_title.text = title
	_pages = pages
	_page = 0
	_is_intro = is_intro
	_veil.visible = not is_intro
	var vertical_anchor := 1.0 if is_intro else 0.5
	_panel.anchor_top = vertical_anchor
	_panel.anchor_bottom = vertical_anchor
	_panel.offset_top = -194.0 if is_intro else -113.0
	_panel.offset_bottom = -24.0 if is_intro else 113.0
	_skip.visible = is_intro
	_next.show()
	_restart.hide()
	_retry.hide()
	_set_page()
	show()


func _set_page() -> void:
	_body.text = indent_paragraphs(_pages[_page])
	_body.visible_characters = 0
	_revealed = 0.0


static func indent_paragraphs(text: String) -> String:
	var paragraphs := text.split("\n")
	for index in paragraphs.size():
		var paragraph := paragraphs[index].lstrip(" \t　")
		paragraphs[index] = "" if paragraph.is_empty() else PARAGRAPH_INDENT + paragraph
	return "\n".join(paragraphs)


func _process(delta: float) -> void:
	if not visible or _body.visible_characters < 0:
		return
	_revealed += delta * CHARACTERS_PER_SECOND
	var character_count := _body.get_total_character_count()
	_body.visible_characters = -1 if _revealed >= character_count else int(_revealed)


func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode == KEY_ESCAPE and _is_intro:
		get_viewport().set_input_as_handled()
		_close_intro()
	elif _next.visible:
		get_viewport().set_input_as_handled()
		_advance()


func _on_panel_input(event: InputEvent) -> void:
	if _next.visible and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_panel.accept_event()
		_advance()


func _advance() -> void:
	if _body.visible_characters >= 0:
		_body.visible_characters = -1
	elif _page + 1 < _pages.size():
		_page += 1
		_set_page()
	elif _is_intro:
		_close_intro()
	elif _can_retry:
		_next.hide()
		_restart.show()
		_retry.show()
		ending_finished.emit()
	else:
		_next.hide()
		hide()
		ending_finished.emit()


func _close_intro() -> void:
	hide()
	intro_finished.emit()


func _button(parent: Control, caption: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size = Vector2(124, 34)
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(callback)
	parent.add_child(button)
	return button
