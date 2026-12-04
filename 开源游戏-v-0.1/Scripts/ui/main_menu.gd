extends Control

const SHOW_CODEX := true

const BATTLE_SCENE := "res://Scenes/battle.tscn"
const CODEX_SCENE := "res://Scenes/codex.tscn"
const DEFAULT_DIFFICULTY := "normal"

const CampaignSave := preload("res://Scripts/Management/campaign_save.gd")
const ManagementRules := preload("res://Scripts/Management/management_rules.gd")
const SettingsPanel := preload("res://Scripts/ui/settings_panel.gd")
const TutorialOverlay := preload("res://Scripts/ui/tutorial_overlay.gd")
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
	var _ship_frames: Array[AtlasTexture] = []
	var _ship_frame_idx := 0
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
		_fort_tex.region = Rect2(0, 0, 224, 720)
		_fort_tex.filter_clip = true

		var row_count := maxi(1, int(SHIP_SHEET.get_height() / 64.0))
		for row in range(row_count):
			var frame := AtlasTexture.new()
			frame.atlas = SHIP_SHEET
			frame.region = Rect2(0, row * 64, 64, 64)
			frame.filter_clip = true
			_ship_frames.append(frame)
		var ship_frame := _ship_frames[0]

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
		if _ship_frames.size() > 1:
			var next_idx := int(floor(_clock * 4.5)) % _ship_frames.size()
			if next_idx != _ship_frame_idx:
				_ship_frame_idx = next_idx
				_ship_sprite.texture = _ship_frames[_ship_frame_idx]
				_reflection.texture = _ship_frames[_ship_frame_idx]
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

		# Distant left stone bastion silhouette + warm watchtower lantern glow aligned to upper watchtower window.
		var fort_h := view.y * 0.88
		var fort_w := fort_h * (112.0 / 360.0)
		var fort_rect := Rect2(0.0, view.y - fort_h, fort_w, fort_h)
		draw_texture_rect(_fort_tex, fort_rect, false, Color(0.55, 0.62, 0.68, 0.42))
		var lamp_pos := Vector2(fort_rect.position.x + fort_w * 0.176, fort_rect.position.y + fort_h * 0.072)
		var pulse := 1.0 + 0.12 * sin(_clock * 2.8)
		draw_circle(lamp_pos, 18.0 * pulse, Color(0.98, 0.76, 0.32, 0.12))
		draw_circle(lamp_pos, 6.0 * pulse, Color(1.0, 0.86, 0.48, 0.42))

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


var _selected_difficulty := DEFAULT_DIFFICULTY
var _inferno_cost_multiplier := ManagementRules.INFERNO_DEFAULT_MULTIPLIER
var _inferno_hull_multiplier := ManagementRules.INFERNO_DEFAULT_MULTIPLIER
var _difficulty_group := ButtonGroup.new()
var _difficulty_buttons: Dictionary[String, Button] = {}
var _difficulty_marks: Dictionary[String, Label] = {}
var _difficulty_titles: Dictionary[String, Label] = {}
var _active_modal: Control
var _return_focus: Control
var _difficulty_intro: Tween
var _tutorial_overlay: TutorialOverlay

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
@onready var _tutorial_btn: Button = %TutorialButton
@onready var _difficulty_easy: Button = %DifficultyEasy
@onready var _difficulty_normal: Button = %DifficultyNormal
@onready var _difficulty_hard: Button = %DifficultyHard
@onready var _difficulty_inferno: Button = %DifficultyInferno
@onready var _inferno_best: Label = %InfernoBest
@onready var _inferno_compact_values: Label = %InfernoCompactValues
@onready var _inferno_settings: PanelContainer = %InfernoSettings
@onready var _inferno_cost_slider: HSlider = %InfernoCostSlider
@onready var _inferno_cost_value: Label = %InfernoCostValue
@onready var _inferno_hull_slider: HSlider = %InfernoHullSlider
@onready var _inferno_hull_value: Label = %InfernoHullValue
@onready var _difficulty_confirm: Button = %DifficultyConfirm
@onready var _difficulty_cancel: Button = %DifficultyCancel
@onready var _settings_panel: SettingsPanel = %SettingsPanel
@onready var _overwrite_panel: PanelContainer = %OverwritePanel
@onready var _overwrite_cancel: Button = %OverwriteCancel
@onready var _overwrite_confirm: Button = %OverwriteConfirm


