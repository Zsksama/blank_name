extends SceneTree

const MAIN_MENU := preload("res://Scenes/main_menu.tscn")
const BATTLE := preload("res://Scenes/battle.tscn")
const ManagementRules := preload("res://Scripts/Management/management_rules.gd")
const SETTINGS_PATH := "user://settings.cfg"

var _checks := 0
var _failed := 0
var _backup_exists := false
var _backup_bytes := PackedByteArray()


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FAIL ", message)


func _run() -> void:
	_backup_settings()
	_test_voice_bus_default()
	await _test_menu_structure_and_modals()
	await _test_settings_persistence()
	await _test_difficulty_wiring_and_three_tiers()
	await _test_external_difficulty_override()
	await _test_inferno_ui_and_enemy_hull()
	_restore_settings()
	var audio := GameAudio.shared()
	if audio != null:
		audio.stop_all()
	print("Main menu checks: %d/%d passed" % [_checks - _failed, _checks])
	quit(int(_failed > 0))


func _backup_settings() -> void:
	if FileAccess.file_exists(SETTINGS_PATH):
		_backup_exists = true
		_backup_bytes = FileAccess.get_file_as_bytes(SETTINGS_PATH)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS_PATH))


func _restore_settings() -> void:
	var abs_path := ProjectSettings.globalize_path(SETTINGS_PATH)
	if _backup_exists:
		var file := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
		if file != null:
			file.store_buffer(_backup_bytes)
			file.close()
	elif FileAccess.file_exists(SETTINGS_PATH):
		DirAccess.remove_absolute(abs_path)


func _test_voice_bus_default() -> void:
	var voice_idx := AudioServer.get_bus_index(&"Voice")
	_check(voice_idx >= 0, "Voice audio bus exists in default_bus_layout.tres")
	if voice_idx >= 0:
		_check(is_equal_approx(AudioServer.get_bus_volume_db(voice_idx), -6.0)
			and AudioServer.get_bus_send(voice_idx) == &"Master",
			"Voice audio bus defaults to -6 dB routed to Master")


func _test_menu_structure_and_modals() -> void:
	var menu := MAIN_MENU.instantiate() as Control
	root.add_child(menu)
	await process_frame

	_check((menu.get_node("%TitleCN") as Label).text == "潮落灯明", "Title CN matches 潮落灯明")
	_check((menu.get_node("%TitleEN") as Label).text == "Tide Ebbs, Lamps Hold", "Title EN matches Tide Ebbs, Lamps Hold")
	_check((menu.get_node("%Tagline") as Label).text == "灯在，人就在", "Tagline matches 灯在，人就在")
	_check((menu.get_node("%VersionBadge") as Label).text == "v1.0 · AGPL-3.0 · 素材 CC-BY-4.0",
		"Bottom-right corner badge matches license spec")

	var start_btn := menu.get_node("%Start") as Button
	var continue_btn := menu.get_node("%Continue") as Button
	var codex_btn := menu.get_node("%Codex") as Button
	var settings_btn := menu.get_node("%Settings") as Button
	var quit_btn := menu.get_node("%Quit") as Button
	_check(start_btn.visible and settings_btn.visible and quit_btn.visible,
		"Start, Settings, and Quit buttons are visible")
	_check(continue_btn.text == "继续", "The main menu includes the Continue action")
	_check(codex_btn.visible == menu.SHOW_CODEX,
		"Codex button visibility tracks SHOW_CODEX constant")
	_check(menu.get_node("%Actions").get_child_count() == 5,
		"Main menu has exactly 5 action buttons and no Credits button")
	_check(menu.get_node("%ShowcaseMount").get_node_or_null("SeaShowcase") != null,
		"Live sea ship showcase mounts on main menu")

	# Layout bounds check at 1280x720 and 1920x1080
	for res: Vector2 in [Vector2(1280, 720), Vector2(1920, 1080)]:
		menu.size = res
		await process_frame
		var view_rect := Rect2(Vector2.ZERO, res)
		var title_rect := (menu.get_node("%TitleBlock") as Control).get_global_rect()
		var actions_rect := (menu.get_node("%Actions") as Control).get_global_rect()
		var badge_rect := (menu.get_node("%VersionBadge") as Control).get_global_rect()
		_check(view_rect.encloses(title_rect) and view_rect.encloses(actions_rect) and view_rect.encloses(badge_rect)
			and not actions_rect.intersects(badge_rect),
			"Main menu fits cleanly without overlap at %dx%d" % [int(res.x), int(res.y)])

	# Difficulty modal: default normal, cancel returns cleanly
	start_btn.pressed.emit()
	_check((menu.get_node("%DifficultyPanel") as Control).modulate.a < 1.0, "The difficulty panel fades in")
	await process_frame
	var diff_panel := menu.get_node("%DifficultyPanel") as Control
	var diff_normal := menu.get_node("%DifficultyNormal") as Button
	_check(diff_panel.visible and diff_normal.button_pressed and menu._selected_difficulty == "normal",
		"Difficulty modal opens with 常年 (normal) selected by default")
	_check(diff_normal.has_focus(), "Difficulty modal defaults focus onto 常年")
	(menu.get_node("%DifficultyCancel") as Button).pressed.emit()
	await process_frame
	_check(not diff_panel.visible and not (menu.get_node("%ModalScrim") as Control).visible,
		"Difficulty cancel button closes modal cleanly")

	menu.free()
	await process_frame


