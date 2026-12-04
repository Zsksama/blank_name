extends CanvasLayer

signal intro_finished
signal ending_finished
signal continue_after_breach_requested
signal retry_requested
signal abandon_requested
signal main_menu_requested
signal codex_requested

const PAPER_THEME := preload("res://Scenes/Management/management_theme.tres")
const CHARACTERS_PER_SECOND := 34.0
const PARAGRAPH_INDENT := "　　"

var _pages := PackedStringArray()
var _page := 0
var _revealed := 0.0
var _is_intro := true
var _show_ending_actions := false
var _veil: ColorRect
var _panel: PanelContainer
var _title: Label
var _body: Label
var _next: Button
var _skip: Button
var _breach_actions: VBoxContainer
var _continue_breach: Button
var _continue_hint: Label
var _retry: Button
var _ending_actions: HBoxContainer
var _main_menu: Button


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
	_breach_actions = VBoxContainer.new()
	_breach_actions.add_theme_constant_override(&"separation", 8)
	content.add_child(_breach_actions)
	var continue_row := _choice_row("ContinueAfterBreach", "继续下关", continue_after_breach_requested.emit, "")
	_continue_breach = continue_row.get_child(0) as Button
	_continue_hint = continue_row.get_child(1) as Label
	var retry_row := _choice_row("RetryBattle", "重打本关", retry_requested.emit, "回到本关开头，不消耗次数")
	_retry = retry_row.get_child(0) as Button
	_choice_row("AbandonCampaign", "放弃", abandon_requested.emit, "进入失守结局")
	_ending_actions = HBoxContainer.new()
	_ending_actions.alignment = BoxContainer.ALIGNMENT_END
	_ending_actions.add_theme_constant_override(&"separation", 10)
	content.add_child(_ending_actions)
	_main_menu = _action_button(_ending_actions, "EndingMainMenu", "主界面", main_menu_requested.emit)
	_action_button(_ending_actions, "EndingCodex", "图鉴", codex_requested.emit)
	hide()


func open_intro(pages: PackedStringArray) -> void:
	_present("望楼 · 叶阿六", pages, true)


func open_ending(title: String, pages: PackedStringArray, show_exit_choices: bool) -> void:
	_show_ending_actions = show_exit_choices
	_present(title, pages, false)


func open_breach(defeats_left: int, is_final_battle: bool) -> void:
	var message := "乡兵击退了来敌，这一阵算守住了。\n剩余失败次数：%d" % defeats_left
	_present("城破了", PackedStringArray([message]), false)
	_panel.anchor_left = 0.25
	_panel.anchor_right = 0.75
	_panel.offset_top = -150.0
	_panel.offset_bottom = 150.0
	_body.visible_characters = -1
	_next.hide()
	_breach_actions.show()
	_continue_breach.text = "完成战役" if is_final_battle else "继续下关"
	_continue_breach.disabled = defeats_left <= 0
	if _continue_breach.disabled:
		_continue_hint.text = "失败次数已用尽"
	else:
		_continue_hint.text = "消耗 1 次，进入守成结局" if is_final_battle else "消耗 1 次，进港经营后打下一关"
	_continue_breach.tooltip_text = _continue_hint.text
	_retry.grab_focus()


func _present(title: String, pages: PackedStringArray, is_intro: bool) -> void:
	_title.text = title
	_pages = pages
	_page = 0
	_is_intro = is_intro
	_veil.visible = not is_intro
	_panel.anchor_left = 0.17
	_panel.anchor_right = 0.83
	var vertical_anchor := 1.0 if is_intro else 0.5
	_panel.anchor_top = vertical_anchor
	_panel.anchor_bottom = vertical_anchor
	_panel.offset_top = -194.0 if is_intro else -113.0
	_panel.offset_bottom = -24.0 if is_intro else 113.0
	_skip.visible = is_intro
	_next.show()
	_breach_actions.hide()
	_ending_actions.hide()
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
	else:
		_next.hide()
		if _show_ending_actions:
			_ending_actions.show()
			_main_menu.grab_focus()
		else:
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


func _action_button(parent: Control, id: String, caption: String, callback: Callable) -> Button:
	var button := _button(parent, caption, callback)
	button.name = id
	button.focus_mode = Control.FOCUS_ALL
	GameAudio.bind_button(button)
	return button


func _choice_row(id: String, caption: String, callback: Callable, detail: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 14)
	_breach_actions.add_child(row)
	_action_button(row, id, caption, callback)
	var hint := Label.new()
	hint.theme_type_variation = &"Muted"
	hint.text = detail
	row.add_child(hint)
	return row
