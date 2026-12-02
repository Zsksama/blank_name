extends CenterContainer

const MAIN_MENU := "res://Scenes/main_menu.tscn"

var toggle_pause: Callable
var _resume: Button
var _progress: Label
var _settings: VBoxContainer
var _volume: HSlider


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 300.0
	add_child(panel)
	var margins := MarginContainer.new()
	for side in [&"margin_left", &"margin_right", &"margin_top", &"margin_bottom"]:
		margins.add_theme_constant_override(side, 20)
	panel.add_child(margins)
	var actions := VBoxContainer.new()
	actions.add_theme_constant_override(&"separation", 9)
	margins.add_child(actions)
	var title := Label.new()
	title.text = "战斗暂停"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override(&"font_size", 24)
	actions.add_child(title)
	_progress = Label.new()
	_progress.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	actions.add_child(_progress)
	_resume = _add_button(actions, &"Resume", "继续", toggle_pause)
	_add_button(actions, &"Settings", "设置", _toggle_settings)
	_settings = VBoxContainer.new()
	actions.add_child(_settings)
	var caption := Label.new()
	caption.text = "总音量"
	_settings.add_child(caption)
	_volume = HSlider.new()
	_volume.name = "MasterVolume"
	_volume.max_value = 1.0
	_volume.step = 0.01
	_volume.custom_minimum_size.y = 24.0
	_volume.value_changed.connect(_set_master_volume)
	_settings.add_child(_volume)
	_add_button(actions, &"MainMenu", "返回主菜单", _return_to_main_menu)
	_add_button(actions, &"Quit", "退出游戏", func(): get_tree().quit())
	hide()


func set_progress(level: String, light: int, fort_ratio: float) -> void:
	_progress.text = "%s · 灯火 %d · 堡 %d%%" % [level, light, roundi(fort_ratio * 100.0)]


func set_open(open: bool) -> void:
	visible = open
	_settings.hide()
	if open:
		var master := AudioServer.get_bus_index(&"Master")
		_volume.set_value_no_signal(0.0 if AudioServer.is_bus_mute(master) else db_to_linear(AudioServer.get_bus_volume_db(master)))
		_resume.grab_focus()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo \
		and (event.keycode == KEY_ESCAPE or event.physical_keycode == KEY_ESCAPE) and toggle_pause.call():
		get_viewport().set_input_as_handled()


func _add_button(parent: Control, id: StringName, label: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = id
	button.text = label
	button.custom_minimum_size.y = 35.0
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _toggle_settings() -> void:
	_settings.visible = not _settings.visible
	if _settings.visible:
		_volume.grab_focus()


func _set_master_volume(value: float) -> void:
	var master := AudioServer.get_bus_index(&"Master")
	AudioServer.set_bus_mute(master, value <= 0.0)
	if value > 0.0:
		AudioServer.set_bus_volume_db(master, linear_to_db(value))


func _return_to_main_menu() -> void:
	var tree := get_tree()
	if tree.change_scene_to_file(MAIN_MENU) == OK:
		tree.paused = false