func _test_settings_persistence() -> void:
	var menu := MAIN_MENU.instantiate() as Control
	root.add_child(menu)
	await process_frame

	(menu.get_node("%Settings") as Button).pressed.emit()
	await process_frame
	var panel := menu.get_node("%SettingsPanel")
	var master := panel.get_node("%MasterVolume") as HSlider
	var bgm := panel.get_node("%BgmVolume") as HSlider
	var sfx := panel.get_node("%SfxVolume") as HSlider
	var voice := panel.get_node("%VoiceVolume") as HSlider
	var fullscreen := panel.get_node("%FullscreenToggle") as CheckButton
	_check(int(master.value) == 80 and int(bgm.value) == 70 and int(sfx.value) == 80
		and int(voice.value) == 90 and fullscreen.button_pressed,
		"Fresh settings defaults match 80 / 70 / 80 / 90 / Fullscreen ON")

	# Modify all 5 settings and verify immediate bus changes
	master.value = 50.0
	bgm.value = 40.0
	sfx.value = 0.0
	voice.value = 60.0
	fullscreen.button_pressed = false
	await process_frame

	var master_idx := AudioServer.get_bus_index(&"Master")
	var bgm_idx := AudioServer.get_bus_index(&"BGM")
	var sfx_idx := AudioServer.get_bus_index(&"SFX")
	var ui_idx := AudioServer.get_bus_index(&"UI")
	var amb_idx := AudioServer.get_bus_index(&"Ambient")
	var voice_idx := AudioServer.get_bus_index(&"Voice")
	_check(is_equal_approx(AudioServer.get_bus_volume_db(master_idx), linear_to_db(0.5)),
		"Master slider immediately sets Master bus dB")
	_check(is_equal_approx(AudioServer.get_bus_volume_db(bgm_idx), -6.0 + linear_to_db(0.4)),
		"BGM slider immediately sets BGM bus dB relative to base mix")
	_check(AudioServer.is_bus_mute(sfx_idx) and AudioServer.is_bus_mute(ui_idx) and AudioServer.is_bus_mute(amb_idx),
		"SFX slider at 0 mutes SFX, UI, and Ambient buses together")
	sfx.value = 65.0
	await process_frame
	_check(not AudioServer.is_bus_mute(sfx_idx) and not AudioServer.is_bus_mute(ui_idx) and not AudioServer.is_bus_mute(amb_idx)
		and is_equal_approx(AudioServer.get_bus_volume_db(sfx_idx), linear_to_db(0.65))
		and is_equal_approx(AudioServer.get_bus_volume_db(ui_idx), -1.0 + linear_to_db(0.65))
		and is_equal_approx(AudioServer.get_bus_volume_db(amb_idx), -4.0 + linear_to_db(0.65)),
		"SFX slider adjusts SFX, UI, and Ambient buses together")
	_check(is_equal_approx(AudioServer.get_bus_volume_db(voice_idx), -6.0 + linear_to_db(0.6)),
		"Voice slider immediately sets Voice bus dB")
	menu.free()
	await process_frame

	# Re-instantiate main menu to verify persistence across restart
	var reloaded := MAIN_MENU.instantiate() as Control
	root.add_child(reloaded)
	await process_frame
	panel = reloaded.get_node("%SettingsPanel")
	_check(int((panel.get_node("%MasterVolume") as HSlider).value) == 50
		and int((panel.get_node("%BgmVolume") as HSlider).value) == 40
		and int((panel.get_node("%SfxVolume") as HSlider).value) == 65
		and int((panel.get_node("%VoiceVolume") as HSlider).value) == 60
		and not (panel.get_node("%FullscreenToggle") as CheckButton).button_pressed,
		"All 5 settings persist cleanly in user://settings.cfg across restart")
	reloaded.free()
	await process_frame


