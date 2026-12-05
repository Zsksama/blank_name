extends CenterContainer

const MAIN_MENU := "res://Scenes/main_menu.tscn"
const CODEX_SCENE := "res://Scenes/codex.tscn"
const SETTINGS_SCENE := preload("res://Scenes/settings_panel.tscn")
const SettingsPanel := preload("res://Scripts/ui/settings_panel.gd")

var title_text := "战斗暂停"
var toggle_pause: Callable
var save_before_exit: Callable
var _actions_panel: PanelContainer
var _title: Label
var _resume: Button
var _settings_button: Button
var _codex_button: Button
var _progress: Label
var _error: Label
var _settings: SettingsPanel
var _codex: Control


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_actions_panel = PanelContainer.new()
	_actions_panel.custom_minimum_size.x = 300.0
	add_child(_actions_panel)
	var margins := MarginContainer.new()
	for side in [&"margin_left", &"margin_right", &"margin_top", &"margin_bottom"]:
		margins.add_theme_constant_override(side, 20)
	_actions_panel.add_child(margins)
	var actions := VBoxContainer.new()
	actions.add_theme_constant_override(&"separation", 9)
	margins.add_child(actions)
	_title = Label.new()
	_title.text = title_text
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override(&"font_size", 24)
	actions.add_child(_title)
	_progress = Label.new()
	_progress.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	actions.add_child(_progress)
	_resume = _add_button(actions, &"Resume", "继续", toggle_pause)
	_settings_button = _add_button(actions, &"Settings", "设置", _open_settings)
	_codex_button = _add_button(actions, &"Codex", "图鉴", _open_codex)
	_add_button(actions, &"MainMenu", "返回主菜单", _return_to_main_menu)
	_add_button(actions, &"Quit", "退出游戏", _quit_game)
	_error = Label.new()
	_error.text = "自动存档失败，请重试。"
	_error.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_error.hide()
	actions.add_child(_error)
	_settings = SETTINGS_SCENE.instantiate()
	_settings.hide()
	_settings.close_requested.connect(_close_settings)
	add_child(_settings)
	hide()


func set_progress(level: String, light: int, fort_ratio: float) -> void:
	_progress.text = "%s · 灯火 %d · 堡 %d%%" % [level, light, roundi(fort_ratio * 100.0)]


func set_open(open: bool) -> void:
	if not open and is_instance_valid(_codex):
		_close_codex()
	visible = open
	_settings.hide()
	_actions_panel.show()
	_error.hide()
	if open:
		_resume.grab_focus()


func _input(event: InputEvent) -> void:
	if is_instance_valid(_codex) or not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode != KEY_ESCAPE and event.physical_keycode != KEY_ESCAPE:
		return
	if _settings.visible:
		_close_settings()
	elif not toggle_pause.call():
		return
	get_viewport().set_input_as_handled()


func _add_button(parent: Control, id: StringName, label: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = id
	button.text = label
	button.custom_minimum_size.y = 35.0
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _open_settings() -> void:
	_actions_panel.hide()
	_settings.show()
	_settings.focus_first()


func _close_settings() -> void:
	_settings.hide()
	_actions_panel.show()
	_settings_button.grab_focus()


func _open_codex() -> void:
	var packed := load(CODEX_SCENE) as PackedScene
	_codex = packed.instantiate()
	_codex.back_requested.connect(_close_codex)
	_codex.process_mode = Node.PROCESS_MODE_ALWAYS
	hide()
	get_parent().add_child(_codex)


func _close_codex() -> void:
	_codex.hide()
	_codex.queue_free()
	_codex = null
	show()
	_codex_button.grab_focus()


func _save_progress() -> bool:
	if save_before_exit.is_valid() and save_before_exit.call() != OK:
		_error.show()
		return false
	return true


func _return_to_main_menu() -> void:
	if not _save_progress():
		return
	var tree := get_tree()
	if tree.change_scene_to_file(MAIN_MENU) == OK:
		tree.paused = false


func _quit_game() -> void:
	if _save_progress():
		get_tree().quit()