func _ready() -> void:
	GameAudio.stop_music(0.35)
	var audio := GameAudio.shared()
	if audio != null:
		audio.set_ambient_layer(&"ambient_wind", false, GameAudio.SILENT_DB, 0.25)
		audio.set_ambient_layer(&"ambient_storm_rain", false, GameAudio.SILENT_DB, 0.25)
		audio.set_ambient_layer(&"ambient_sea", true, -14.0, 0.8)
	_lantern_icon.texture = LanternArt.frame("bright")

	var showcase := SeaShowcase.new()
	showcase.name = "SeaShowcase"
	_showcase_mount.add_child(showcase)

	_continue_btn.visible = CampaignSave.load_session() != null
	_codex_btn.visible = SHOW_CODEX

	_start_btn.pressed.connect(_open_difficulty_modal)
	_continue_btn.pressed.connect(_continue_campaign)
	_codex_btn.pressed.connect(_open_codex)
	_settings_btn.pressed.connect(_open_settings_modal)
	_quit_btn.pressed.connect(_quit)
	_tutorial_btn.pressed.connect(_open_tutorial_modal)

	_tutorial_overlay = TutorialOverlay.new()
	_tutorial_overlay.name = "TutorialOverlay"
	_tutorial_overlay.custom_minimum_size = Vector2(960, 560)
	_tutorial_overlay.visible = false
	_tutorial_overlay.close_requested.connect(_close_tutorial_modal)
	_tutorial_overlay.start_requested.connect(_start_from_tutorial)
	_modal_scrim.get_node("Center").add_child(_tutorial_overlay)

	_difficulty_buttons = {
		"easy": _difficulty_easy,
		"normal": _difficulty_normal,
		"hard": _difficulty_hard,
		"inferno": _difficulty_inferno,
	}
	for diff_key in _difficulty_buttons:
		var btn: Button = _difficulty_buttons[diff_key]
		btn.button_group = _difficulty_group
		btn.pressed.connect(_select_difficulty.bind(diff_key))
		var mark := btn.find_child("Mark", true, false) as Label
		if mark != null:
			_difficulty_marks[diff_key] = mark
		var title_lbl := btn.find_child("Title", true, false) as Label
		if title_lbl != null:
			_difficulty_titles[diff_key] = title_lbl
		var settings: Dictionary = ManagementRules.DIFFICULTIES[diff_key]
		var details := get_node("%%%sDetails" % btn.name) as Label
		var cannon_rule := "火器不挡弹" if diff_key in ["easy", "normal"] else "火器挡弹"
		details.text = "出怪预算 ×%.1f　初始灯火 %d　兜底次数 %d\n开战自动修堡 +%d　敌方接舷战力 ×%.1f　%s" % [
			EnemySpawner.DIFFICULTY_MULTIPLIERS[diff_key], settings.light, settings.defeats_left,
			settings.fort_auto_repair, ManagementRules.ENEMY_BOARDING_MULTIPLIERS[diff_key], cannon_rule,
		]

	_inferno_cost_slider.min_value = ManagementRules.INFERNO_MIN_MULTIPLIER
	_inferno_cost_slider.max_value = ManagementRules.INFERNO_MAX_MULTIPLIER
	_inferno_cost_slider.step = ManagementRules.INFERNO_STEP
	_inferno_hull_slider.min_value = ManagementRules.INFERNO_MIN_MULTIPLIER
	_inferno_hull_slider.max_value = ManagementRules.INFERNO_MAX_MULTIPLIER
	_inferno_hull_slider.step = ManagementRules.INFERNO_STEP
	SettingsPanel.style_sliders([_inferno_cost_slider, _inferno_hull_slider])
	_inferno_cost_slider.value_changed.connect(_on_inferno_cost_changed)
	_inferno_hull_slider.value_changed.connect(_on_inferno_hull_changed)

	_difficulty_confirm.pressed.connect(_confirm_difficulty)
	_difficulty_cancel.pressed.connect(_close_modal)
	_overwrite_cancel.pressed.connect(_close_modal)
	_overwrite_confirm.pressed.connect(_start_campaign)
	_settings_panel.close_requested.connect(_close_modal)
	_modal_scrim.gui_input.connect(_on_scrim_input)

	for btn in [
		_start_btn, _continue_btn, _codex_btn, _settings_btn, _quit_btn, _tutorial_btn,
		_difficulty_easy, _difficulty_normal, _difficulty_hard, _difficulty_inferno,
		_difficulty_confirm, _difficulty_cancel, _overwrite_confirm, _overwrite_cancel,
	]:
		GameAudio.bind_button(btn)

	_settings_panel.apply_startup_settings()
	_play_title_intro()
	_start_btn.grab_focus()


