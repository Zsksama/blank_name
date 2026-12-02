extends Control

const SHOW_CONTINUE := false
const SHOW_CODEX := true

const BATTLE_SCENE := "res://Scenes/battle.tscn"
const CODEX_SCENE := "res://Scenes/codex.tscn"
const SETTINGS_PATH := "user://settings.cfg"

const DEFAULT_MASTER := 80
const DEFAULT_BGM := 70
const DEFAULT_SFX := 80
const DEFAULT_VOICE := 90
const DEFAULT_FULLSCREEN := true
const DEFAULT_DIFFICULTY := "normal"

const BUS_BASE_DB := {
	&"Master": 0.0,
	&"BGM": -6.0,
	&"SFX": 0.0,
	&"UI": -1.0,
	&"Ambient": -4.0,
	&"Voice": -6.0,
}

const LanternArt := preload("res://Scripts/ui/lantern_art.gd")
const PlayerOars := preload("res://Scripts/Combat/player_oars.gd")
const SHIP_SHEET := preload("res://Assets/Art/Characters/player_ship_sails.png")
const BOW_WAKE_SHEET := preload("res://Assets/Art/Effects/Enemy/fx_bow_wake.png")
const STERN_TRAIL_SHEET := preload("res://Assets/Art/Effects/Enemy/fx_stern_trail.png")
const FORT_ART := preload("res://Assets/Art/Environment/fort_coastal_intact.png")