func _test_difficulty_wiring_and_three_tiers() -> void:
	var expected := {
		"easy": {"mult": 1.0, "light": 75, "defeats": 3, "repair": 32, "boarding": 0.9},
		"normal": {"mult": 1.5, "light": 60, "defeats": 2, "repair": 24, "boarding": 1.0},
		"hard": {"mult": 2.0, "light": 45, "defeats": 1, "repair": 16, "boarding": 1.1},
	}
	print("--- 难度三档实测留证 ---")
	for diff_key in ["easy", "normal", "hard"]:
		var cfg := ConfigFile.new()
		cfg.load(SETTINGS_PATH)
		cfg.set_value("game", "difficulty", diff_key)
		cfg.save(SETTINGS_PATH)

		var battle := BATTLE.instantiate() as Node2D
		battle.show_opening_dialogue = false
		battle.gate_launch_time = 0.0
		battle.spawn_seed = 155827
		battle.spawn_interval_range = Vector2(9999, 9999)
		root.add_child(battle)
		battle.set_physics_process(false)

		var exp: Dictionary = expected[diff_key]
		var state: Dictionary = battle.management_session.get_state()
		state.fort_hp = 0
		var auto_repair: int = ManagementRules.auto_fort_repair(state, 2)
		var sample_cfg := EnemySpawner.TYPES[EnemyShipConfig.Type.NORMAL].duplicate() as EnemyShipConfig
		sample_cfg.boarding_power = 100.0
		sample_cfg.boarding_power_variance = 0.0
		var enemy: EnemyShip = battle.spawn_enemy(0, sample_cfg, 800.0)
		var budget_mult: float = EnemySpawner.DIFFICULTY_MULTIPLIERS[battle.difficulty]
		var expected_total := int(round(battle.spawn_level.budget * float(exp.mult) / 3.0))

		print("[DIFFICULTY PROOF] %s -> difficulty=%s | mult=%.1f | enemy_total=%d | light=%d | defeats=%d | auto_repair=%d | boarding_power=%.1f" % [
			diff_key, battle.difficulty, budget_mult, battle.enemy_total, battle.lamp_value,
			battle.defeats_left, auto_repair, enemy.boarding_power,
		])
		_check(battle.difficulty == diff_key
			and is_equal_approx(budget_mult, float(exp.mult))
			and battle.enemy_total == expected_total
			and battle.lamp_value == int(exp.light)
			and battle.defeats_left == int(exp.defeats)
			and auto_repair == int(exp.repair)
			and is_equal_approx(enemy.boarding_power, 100.0 * float(exp.boarding)),
			"Difficulty %s applies budget/light/defeats/auto_repair/boarding_power accurately" % diff_key)
		battle.free()
		await process_frame