func _exit_tree() -> void:
	var audio := GameAudio.shared()
	if audio != null:
		audio.set_ambient_layer(&"ambient_sea", false, GameAudio.SILENT_DB, 0.35)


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
	_return_focus = _start_btn
	_refresh_inferno_best()
	_reset_inferno_sliders()
	_set_modal(_difficulty_panel)
	_select_difficulty(DEFAULT_DIFFICULTY)
	_difficulty_normal.grab_focus()
	_play_difficulty_intro()


func _play_difficulty_intro() -> void:
	_difficulty_panel.pivot_offset = _difficulty_panel.size * 0.5
	_difficulty_panel.scale = Vector2(0.97, 0.94)
	_difficulty_panel.modulate.a = 0.0
	_modal_scrim.modulate.a = 0.0
	_difficulty_intro = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_difficulty_intro.tween_property(_modal_scrim, "modulate:a", 1.0, 0.26)
	_difficulty_intro.tween_property(_difficulty_panel, "modulate:a", 1.0, 0.30)
	_difficulty_intro.tween_property(_difficulty_panel, "scale", Vector2.ONE, 0.30)


func _refresh_inferno_best() -> void:
	var best := CampaignSave.load_inferno_best()
	if best.is_empty():
		_inferno_best.text = "最好成绩：暂无"
		return
	var seconds := floori(best.battle_time_ms / 1000.0)
	_inferno_best.text = "最好成绩：第 %d 关 · 用时 %02d:%02d" % [
		best.battle_id, floori(seconds / 60.0), seconds % 60,
	]


func _reset_inferno_sliders() -> void:
	_inferno_cost_multiplier = ManagementRules.INFERNO_DEFAULT_MULTIPLIER
	_inferno_hull_multiplier = ManagementRules.INFERNO_DEFAULT_MULTIPLIER
	_inferno_cost_slider.set_value_no_signal(_inferno_cost_multiplier)
	_inferno_hull_slider.set_value_no_signal(_inferno_hull_multiplier)
	_render_inferno_values()


func _on_inferno_cost_changed(value: float) -> void:
	_inferno_cost_multiplier = ManagementRules.resolve_inferno_multiplier(ManagementRules.INFERNO_DIFFICULTY, value)
	_render_inferno_values()


func _on_inferno_hull_changed(value: float) -> void:
	_inferno_hull_multiplier = ManagementRules.resolve_inferno_multiplier(ManagementRules.INFERNO_DIFFICULTY, value)
	_render_inferno_values()


func _render_inferno_values() -> void:
	_inferno_cost_value.text = "×%.1f" % _inferno_cost_multiplier
	_inferno_hull_value.text = "×%.1f" % _inferno_hull_multiplier
	_inferno_compact_values.text = "费用倍率 %s　敌人血量倍率 %s" % [_inferno_cost_value.text, _inferno_hull_value.text]


