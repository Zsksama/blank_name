extends Control

signal back_requested

const MAIN_MENU_SCENE := "res://Scenes/main_menu.tscn"
const CodexData := preload("res://Scripts/ui/codex_data.gd")
const CodexStage := preload("res://Scripts/ui/codex_stage.gd")
const TutorialOverlay := preload("res://Scripts/ui/tutorial_overlay.gd")

const TAG_STYLE := {
	"游戏设定": {
		"badge_bg": Color(0.14, 0.33, 0.38, 1.0),
		"card_bg": Color(0.95, 0.94, 0.89, 1.0),
		"border": Color(0.24, 0.44, 0.49, 0.78),
	},
	"史实": {
		"badge_bg": Color(0.45, 0.31, 0.14, 1.0),
		"card_bg": Color(0.97, 0.94, 0.86, 1.0),
		"border": Color(0.58, 0.44, 0.26, 0.75),
	},
	"原文": {
		"badge_bg": Color(0.58, 0.18, 0.13, 1.0),
		"card_bg": Color(0.96, 0.91, 0.82, 1.0),
		"border": Color(0.64, 0.22, 0.16, 0.82),
	},
}

var _module_index := 0
var _entry_index := 0
var _current_entries: Array[Dictionary] = []
var _module_buttons: Array[Button] = []
var _entry_buttons: Array[Button] = []
var _stage: CodexStage
var _tutorial_view: TutorialOverlay

@onready var _module_tabs: HBoxContainer = %ModuleTabs
@onready var _back_btn: Button = %BackButton
@onready var _body: HBoxContainer = %Body
@onready var _left_rail: PanelContainer = %LeftRail
@onready var _right_pane: PanelContainer = %RightPane
@onready var _entry_scroll: ScrollContainer = %EntryScroll
@onready var _entry_list: VBoxContainer = %EntryList
@onready var _stage_frame: PanelContainer = %StageFrame
@onready var _detail_scroll: ScrollContainer = %DetailScroll
@onready var _detail_title: Label = %DetailTitle
@onready var _detail_subtitle: Label = %DetailSubtitle
@onready var _detail_meta: HBoxContainer = %DetailMeta
@onready var _detail_sections: VBoxContainer = %DetailSections
@onready var _footer_count: Label = %FooterCount
@onready var _footer_hint: Label = %FooterHint


func _ready() -> void:
	if back_requested.has_connections():
		_back_btn.text = "返回暂停 · Esc"
		_footer_hint.text = _footer_hint.text.replace("返回主菜单", "返回暂停")
		_back_btn.grab_focus()
	else:
		GameAudio.stop_music(0.35)
		modulate.a = 0.0
		var fade := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		fade.tween_property(self, "modulate:a", 1.0, 0.24)
	_stage = CodexStage.new()
	_stage.name = "CodexStage"
	_stage_frame.add_child(_stage)

	_tutorial_view = TutorialOverlay.new()
	_tutorial_view.name = "CodexTutorial"
	_tutorial_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tutorial_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tutorial_view.visible = false
	_body.add_child(_tutorial_view)
	_tutorial_view.configure_embedded(true)

	_back_btn.pressed.connect(_return_to_menu)
	GameAudio.bind_button(_back_btn)

	for i in range(CodexData.MODULES.size()):
		var mod: Dictionary = CodexData.MODULES[i]
		var count := CodexData.entries_for_module(mod.id).size()
		var btn := Button.new()
		btn.name = "Tab_" + mod.id
		btn.text = mod.title if mod.id == "tutorial" else "%s（%d）" % [mod.title, count]
		btn.toggle_mode = true
		btn.custom_minimum_size = Vector2(118, 36)
		btn.pressed.connect(_select_module.bind(i, true))
		GameAudio.bind_button(btn)
		_module_tabs.add_child(btn)
		_module_buttons.append(btn)

	_footer_count.text = "共 %d 条 + 动态新手教程 · 全部条目直接可见 · 原文 / 史实 / 游戏设定分档标明" % CodexData.ENTRIES.size()
	_select_module(0, false)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var key: Key = event.keycode
	if key == KEY_ESCAPE or event.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		GameAudio.play(&"ui_button_click")
		_return_to_menu()
	elif key == KEY_UP:
		get_viewport().set_input_as_handled()
		_step_entry(-1)
	elif key == KEY_DOWN:
		get_viewport().set_input_as_handled()
		_step_entry(1)
	elif key == KEY_LEFT:
		get_viewport().set_input_as_handled()
		_select_module((_module_index - 1 + CodexData.MODULES.size()) % CodexData.MODULES.size(), true)
	elif key == KEY_RIGHT:
		get_viewport().set_input_as_handled()
		_select_module((_module_index + 1) % CodexData.MODULES.size(), true)
	elif key == KEY_PAGEUP:
		get_viewport().set_input_as_handled()
		_detail_scroll.scroll_vertical = maxi(0, _detail_scroll.scroll_vertical - 180)
	elif key == KEY_PAGEDOWN:
		get_viewport().set_input_as_handled()
		_detail_scroll.scroll_vertical += 180