func _test_external_difficulty_override() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("game", "difficulty", "hard")
	cfg.save(SETTINGS_PATH)

	for forced in ["easy", "normal"]:
		var battle := BATTLE.instantiate() as Node2D
		battle.show_opening_dialogue = false
		battle.gate_launch_time = 0.0
		battle.spawn_interval_range = Vector2(9999, 9999)
		battle.difficulty = forced
		root.add_child(battle)
		battle.set_physics_process(false)
		var exp_light: int = ManagementRules.DIFFICULTIES[forced].light
		_check(battle.difficulty == forced and battle.lamp_value == exp_light,
			"Explicit battle.difficulty = '%s' is not overwritten by settings.cfg ('hard')" % forced)
		battle.free()
		await process_frame


func _test_inferno_ui_and_enemy_hull() -> void:
	# An old settings file may still contain the unlock flag.
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("progress", "inferno_unlocked", false)
	cfg.save(SETTINGS_PATH)

	var menu := MAIN_MENU.instantiate() as Control
	root.add_child(menu)
	await process_frame
	(menu.get_node("%Start") as Button).pressed.emit()
	await process_frame
	var inferno_btn := menu.get_node("%DifficultyInferno") as Button
	var inferno_box := menu.get_node("%InfernoSettings") as Control
	_check(inferno_btn.visible and not inferno_btn.disabled and not inferno_box.visible,
		"Inferno remains selectable even with an old locked settings flag")
	var tutorial_btn := menu.get_node("%TutorialButton") as Button
	var easy_btn := menu.get_node("%DifficultyEasy") as Button
	var normal_btn := menu.get_node("%DifficultyNormal") as Button
	var hard_btn := menu.get_node("%DifficultyHard") as Button
	_check(tutorial_btn != null and tutorial_btn.visible
		and tutorial_btn.get_global_rect().end.y <= easy_btn.get_global_rect().position.y,
		"New Player Tutorial button sits above the 4 difficulty cards")
	_check(easy_btn.get_global_rect().end.y <= normal_btn.get_global_rect().position.y
		and normal_btn.get_global_rect().end.y <= hard_btn.get_global_rect().position.y
		and hard_btn.get_global_rect().end.y <= inferno_btn.get_global_rect().position.y,
		"The 4 difficulty cards stack vertically as rectangular cards")
	for tier in ["Easy", "Normal", "Hard", "Inferno"]:
		var button := menu.get_node("%Difficulty" + tier) as Button
		var details := menu.get_node("%Difficulty" + tier + "Details") as Label
		_check(button.get_global_rect().encloses(details.get_global_rect()) and details.text.contains("初始灯火")
			and details.text.contains("兜底次数") and details.text.contains("开战自动修堡")
			and details.text.contains("出怪预算") and details.text.contains("敌方接舷战力"),
			"The %s difficulty rectangular card clearly lists all 5 settings" % tier)
	var advice := menu.find_child("InfernoAdvice", true, false) as Label
	_check(advice != null and advice.text == "建议先通关警年" and advice.is_visible_in_tree(),
		"Inferno displays its recommendation")
	# Tutorial modal opens from top button, pages cleanly, and returns via Skip
	tutorial_btn.pressed.emit()
	await process_frame
	var tutorial_overlay := menu.find_child("TutorialOverlay", true, false)
	_check(tutorial_overlay != null and tutorial_overlay.visible and tutorial_overlay.page_count() >= 4,
		"Clicking 新手教程 opens the animated multi-page tutorial overlay")
	tutorial_overlay.set_page(tutorial_overlay.page_count() - 1)
	await process_frame
	var start_from_tut := tutorial_overlay.find_child("TutorialStart", true, false) as Button
	_check(start_from_tut != null and start_from_tut.visible, "Final tutorial page displays 开始游戏 button")
	(tutorial_overlay.find_child("TutorialSkip", true, false) as Button).pressed.emit()
	await process_frame
	_check(not tutorial_overlay.visible and (menu.get_node("%DifficultyPanel") as Control).visible,
		"Skipping tutorial returns cleanly to the difficulty modal")

	menu.size = Vector2(1280, 720)
	await process_frame
	var cost_slider := menu.get_node("%InfernoCostSlider") as HSlider
	var hull_slider := menu.get_node("%InfernoHullSlider") as HSlider
	var cost_label := menu.get_node("%InfernoCostValue") as Label
	var hull_label := menu.get_node("%InfernoHullValue") as Label
	_check(is_equal_approx(cost_slider.min_value, 1.1) and is_equal_approx(cost_slider.max_value, 1.3)
		and is_equal_approx(cost_slider.step, 0.1) and is_equal_approx(cost_slider.value, 1.1)
		and is_equal_approx(hull_slider.min_value, 1.1) and is_equal_approx(hull_slider.max_value, 1.3)
		and is_equal_approx(hull_slider.step, 0.1) and is_equal_approx(hull_slider.value, 1.1),
		"Both Inferno sliders default to 1.1 with range 1.1-1.3 and step 0.1")
	inferno_btn.pressed.emit()
	await process_frame
	_check(inferno_box.visible and menu._selected_difficulty == "inferno",
		"Selecting Inferno reveals the two multiplier sliders")
	cost_slider.value = 1.2
	hull_slider.value = 1.3
	await process_frame
	_check(cost_label.text == "×1.2" and hull_label.text == "×1.3"
		and is_equal_approx(menu._inferno_cost_multiplier, 1.2)
		and is_equal_approx(menu._inferno_hull_multiplier, 1.3),
		"Adjusting Inferno sliders updates labels and stored multipliers")
	var panel_rect := (menu.get_node("%DifficultyPanel") as Control).get_global_rect()
	_check(Rect2(Vector2.ZERO, Vector2(1280, 720)).encloses(panel_rect),
		"Expanded Inferno difficulty modal fits cleanly within 1280x720 (%s)" % [panel_rect])
	(menu.get_node("%DifficultyNormal") as Button).pressed.emit()
	await process_frame
	_check(not inferno_box.visible, "Switching back from Inferno hides the Inferno sliders")
	menu.free()
	await process_frame

	# 3. Combat enemy hull HP multiplier scales ALL enemy hulls while preserving other parts.
	var battle := BATTLE.instantiate() as Node2D
	battle.show_opening_dialogue = false
	battle.gate_launch_time = 0.0
	battle.spawn_seed = 155827
	battle.spawn_interval_range = Vector2(9999, 9999)
	battle.difficulty = "inferno"
	battle.cost_multiplier = 1.2
	battle.enemy_hull_multiplier = 1.3
	root.add_child(battle)
	battle.set_physics_process(false)
	for enemy_type in EnemySpawner.TYPES:
		var cfg_enemy: EnemyShipConfig = EnemySpawner.TYPES[enemy_type]
		var base_profile := cfg_enemy.build_damage_profile()
		var base_hull := base_profile.max_hp[ShipParts.Part.HULL]
		var base_sail := base_profile.max_hp[ShipParts.Part.SAIL]
		var spawned: EnemyShip = battle.spawn_enemy(0, cfg_enemy, 900.0)
		_check(is_equal_approx(spawned.combat.parts.max_hp(ShipParts.Part.HULL), base_hull * 1.3)
			and is_equal_approx(spawned.combat.parts.hp(ShipParts.Part.HULL), base_hull * 1.3)
			and is_equal_approx(spawned.combat.parts.max_hp(ShipParts.Part.SAIL), base_sail),
			"Inferno 1.3x hull multiplier scales %s hull only (%.1f -> %.1f)" % [
				cfg_enemy.display_name, base_hull, spawned.combat.parts.max_hp(ShipParts.Part.HULL)])
	battle.free()
	await process_frame