class SeaShowcase extends Control:
	var _clock := 0.0
	var _ship_pivot: Node2D
	var _ship_sprite: Sprite2D
	var _reflection: Sprite2D
	var _oars: Node2D
	var _bow_wake: AnimatedSprite2D
	var _stern_trail: AnimatedSprite2D
	var _fort_tex: AtlasTexture
	var _scrim_grad: GradientTexture2D

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_scrim_grad = GradientTexture2D.new()
		_scrim_grad.width = 256
		_scrim_grad.height = 1
		_scrim_grad.fill = GradientTexture2D.FILL_LINEAR
		_scrim_grad.fill_from = Vector2(0.0, 0.5)
		_scrim_grad.fill_to = Vector2(1.0, 0.5)
		var grad := Gradient.new()
		grad.set_color(0, Color(0.05, 0.09, 0.13, 0.54))
		grad.set_color(1, Color(0.05, 0.09, 0.13, 0.0))
		grad.add_point(0.55, Color(0.05, 0.09, 0.13, 0.24))
		_scrim_grad.gradient = grad
		_fort_tex = AtlasTexture.new()
		_fort_tex.atlas = FORT_ART
		_fort_tex.region = Rect2(0, 0, 112, 360)
		_fort_tex.filter_clip = true

		var ship_frame := AtlasTexture.new()
		ship_frame.atlas = SHIP_SHEET
		ship_frame.region = Rect2(0, 0, 64, 64)
		ship_frame.filter_clip = true

		_ship_pivot = Node2D.new()
		_ship_pivot.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(_ship_pivot)

		_reflection = Sprite2D.new()
		_reflection.texture = ship_frame
		_reflection.flip_v = true
		_reflection.modulate = Color(0.55, 0.72, 0.78, 0.24)
		_reflection.position = Vector2(0.0, 50.0)
		_reflection.scale = Vector2(1.0, 0.72)
		_ship_pivot.add_child(_reflection)

		_stern_trail = _make_strip(STERN_TRAIL_SHEET, 3, 6.0)
		_stern_trail.flip_h = true
		_stern_trail.position = Vector2(-30.0, 23.0)
		_stern_trail.scale = Vector2(1.45, 1.15)
		_stern_trail.modulate = Color(0.88, 0.96, 1.0, 0.76)
		_ship_pivot.add_child(_stern_trail)

		_ship_sprite = Sprite2D.new()
		_ship_sprite.texture = ship_frame
		_ship_pivot.add_child(_ship_sprite)

		_oars = PlayerOars.new()
		_ship_sprite.add_child(_oars)

		_bow_wake = _make_strip(BOW_WAKE_SHEET, 4, 8.0)
		_bow_wake.flip_h = true
		_bow_wake.position = Vector2(27.0, 19.0)
		_bow_wake.scale = Vector2(1.05, 1.05)
		_ship_pivot.add_child(_bow_wake)

	func _process(delta: float) -> void:
		_clock += delta
		var view := size
		if view.x <= 1.0 or view.y <= 1.0:
			return
		var horizon := view.y * 0.44
		var ship_scale := clampf(view.y / 720.0 * 3.1, 2.2, 4.4)
		var base_x := view.x * 0.71
		var base_y := horizon + (view.y - horizon) * 0.41
		var bob := sin(_clock * 1.85) * 6.5 + sin(_clock * 0.92) * 2.5
		var sway_x := sin(_clock * 0.65) * 10.0
		var tilt := sin(_clock * 1.45 + 0.55) * 0.048
		_ship_pivot.position = Vector2(base_x + sway_x, base_y + bob)
		_ship_pivot.scale = Vector2.ONE * ship_scale
		_ship_pivot.rotation = tilt
		# Gentle sail billow breathing + rhythmic rowing.
		_ship_sprite.scale = Vector2(1.0 + sin(_clock * 2.4) * 0.022, 1.0 + cos(_clock * 1.9) * 0.015)
		_reflection.position.y = 48.0 - bob * 0.16
		_oars.update_stroke(delta, 1.0, 1.15)
		queue_redraw()

	func _draw() -> void:
		var view := size
		if view.x <= 1.0 or view.y <= 1.0:
			return
		var horizon := view.y * 0.44

		# Atmospheric horizon mist blending sky into coastal sea.
		draw_rect(Rect2(0.0, 0.0, view.x, horizon), Color(0.08, 0.14, 0.20, 0.34))
		draw_rect(Rect2(0.0, horizon - 28.0, view.x, 42.0), Color(0.86, 0.77, 0.60, 0.14))

		# Layered sinusoidal coastal sea bands.
		var band_colors := [
			Color(0.14, 0.25, 0.31, 0.96),
			Color(0.11, 0.21, 0.27, 0.97),
			Color(0.09, 0.17, 0.23, 0.98),
			Color(0.07, 0.14, 0.19, 1.0),
		]
		var steps := 36
		for band in range(band_colors.size()):
			var t0 := float(band) / float(band_colors.size())
			var y_base := lerpf(horizon, view.y * 0.86, t0)
			var amp := lerpf(2.2, 6.2, t0)
			var speed := lerpf(0.8, 1.55, t0)
			var freq := lerpf(0.014, 0.0085, t0)
			var poly := PackedVector2Array()
			var crest := PackedVector2Array()
			for i in range(steps + 1):
				var x := view.x * float(i) / float(steps)
				var y := y_base + sin(x * freq - _clock * speed + band * 1.4) * amp \
					+ cos(x * freq * 1.9 + _clock * speed * 0.6) * (amp * 0.35)
				poly.append(Vector2(x, y))
				crest.append(Vector2(x, y))
			poly.append(Vector2(view.x, view.y))
			poly.append(Vector2(0.0, view.y))
			draw_colored_polygon(poly, band_colors[band])
			draw_polyline(crest, Color(0.75, 0.84, 0.84, lerpf(0.24, 0.12, t0)), 1.6, true)

		# Subtle sunlit water glints drifting across the middle sea.
		for glint_idx in range(9):
			var gx := fposmod(view.x * (0.48 + float(glint_idx) * 0.067) - _clock * (12.0 + glint_idx * 1.7), view.x * 0.65) + view.x * 0.36
			var gy := horizon + 24.0 + float(glint_idx % 5) * ((view.y - horizon) * 0.16)
			var gw := 22.0 + float((glint_idx * 13) % 24)
			var alpha := 0.14 + 0.08 * sin(_clock * 2.0 + float(glint_idx))
			draw_line(Vector2(gx, gy), Vector2(gx + gw, gy), Color(0.95, 0.88, 0.70, alpha), 2.0)

		# Distant left stone bastion silhouette + warm watchtower lantern glow.
		var fort_h := view.y * 0.88
		var fort_w := fort_h * (112.0 / 360.0)
		var fort_rect := Rect2(-fort_w * 0.38, view.y - fort_h, fort_w, fort_h)
		draw_texture_rect(_fort_tex, fort_rect, false, Color(0.55, 0.62, 0.68, 0.42))
		var lamp_pos := Vector2(fort_rect.position.x + fort_w * 0.62, fort_rect.position.y + fort_h * 0.33)
		var pulse := 1.0 + 0.12 * sin(_clock * 2.8)
		draw_circle(lamp_pos, 18.0 * pulse, Color(0.98, 0.76, 0.32, 0.11))
		draw_circle(lamp_pos, 6.0 * pulse, Color(1.0, 0.86, 0.48, 0.38))

		# Animated waving masthead pennant attached to the live ship.
		var ship_scale := _ship_pivot.scale.x
		var mast_local := Vector2(-4.0, -25.0)
		var mast_world := _ship_pivot.position + mast_local.rotated(_ship_pivot.rotation) * ship_scale
		var flag_len := 15.0 * ship_scale
		var flag_h := 4.2 * ship_scale
		var flag_top := PackedVector2Array()
		var flag_bot := PackedVector2Array()
		for seg in range(7):
			var u := float(seg) / 6.0
			var wave := sin(_clock * 6.8 - u * 4.5) * (2.6 * ship_scale * u)
			var dx := -u * flag_len
			var taper := lerpf(1.0, 0.25, u)
			flag_top.append(mast_world + Vector2(dx, wave - flag_h * 0.5 * taper))
			flag_bot.append(mast_world + Vector2(dx, wave + flag_h * 0.5 * taper))
		flag_bot.reverse()
		flag_top.append_array(flag_bot)
		draw_colored_polygon(flag_top, Color(0.76, 0.24, 0.16, 0.94))
		draw_line(mast_world + Vector2(0, 2.0 * ship_scale), mast_world + Vector2(0, -flag_h * 0.6),
			Color(0.24, 0.15, 0.09), maxf(1.5, ship_scale * 0.5))

		# Smooth left-side coastal dark scrim so title & buttons remain crisp without banding.
		var scrim_w := minf(view.x * 0.54, 660.0)
		draw_texture_rect(_scrim_grad, Rect2(0.0, 0.0, scrim_w, view.y), false)

	static func _make_strip(sheet: Texture2D, count: int, fps: float) -> AnimatedSprite2D:
		var frames := SpriteFrames.new()
		frames.set_animation_speed(&"default", fps)
		var fw := sheet.get_width() / float(count)
		var fh := float(sheet.get_height())
		for i in range(count):
			var atlas := AtlasTexture.new()
			atlas.atlas = sheet
			atlas.region = Rect2(i * fw, 0.0, fw, fh)
			atlas.filter_clip = true
			frames.add_frame(&"default", atlas)
		var anim := AnimatedSprite2D.new()
		anim.sprite_frames = frames
		anim.play(&"default")
		return anim