func select_module_by_id(module_id: String) -> void:
	for i in range(CodexData.MODULES.size()):
		if CodexData.MODULES[i].id == module_id:
			_select_module(i, false)
			return


func select_entry_by_id(entry_id: String) -> bool:
	for mod_idx in range(CodexData.MODULES.size()):
		var list := CodexData.entries_for_module(CodexData.MODULES[mod_idx].id)
		for idx in range(list.size()):
			if list[idx].id == entry_id:
				_select_module(mod_idx, false)
				_select_entry(idx, false)
				return true
	return false


func current_entry() -> Dictionary:
	if _entry_index >= 0 and _entry_index < _current_entries.size():
		return _current_entries[_entry_index]
	return {}


func stage_node() -> CodexStage:
	return _stage


func tutorial_node() -> TutorialOverlay:
	return _tutorial_view


func _select_module(index: int, focus_entry: bool) -> void:
	_module_index = clampi(index, 0, CodexData.MODULES.size() - 1)
	for i in range(_module_buttons.size()):
		_module_buttons[i].set_pressed_no_signal(i == _module_index)

	var mod: Dictionary = CodexData.MODULES[_module_index]
	var is_tutorial: bool = mod.id == "tutorial"
	_left_rail.visible = not is_tutorial
	_right_pane.visible = not is_tutorial
	_tutorial_view.visible = is_tutorial
	if is_tutorial:
		_current_entries = []
		_tutorial_view.set_page(0)
		return
	_current_entries = CodexData.entries_for_module(mod.id)
	_rebuild_entry_list()
	_select_entry(0, focus_entry)


func _rebuild_entry_list() -> void:
	for child in _entry_list.get_children():
		child.queue_free()
	_entry_buttons.clear()

	var last_group := ""
	var show_groups: bool = CodexData.MODULES[_module_index].id == "settings"
	for i in range(_current_entries.size()):
		var entry: Dictionary = _current_entries[i]
		if show_groups and entry.group != last_group:
			last_group = entry.group
			var header := Label.new()
			header.text = "— %s —" % last_group
			header.theme_type_variation = &"Muted"
			header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			header.add_theme_font_size_override(&"font_size", 13)
			_entry_list.add_child(header)

		var btn := Button.new()
		btn.name = "Entry_" + entry.id
		btn.toggle_mode = true
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.custom_minimum_size = Vector2(0, 40)
		btn.text = "%s · %s" % [entry.id, entry.title]
		btn.pressed.connect(_on_entry_button_pressed.bind(i))
		btn.focus_entered.connect(_on_entry_focused.bind(i))
		GameAudio.bind_button(btn)
		_entry_list.add_child(btn)
		_entry_buttons.append(btn)


func _on_entry_button_pressed(index: int) -> void:
	_select_entry(index, false)


func _on_entry_focused(index: int) -> void:
	if index != _entry_index:
		_select_entry(index, false)