func _select_difficulty(diff_key: String) -> void:
	_selected_difficulty = diff_key
	for key in _difficulty_buttons:
		var selected := key == diff_key
		_difficulty_buttons[key].set_pressed_no_signal(selected)
		if _difficulty_marks.has(key):
			_difficulty_marks[key].text = "◆" if selected else "◇"
			_difficulty_marks[key].add_theme_color_override(&"font_color",
				Color("#ffe7ac") if selected else Color("#7d8e98"))
		if _difficulty_titles.has(key):
			_difficulty_titles[key].add_theme_color_override(&"font_color",
				Color("#ffe7ac") if selected else Color("#d8e0dc"))
	_inferno_settings.visible = _selected_difficulty == ManagementRules.INFERNO_DIFFICULTY
	_inferno_compact_values.visible = not _inferno_settings.visible


func _open_tutorial_modal() -> void:
	_set_modal(_tutorial_overlay)
	_tutorial_overlay.open_modal()


func _close_tutorial_modal() -> void:
	_set_modal(_difficulty_panel)
	_difficulty_buttons.get(_selected_difficulty, _difficulty_normal).grab_focus()


func _start_from_tutorial() -> void:
	_confirm_difficulty()


func _confirm_difficulty() -> void:
	if CampaignSave.load_session() != null:
		_set_modal(_overwrite_panel)
		_overwrite_cancel.grab_focus()
	else:
		_start_campaign()


func _start_campaign() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SettingsPanel.SETTINGS_PATH)
	cfg.set_value("game", "difficulty", _selected_difficulty)
	if _selected_difficulty == ManagementRules.INFERNO_DIFFICULTY:
		cfg.set_value("game", "inferno_cost_multiplier", _inferno_cost_multiplier)
		cfg.set_value("game", "inferno_enemy_hull_multiplier", _inferno_hull_multiplier)
	cfg.save(SettingsPanel.SETTINGS_PATH)
	_open_battle()


func _continue_campaign() -> void:
	var session := CampaignSave.load_session()
	if session == null:
		_continue_btn.hide()
		_start_btn.grab_focus()
		return
	_open_battle(session)


func _open_battle(session: RefCounted = null) -> void:
	var packed := load(BATTLE_SCENE) as PackedScene
	var battle := packed.instantiate()
	battle.campaign_autosave = true
	battle.management_session = session
	if session == null:
		battle.difficulty = _selected_difficulty
		if _selected_difficulty == ManagementRules.INFERNO_DIFFICULTY:
			battle.cost_multiplier = _inferno_cost_multiplier
			battle.enemy_hull_multiplier = _inferno_hull_multiplier
		battle.replace_autosave_on_open = true
	var error := get_tree().change_scene_to_node(battle)
	if error != OK:
		battle.free()
		push_error("无法进入战役（%d）" % error)


func _open_codex() -> void:
	if ResourceLoader.exists(CODEX_SCENE):
		get_tree().change_scene_to_file(CODEX_SCENE)


func _open_settings_modal() -> void:
	_return_focus = _settings_btn
	_set_modal(_settings_panel)
	_settings_panel.focus_first()


func _close_modal() -> void:
	if _active_modal == _overwrite_panel or _active_modal == _tutorial_overlay:
		_set_modal(_difficulty_panel)
		_difficulty_confirm.grab_focus()
		return
	_set_modal(null)
	if is_instance_valid(_return_focus) and _return_focus.visible:
		_return_focus.grab_focus()
	else:
		_start_btn.grab_focus()


func _set_modal(panel: Control) -> void:
	if _difficulty_intro != null:
		_difficulty_intro.kill()
		_difficulty_intro = null
		_difficulty_panel.scale = Vector2.ONE
		_difficulty_panel.modulate.a = 1.0
		_modal_scrim.modulate.a = 1.0
	_active_modal = panel
	_modal_scrim.visible = panel != null
	_difficulty_panel.visible = panel == _difficulty_panel
	_overwrite_panel.visible = panel == _overwrite_panel
	_settings_panel.visible = panel == _settings_panel
	if _tutorial_overlay != null:
		_tutorial_overlay.visible = panel == _tutorial_overlay
	for button: Button in %Actions.get_children():
		button.focus_mode = Control.FOCUS_ALL if panel == null else Control.FOCUS_NONE


func _on_scrim_input(event: InputEvent) -> void:
	if _active_modal == null:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if not _active_modal.get_global_rect().has_point(event.global_position):
			_close_modal()


func _quit() -> void:
	get_tree().quit()