var _cfg := ConfigFile.new()
var _selected_difficulty := DEFAULT_DIFFICULTY
var _difficulty_group := ButtonGroup.new()
var _difficulty_buttons: Dictionary[String, Button] = {}
var _active_modal: Control
var _return_focus: Control

@onready var _showcase_mount: Control = %ShowcaseMount
@onready var _title_block: Control = %TitleBlock
@onready var _lantern_icon: TextureRect = %LanternIcon
@onready var _start_btn: Button = %Start
@onready var _continue_btn: Button = %Continue
@onready var _codex_btn: Button = %Codex
@onready var _settings_btn: Button = %Settings
@onready var _quit_btn: Button = %Quit
@onready var _modal_scrim: ColorRect = %ModalScrim
@onready var _difficulty_panel: PanelContainer = %DifficultyPanel
@onready var _difficulty_easy: Button = %DifficultyEasy
@onready var _difficulty_normal: Button = %DifficultyNormal
@onready var _difficulty_hard: Button = %DifficultyHard
@onready var _difficulty_confirm: Button = %DifficultyConfirm
@onready var _difficulty_cancel: Button = %DifficultyCancel
@onready var _settings_panel: PanelContainer = %SettingsPanel
@onready var _master_slider: HSlider = %MasterVolume
@onready var _bgm_slider: HSlider = %BgmVolume
@onready var _sfx_slider: HSlider = %SfxVolume
@onready var _voice_slider: HSlider = %VoiceVolume
@onready var _master_value: Label = %MasterValue
@onready var _bgm_value: Label = %BgmValue
@onready var _sfx_value: Label = %SfxValue
@onready var _voice_value: Label = %VoiceValue
@onready var _fullscreen_toggle: CheckButton = %FullscreenToggle
@onready var _settings_close: Button = %SettingsClose