func _step_entry(delta: int) -> void:
	if _current_entries.is_empty():
		return
	var next := clampi(_entry_index + delta, 0, _current_entries.size() - 1)
	if next != _entry_index:
		GameAudio.play(&"ui_management_page")
		_select_entry(next, true)


func _select_entry(index: int, grab_focus_now: bool) -> void:
	if _current_entries.is_empty():
		return
	_entry_index = clampi(index, 0, _current_entries.size() - 1)
	for i in range(_entry_buttons.size()):
		_entry_buttons[i].set_pressed_no_signal(i == _entry_index)
	if grab_focus_now and _entry_index < _entry_buttons.size():
		_entry_buttons[_entry_index].grab_focus()
		_entry_scroll.ensure_control_visible(_entry_buttons[_entry_index])

	var entry: Dictionary = _current_entries[_entry_index]
	_render_entry(entry)


func _render_entry(entry: Dictionary) -> void:
	_detail_title.text = entry.title
	_detail_subtitle.text = "%s · %s　｜　%s" % [entry.id, entry.group, entry.subtitle]
	_stage.show_visual(entry.visual)

	for child in _detail_meta.get_children():
		child.queue_free()
	for chip_text: String in entry.get("tags", []):
		_detail_meta.add_child(_make_chip(chip_text, Color(0.20, 0.28, 0.30, 1.0), Color(0.97, 0.94, 0.87, 1.0)))

	for child in _detail_sections.get_children():
		child.queue_free()
	for section: Dictionary in entry.sections:
		_detail_sections.add_child(_make_section_card(section))

	_detail_scroll.scroll_vertical = 0


func _make_chip(text: String, bg: Color, fg: Color) -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.corner_radius_top_left = 4
	style.corner_radius_top_right = 4
	style.corner_radius_bottom_right = 4
	style.corner_radius_bottom_left = 4
	style.content_margin_left = 8.0
	style.content_margin_right = 8.0
	style.content_margin_top = 3.0
	style.content_margin_bottom = 3.0
	style.anti_aliasing = false
	panel.add_theme_stylebox_override(&"panel", style)
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override(&"font_size", 13)
	label.add_theme_color_override(&"font_color", fg)
	panel.add_child(label)
	return panel


func _make_section_card(section: Dictionary) -> PanelContainer:
	var tag: String = section.tag
	var spec: Dictionary = TAG_STYLE.get(tag, TAG_STYLE["史实"])

	var card := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = spec.card_bg
	style.border_width_left = 4
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.border_color = spec.border
	style.corner_radius_top_left = 5
	style.corner_radius_top_right = 5
	style.corner_radius_bottom_right = 5
	style.corner_radius_bottom_left = 5
	style.content_margin_left = 14.0
	style.content_margin_right = 14.0
	style.content_margin_top = 10.0
	style.content_margin_bottom = 10.0
	style.anti_aliasing = false
	card.add_theme_stylebox_override(&"panel", style)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override(&"separation", 6)
	card.add_child(vbox)

	var head_row := HBoxContainer.new()
	head_row.add_theme_constant_override(&"separation", 10)
	vbox.add_child(head_row)
	head_row.add_child(_make_chip("〔%s〕" % tag, spec.badge_bg, Color(1.0, 0.97, 0.91)))

	var heading: String = section.get("heading", "")
	if not heading.is_empty():
		var hlabel := Label.new()
		hlabel.text = heading
		hlabel.theme_type_variation = &"Heading"
		hlabel.add_theme_font_size_override(&"font_size", 18)
		head_row.add_child(hlabel)

	var body := Label.new()
	body.text = section.text
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_font_size_override(&"font_size", 16)
	body.add_theme_constant_override(&"line_spacing", 5)
	if tag == "原文":
		body.add_theme_color_override(&"font_color", Color(0.27, 0.11, 0.08, 1.0))
	vbox.add_child(body)
	return card


func _return_to_menu() -> void:
	if back_requested.has_connections():
		back_requested.emit()
	else:
		get_tree().change_scene_to_file(MAIN_MENU_SCENE)
