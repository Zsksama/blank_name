extends PanelContainer

signal close_requested

const SETTINGS_PATH := "user://settings.cfg"
const DEFAULT_VOLUMES := {"master": 80, "bgm": 70, "sfx": 80, "voice": 90}
const DEFAULT_FULLSCREEN := true

const AUDIO_BUSES := {
	"master": {&"Master": 0.0},
	"bgm": {&"BGM": -6.0},
	"sfx": {&"SFX": 0.0, &"UI": -1.0, &"Ambient": -4.0},
	"voice": {&"Voice": -6.0},
}

@onready var _sliders := {
	"master": %MasterVolume, "bgm": %BgmVolume, "sfx": %SfxVolume, "voice": %VoiceVolume,
}
@onready var _labels := {
	"master": %MasterValue, "bgm": %BgmValue, "sfx": %SfxValue, "voice": %VoiceValue,
}
@onready var _fullscreen: CheckButton = %FullscreenToggle
@onready var _close: Button = %SettingsClose


func _ready() -> void:
	for key: String in _sliders:
		_sliders[key].value_changed.connect(_on_volume_changed.bind(key))
	_fullscreen.toggled.connect(_on_fullscreen_toggled)
	_close.pressed.connect(close_requested.emit)
	GameAudio.bind_button(_fullscreen)
	GameAudio.bind_button(_close)
	_style_volume_sliders()
	_sync_controls()


func apply_startup_settings() -> void:
	var cfg := _load_config()
	for key: String in AUDIO_BUSES:
		_apply_volume(key, _get_volume(cfg, key))
	if _should_apply_startup_window_mode():
		_apply_fullscreen(cfg.get_value("display", "fullscreen", DEFAULT_FULLSCREEN))


func focus_first() -> void:
	_sync_controls()
	_sliders.master.grab_focus()


func _sync_controls() -> void:
	var cfg := _load_config()
	for key: String in _sliders:
		var percent := _get_volume(cfg, key)
		_sliders[key].set_value_no_signal(percent)
		_labels[key].text = "%d%%" % percent
	var fullscreen: bool = cfg.get_value("display", "fullscreen", DEFAULT_FULLSCREEN)
	_fullscreen.set_pressed_no_signal(fullscreen)
	_fullscreen.text = "开" if fullscreen else "关"


func _on_volume_changed(value: float, key: String) -> void:
	var percent := clampi(roundi(value), 0, 100)
	_labels[key].text = "%d%%" % percent
	_apply_volume(key, percent)
	_save_setting("audio", key, percent)


func _on_fullscreen_toggled(enabled: bool) -> void:
	_fullscreen.text = "开" if enabled else "关"
	_apply_fullscreen(enabled)
	_save_setting("display", "fullscreen", enabled)


static func _get_volume(cfg: ConfigFile, key: String) -> int:
	return clampi(int(cfg.get_value("audio", key, DEFAULT_VOLUMES[key])), 0, 100)


static func _load_config() -> ConfigFile:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	return cfg


static func _save_setting(section: String, key: String, value: Variant) -> void:
	var cfg := _load_config()
	cfg.set_value(section, key, value)
	cfg.save(SETTINGS_PATH)


static func _apply_volume(key: String, percent: int) -> void:
	for bus_name: StringName in AUDIO_BUSES[key]:
		var index := AudioServer.get_bus_index(bus_name)
		if index < 0:
			continue
		AudioServer.set_bus_mute(index, percent == 0)
		if percent > 0:
			AudioServer.set_bus_volume_db(index, AUDIO_BUSES[key][bus_name] + linear_to_db(percent / 100.0))


static func _apply_fullscreen(enabled: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if enabled else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != mode:
		DisplayServer.window_set_mode(mode)


static func _should_apply_startup_window_mode() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	for arg in OS.get_cmdline_args():
		if arg == "--windowed" or arg == "-w" or arg == "--resolution" or arg.begins_with("--resolution="):
			return false
	return true


func _style_volume_sliders() -> void:
	style_sliders(_sliders.values())


static func style_sliders(sliders: Array) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.82, 0.77, 0.66, 1.0)
	track.border_width_left = 1
	track.border_width_top = 1
	track.border_width_right = 1
	track.border_width_bottom = 1
	track.border_color = Color(0.30, 0.27, 0.22, 0.9)
	track.corner_radius_top_left = 4
	track.corner_radius_top_right = 4
	track.corner_radius_bottom_right = 4
	track.corner_radius_bottom_left = 4
	track.content_margin_top = 4.0
	track.content_margin_bottom = 4.0

	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.64, 0.20, 0.14, 1.0)
	fill.corner_radius_top_left = 4
	fill.corner_radius_top_right = 4
	fill.corner_radius_bottom_right = 4
	fill.corner_radius_bottom_left = 4
	fill.content_margin_top = 4.0
	fill.content_margin_bottom = 4.0

	var fill_hi := fill.duplicate() as StyleBoxFlat
	fill_hi.bg_color = Color(0.76, 0.27, 0.17, 1.0)

	var knob := _make_knob_texture(Color(0.20, 0.17, 0.15, 1.0), Color(0.95, 0.85, 0.60, 1.0))
	var knob_hi := _make_knob_texture(Color(0.58, 0.16, 0.11, 1.0), Color(1.0, 0.92, 0.68, 1.0))

	for slider in sliders:
		if slider is HSlider:
			slider.add_theme_stylebox_override(&"slider", track)
			slider.add_theme_stylebox_override(&"grabber_area", fill)
			slider.add_theme_stylebox_override(&"grabber_area_highlight", fill_hi)
			slider.add_theme_icon_override(&"grabber", knob)
			slider.add_theme_icon_override(&"grabber_highlight", knob_hi)


static func _make_knob_texture(outer: Color, inner: Color) -> ImageTexture:
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var center := Vector2(7.5, 7.5)
	for y in range(16):
		for x in range(16):
			var d := Vector2(float(x), float(y)).distance_to(center)
			if d <= 4.4:
				img.set_pixel(x, y, inner)
			elif d <= 7.0:
				img.set_pixel(x, y, outer)
	return ImageTexture.create_from_image(img)