func _ready() -> void:
	GameAudio.stop_music(0.35)
	_lantern_icon.texture = LanternArt.frame("bright")

	var showcase := SeaShowcase.new()
	showcase.name = "SeaShowcase"
	_showcase_mount.add_child(showcase)

	_continue_btn.visible = SHOW_CONTINUE
	_codex_btn.visible = SHOW_CODEX

	_start_btn.pressed.connect(_open_difficulty_modal)
	_continue_btn.pressed.connect(_continue_campaign)
	_codex_btn.pressed.connect(_open_codex)
	_settings_btn.pressed.connect(_open_settings_modal)
	_quit_btn.pressed.connect(_quit)

	_difficulty_buttons = {
		"easy": _difficulty_easy,
		"normal": _difficulty_normal,
		"hard": _difficulty_hard,
	}
	for diff_key in _difficulty_buttons:
		var btn: Button = _difficulty_buttons[diff_key]
		btn.button_group = _difficulty_group
		btn.pressed.connect(_select_difficulty.bind(diff_key))
		btn.gui_input.connect(_on_difficulty_gui_input.bind(diff_key))

	_difficulty_confirm.pressed.connect(_confirm_difficulty)
	_difficulty_cancel.pressed.connect(_close_modal)
	_settings_close.pressed.connect(_close_modal)
	_modal_scrim.gui_input.connect(_on_scrim_input)

	for btn in [
		_start_btn, _continue_btn, _codex_btn, _settings_btn, _quit_btn,
		_difficulty_easy, _difficulty_normal, _difficulty_hard,
		_difficulty_confirm, _difficulty_cancel, _settings_close, _fullscreen_toggle,
	]:
		GameAudio.bind_button(btn)

	_master_slider.value_changed.connect(_on_master_changed)
	_bgm_slider.value_changed.connect(_on_bgm_changed)
	_sfx_slider.value_changed.connect(_on_sfx_changed)
	_voice_slider.value_changed.connect(_on_voice_changed)
	_fullscreen_toggle.toggled.connect(_on_fullscreen_toggled)
	_style_volume_sliders()

	_load_and_apply_settings(true)
	_play_title_intro()
	_start_btn.grab_focus()


func _input(event: InputEvent) -> void:
	if _active_modal == null:
		return
	if event is InputEventKey and event.pressed and not event.echo \
		and (event.keycode == KEY_ESCAPE or event.physical_keycode == KEY_ESCAPE):
		get_viewport().set_input_as_handled()
		GameAudio.play(&"ui_button_click")
		_close_modal()


func _play_title_intro() -> void:
	_title_block.modulate = Color(0.25, 0.22, 0.20, 0.0)
	var tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(_title_block, "modulate", Color.WHITE, 1.2)


func _open_difficulty_modal() -> void:
	_active_modal = _difficulty_panel
	_return_focus = _start_btn
	_settings_panel.hide()
	_difficulty_panel.show()
	_modal_scrim.show()
	_selected_difficulty = DEFAULT_DIFFICULTY
	_difficulty_normal.button_pressed = true
	_difficulty_normal.grab_focus()


func _select_difficulty(diff_key: String) -> void:
	_selected_difficulty = diff_key
	var btn: Button = _difficulty_buttons.get(diff_key)
	if btn != null:
		btn.button_pressed = true


func _on_difficulty_gui_input(event: InputEvent, diff_key: String) -> void:
	if event is InputEventMouseButton and event.pressed and event.double_click \
		and event.button_index == MOUSE_BUTTON_LEFT:
		_select_difficulty(diff_key)
		_confirm_difficulty()


func _confirm_difficulty() -> void:
	_cfg.load(SETTINGS_PATH)
	_cfg.set_value("game", "difficulty", _selected_difficulty)
	_cfg.save(SETTINGS_PATH)
	get_tree().change_scene_to_file(BATTLE_SCENE)


func _continue_campaign() -> void:
	pass


func _open_codex() -> void:
	if ResourceLoader.exists(CODEX_SCENE):
		get_tree().change_scene_to_file(CODEX_SCENE)


func _open_settings_modal() -> void:
	_active_modal = _settings_panel
	_return_focus = _settings_btn
	_difficulty_panel.hide()
	_settings_panel.show()
	_modal_scrim.show()
	_sync_settings_controls()
	_master_slider.grab_focus()


func _close_modal() -> void:
	_modal_scrim.hide()
	_difficulty_panel.hide()
	_settings_panel.hide()
	_active_modal = null
	if is_instance_valid(_return_focus) and _return_focus.visible:
		_return_focus.grab_focus()
	else:
		_start_btn.grab_focus()


func _on_scrim_input(event: InputEvent) -> void:
	if _active_modal == null:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if not _active_modal.get_global_rect().has_point(event.global_position):
			_close_modal()


func _quit() -> void:
	get_tree().quit()


func _load_and_apply_settings(apply_window_mode: bool) -> void:
	_cfg = ConfigFile.new()
	_cfg.load(SETTINGS_PATH)
	var master := clampi(int(_cfg.get_value("audio", "master", DEFAULT_MASTER)), 0, 100)
	var bgm := clampi(int(_cfg.get_value("audio", "bgm", DEFAULT_BGM)), 0, 100)
	var sfx := clampi(int(_cfg.get_value("audio", "sfx", DEFAULT_SFX)), 0, 100)
	var voice := clampi(int(_cfg.get_value("audio", "voice", DEFAULT_VOICE)), 0, 100)
	var fullscreen := bool(_cfg.get_value("display", "fullscreen", DEFAULT_FULLSCREEN))

	_apply_bus_percent(&"Master", float(master))
	_apply_bus_percent(&"BGM", float(bgm))
	_apply_sfx_group(float(sfx))
	_apply_bus_percent(&"Voice", float(voice))
	if apply_window_mode and _should_apply_startup_window_mode():
		_apply_fullscreen(fullscreen)
	_sync_settings_controls()


func _sync_settings_controls() -> void:
	var master := clampi(int(_cfg.get_value("audio", "master", DEFAULT_MASTER)), 0, 100)
	var bgm := clampi(int(_cfg.get_value("audio", "bgm", DEFAULT_BGM)), 0, 100)
	var sfx := clampi(int(_cfg.get_value("audio", "sfx", DEFAULT_SFX)), 0, 100)
	var voice := clampi(int(_cfg.get_value("audio", "voice", DEFAULT_VOICE)), 0, 100)
	var fullscreen := bool(_cfg.get_value("display", "fullscreen", DEFAULT_FULLSCREEN))

	_master_slider.set_value_no_signal(float(master))
	_bgm_slider.set_value_no_signal(float(bgm))
	_sfx_slider.set_value_no_signal(float(sfx))
	_voice_slider.set_value_no_signal(float(voice))
	_master_value.text = "%d%%" % master
	_bgm_value.text = "%d%%" % bgm
	_sfx_value.text = "%d%%" % sfx
	_voice_value.text = "%d%%" % voice
	_fullscreen_toggle.set_pressed_no_signal(fullscreen)
	_fullscreen_toggle.text = "开" if fullscreen else "关"


func _on_master_changed(value: float) -> void:
	var pct := clampi(roundi(value), 0, 100)
	_master_value.text = "%d%%" % pct
	_apply_bus_percent(&"Master", float(pct))
	_save_setting("audio", "master", pct)


func _on_bgm_changed(value: float) -> void:
	var pct := clampi(roundi(value), 0, 100)
	_bgm_value.text = "%d%%" % pct
	_apply_bus_percent(&"BGM", float(pct))
	_save_setting("audio", "bgm", pct)


func _on_sfx_changed(value: float) -> void:
	var pct := clampi(roundi(value), 0, 100)
	_sfx_value.text = "%d%%" % pct
	_apply_sfx_group(float(pct))
	_save_setting("audio", "sfx", pct)


func _on_voice_changed(value: float) -> void:
	var pct := clampi(roundi(value), 0, 100)
	_voice_value.text = "%d%%" % pct
	_apply_bus_percent(&"Voice", float(pct))
	_save_setting("audio", "voice", pct)


func _on_fullscreen_toggled(enabled: bool) -> void:
	_fullscreen_toggle.text = "开" if enabled else "关"
	_apply_fullscreen(enabled)
	_save_setting("display", "fullscreen", enabled)


func _save_setting(section: String, key: String, value: Variant) -> void:
	_cfg.load(SETTINGS_PATH)
	_cfg.set_value(section, key, value)
	_cfg.save(SETTINGS_PATH)


func _apply_sfx_group(percent: float) -> void:
	for bus_name: StringName in [&"SFX", &"UI", &"Ambient"]:
		_apply_bus_percent(bus_name, percent)


static func _apply_bus_percent(bus_name: StringName, percent: float) -> void:
	var index := AudioServer.get_bus_index(bus_name)
	if index < 0:
		return
	var linear := clampf(percent / 100.0, 0.0, 1.0)
	AudioServer.set_bus_mute(index, linear <= 0.0)
	if linear > 0.0:
		AudioServer.set_bus_volume_db(index, float(BUS_BASE_DB.get(bus_name, 0.0)) + linear_to_db(linear))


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

	for slider: HSlider in [_master_slider, _bgm_slider, _sfx_slider, _voice_slider]:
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
