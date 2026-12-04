extends SceneTree

const MENU := preload("res://Scenes/main_menu.tscn")
const SAVE := "user://save_auto.json"
const BACKUP := "user://save_auto.json.bak"
const SETTINGS := "user://settings.cfg"
const Session := preload("res://Scripts/Management/management_session.gd")
const CampaignSave := preload("res://Scripts/Management/campaign_save.gd")

var _checks := 0
var _failures := 0
var _original_files := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var paths := [SAVE, BACKUP, SETTINGS, CampaignSave.INFERNO_BEST_PATH]
	for path in paths:
		if FileAccess.file_exists(path):
			_original_files[path] = FileAccess.get_file_as_string(path)
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

	await _test_campaign()
	await _test_inferno_run_clock()
	_free_scene()
	for path in paths:
		if _original_files.has(path):
			_write(path, _original_files[path])
		elif FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	GameAudio.shared().stop_all()
	print("Campaign save checks: %d/%d passed" % [_checks - _failures, _checks])
	quit(int(_failures > 0))


func _test_campaign() -> void:
	var menu := _show_menu()
	_check(not _button(menu, "Continue").visible, "Continue is hidden without a checkpoint")
	_button(menu, "Start").pressed.emit()
	_button(menu, "DifficultyEasy").pressed.emit()
	_button(menu, "DifficultyConfirm").pressed.emit()
	if not await _wait_for_scene("/battle.tscn"):
		return
	var battle := current_scene
	var first_save := FileAccess.get_file_as_string(SAVE)
	_check(not first_save.is_empty() and paused and battle.lamp_value == 75,
		"The first battle saves at its briefing using the selected difficulty")
	_key(KEY_ESCAPE)
	var weapon: PlayerWeapon = battle.get_node("PlayerShip/Combat/Weapon")
	var initial_rounds := weapon.ammo[0]
	battle.kills = 2
	battle.fortress_hp = 137
	weapon.ammo[0] = 9
	_key(KEY_ESCAPE)
	_check(paused, "Escape opens pause after the briefing")
	await _test_pause_submenus(battle)
	_check(current_scene == battle and paused and battle.kills == 2 and battle.fortress_hp == 137
		and weapon.ammo[0] == 9, "Opening settings and codex keeps the live paused battle intact")
	_button(battle, "MainMenu").pressed.emit()
	if not await _wait_for_scene("/main_menu.tscn"):
		return
	menu = current_scene
	_check(_button(menu, "Continue").visible and FileAccess.get_file_as_string(SAVE) == first_save,
		"Returning to the menu saves the opening checkpoint without mid-battle changes")
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	cfg.set_value("game", "difficulty", "hard")
	cfg.save(SETTINGS)
	_check_settings_in_main_menu(menu)
	_button(menu, "Start").pressed.emit()
	_button(menu, "DifficultyHard").pressed.emit()
	_button(menu, "DifficultyConfirm").pressed.emit()
	var confirmation := menu.find_child("OverwritePanel", true, false) as Control
	_check(confirmation != null and confirmation.is_visible_in_tree() and current_scene == menu,
		"Starting another campaign prompts to overwrite the valid checkpoint")
	if confirmation == null:
		return
	_check(_button(menu, "OverwriteCancel").has_focus(), "Overwrite confirmation focuses cancel")
	_button(menu, "OverwriteCancel").pressed.emit()
	_check(FileAccess.get_file_as_string(SAVE) == first_save, "Cancel preserves the existing checkpoint")
	_key(KEY_ESCAPE)
	_button(menu, "Continue").pressed.emit()
	if not await _wait_for_scene("/battle.tscn"):
		return
	battle = current_scene
	weapon = battle.get_node("PlayerShip/Combat/Weapon")
	_check(paused and battle.spawn_level.level_id == 1 and battle.difficulty == "easy"
		and battle.kills == 0 and battle.fortress_hp == 200 and weapon.ammo[0] == initial_rounds,
		"Continue restarts the battle opening and restores the saved difficulty")

	_key(KEY_ESCAPE)
	battle.fortress_hp = 79
	battle.lamp_value = 57
	battle.defeats_left = 2
	battle.kills = 3
	battle._parts_destroyed = 4
	battle._boarding_wins = 1
	battle.management_session.record_fort_notice(&"test_notice")
	weapon.ammo[0] = 11
	battle.end_delay = 0
	battle._finish(true)
	var port: Control = await _wait_for_management_overlay(battle)
	if port == null:
		return
	if port.is_transitioning():
		await port.enter_transition_finished
	var session: Session = port.get("_session")
	_key(KEY_ESCAPE)
	await process_frame
	var port_pause := port.find_child("PauseMenu", true, false) as Control
	_check(paused and port_pause != null and port_pause.visible,
		"Pressing Escape in management over battle opens the management pause menu")
	_key(KEY_ESCAPE)
	await process_frame
	_check(not paused and port_pause != null and not port_pause.visible,
		"Pressing Escape again closes the management pause menu and resumes")
	var advance := _button(port, "StartBattle")
	advance.pressed.emit()
	session.select("regular", "rest")
	advance.pressed.emit()
	session.repair("fort")
	advance.pressed.emit()
	session.begin_forge(["round"])
	session.finish_forge(0.5)
	advance.pressed.emit()
	session.purchase_upgrade("A1", 1)
	advance.pressed.emit()
	var second_save := FileAccess.get_file_as_string(SAVE)
	_check(current_scene == battle and second_save != first_save,
		"Completing port settlement saves the next opening before its departure animation")
	if not await _wait_for_scene("/battle.tscn", battle):
		return
	battle = current_scene
	_check(battle.spawn_level.level_id == 2 and battle.fortress_hp == 161,
		"Departure applies only one auto repair to the settled fort")
	_key(KEY_ESCAPE)
	_key(KEY_ESCAPE)
	_button(battle, "MainMenu").pressed.emit()
	if not await _wait_for_scene("/main_menu.tscn"):
		return

	await _test_invalid_and_backup(second_save, first_save)
	menu = _show_menu()
	_button(menu, "Continue").pressed.emit()
	if not await _wait_for_scene("/battle.tscn"):
		return
	battle = current_scene
	session = battle.management_session
	var state: Dictionary = session.get_state()
	var ledger: Array = session.get_ledger()
	var report: Dictionary = session.get_battle_report()
	_check(paused and battle.spawn_level.level_id == 2 and battle.difficulty == "easy"
		and battle.fortress_hp == 161 and state.fort_level == 2 and state.light == 67
		and state.ammo.round == 29 and state.materials == 15 and state.research == 7
		and state.defeats_left == 2 and state.upgrade_ranks == {"A1": 1},
		"Reload preserves the settled stock, fort repair, upgrades, light and reserves")
	_check(ledger.size() == 1 and ledger[0].items.size() == 6
		and report == {"enemies_sunk": 3, "parts_destroyed": 4, "boarding_wins": 1},
		"Reload preserves the management ledger and cumulative battle report")
	_check(session.retry_battle().previous_fort_breach and session.has_shown_fort_notice(&"test_notice"),
		"Reload preserves the previous breach and campaign notification history")
	await _test_defeat(battle)
	await _test_confirm_overwrite(second_save, first_save)
	await _test_inferno_save_and_reload()


func _test_pause_submenus(battle: Node) -> void:
	var settings := _button(battle, "Settings")
	settings.pressed.emit()
	var master := battle.find_child("MasterVolume", true, false) as HSlider
	var bgm := battle.find_child("BgmVolume", true, false) as HSlider
	var sfx := battle.find_child("SfxVolume", true, false) as HSlider
	var voice := battle.find_child("VoiceVolume", true, false) as HSlider
	var fullscreen := battle.find_child("FullscreenToggle", true, false) as CheckButton
	_check(master != null and bgm != null and sfx != null and voice != null and fullscreen != null,
		"Pause opens all four audio sliders and fullscreen")
	if bgm != null and sfx != null and voice != null and fullscreen != null:
		master.value = 46
		bgm.value = 41
		sfx.value = 0
		voice.value = 55
		fullscreen.button_pressed = false
		var ambient := AudioServer.get_bus_index(&"Ambient")
		var bgm_bus := AudioServer.get_bus_index(&"BGM")
		_check(AudioServer.is_bus_mute(ambient)
			and is_equal_approx(AudioServer.get_bus_volume_db(bgm_bus), -6.0 + linear_to_db(0.41)),
			"Pause settings apply to the live audio mix")
		_key(KEY_ESCAPE)
		_check(paused and settings.has_focus() and not master.is_visible_in_tree(),
			"Escape closes settings to pause and restores focus")

	var codex_button := _button(battle, "Codex")
	_check(codex_button != null, "Pause has a codex entrance")
	if codex_button == null:
		return
	codex_button.pressed.emit()
	await process_frame
	var back := _button(battle, "BackButton")
	_check(back != null and back.is_visible_in_tree() and paused, "Codex overlays the paused battle")
	if back == null:
		return
	var footer := battle.find_child("FooterHint", true, false) as Label
	_check(back.text.contains("返回暂停") and footer != null and footer.text.contains("Esc 返回暂停"),
		"Both codex labels describe the return to pause")
	back.pressed.emit()
	await process_frame
	_check(paused and codex_button.has_focus(), "Codex return button restores the pause menu and focus")
	codex_button.pressed.emit()
	await process_frame
	_key(KEY_ESCAPE)
	await process_frame
	_check(paused and codex_button.has_focus(), "One Escape returns from codex to pause")
	_key(KEY_ESCAPE)
	_check(not paused, "A subsequent Escape resumes combat")
	_key(KEY_ESCAPE)


func _check_settings_in_main_menu(menu: Node) -> void:
	_button(menu, "Settings").pressed.emit()
	_check((menu.find_child("MasterVolume") as HSlider).value == 46
		and (menu.find_child("BgmVolume") as HSlider).value == 41
		and (menu.find_child("SfxVolume") as HSlider).value == 0
		and (menu.find_child("VoiceVolume") as HSlider).value == 55
		and not _button(menu, "FullscreenToggle").button_pressed,
		"All pause settings are visible in the main menu after a scene change")
	_key(KEY_ESCAPE)


func _test_invalid_and_backup(second_save: String, first_save: String) -> void:
	var saved: Variant = JSON.parse_string(second_save)
	_check(saved is Dictionary, "The second opening has a readable checkpoint document")
	if saved is not Dictionary:
		return
	_write(SAVE, "{ interrupted")
	var menu := _show_menu()
	_check(_button(menu, "Continue").visible, "A malformed primary falls back to the last valid checkpoint")
	if _button(menu, "Continue").visible:
		_button(menu, "Continue").pressed.emit()
		if await _wait_for_scene("/battle.tscn"):
			_check(current_scene.spawn_level.level_id == 1 and current_scene.difficulty == "easy",
				"Continue can open the previous valid battle after an interrupted save")
	_write(BACKUP, "[]")
	var invalid: Dictionary = saved.duplicate(true)
	invalid.version = 500
	_write(SAVE, JSON.stringify(invalid))
	menu = _show_menu()
	_check(not _button(menu, "Continue").visible, "An unsupported version with no valid backup is ignored")
	invalid.version = "1"
	_write(SAVE, JSON.stringify(invalid))
	menu = _show_menu()
	_check(not _button(menu, "Continue").visible, "A version with the wrong type is ignored")
	invalid = saved.duplicate(true)
	invalid.state.ammo.round = -1
	_write(SAVE, JSON.stringify(invalid))
	menu = _show_menu()
	_check(not _button(menu, "Continue").visible, "An invalid amount with no valid backup is ignored")
	invalid = saved.duplicate(true)
	invalid.ledger[0].items[0].delta.ammo = 2
	_write(SAVE, JSON.stringify(invalid))
	menu = _show_menu()
	_check(not _button(menu, "Continue").visible, "Invalid nested ledger data is rejected before it can reach management")
	_write(SAVE, second_save)
	_write(BACKUP, first_save)


func _test_defeat(battle: Node) -> void:
	_key(KEY_ESCAPE)
	battle.fortress_hp = 0
	battle._finish(false)
	var checkpoint: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	_check(checkpoint is Dictionary and checkpoint.state.defeats_left == 2 and checkpoint.state.fort_hp == 161,
		"The waiting defeat keeps the unspent reserve and the opening fortress in the checkpoint")
	var retry := _button(battle, "RetryBattle")
	_check(retry != null and retry.is_visible_in_tree() and FileAccess.file_exists(SAVE),
		"The breach panel offers retry and retains its checkpoint")
	if retry == null:
		return
	retry.pressed.emit()
	if not await _wait_for_scene("/battle.tscn", battle):
		return
	battle = current_scene
	_check(battle.spawn_level.level_id == 2 and battle.defeats_left == 2 and battle.fortress_hp == 161
		and battle.management_session.get_ledger().size() == 1,
		"Retry keeps the reserve, restores the battle opening and omits the failed ledger entry")
	_key(KEY_ESCAPE)
	battle.fortress_hp = 0
	battle.end_delay = 0
	battle._finish(false)
	_button(battle, "ContinueAfterBreach").pressed.emit()
	var port: Control = await _wait_for_management_overlay(battle)
	if port == null:
		return
	await _settle_port_and_depart(port)
	if not await _wait_for_scene("/battle.tscn", battle):
		return
	battle = current_scene
	var resumed := CampaignSave.load_session()
	_check(battle.spawn_level.level_id == 3 and battle.defeats_left == 1 and battle.fortress_hp == 32
		and resumed.retry_battle().defeats_left == 1 and resumed.retry_battle().battle_id == 3
		and resumed.get_ledger().size() == 2,
		"Militia continues through port and saves the next battle with exactly one spent reserve")
	_key(KEY_ESCAPE)
	battle.fortress_hp = 0
	battle._finish(false)
	_button(battle, "AbandonCampaign").pressed.emit()
	_check(FileAccess.file_exists(SAVE), "The last checkpoint remains until the terminal ending is read")
	_watch_breach_ending(battle)
	_check(not FileAccess.file_exists(SAVE) and not FileAccess.file_exists(BACKUP),
		"Watching a terminal ending clears both the active checkpoint and recovery copy")


func _test_confirm_overwrite(second_save: String, first_save: String) -> void:
	_write(SAVE, second_save)
	_write(BACKUP, first_save)
	var menu := _show_menu()
	_button(menu, "Start").pressed.emit()
	_button(menu, "DifficultyHard").pressed.emit()
	_button(menu, "DifficultyConfirm").pressed.emit()
	var confirm := _button(menu, "OverwriteConfirm")
	_check(confirm != null and confirm.is_visible_in_tree(), "Replacing a valid save requires a second decision")
	if confirm == null or not confirm.is_visible_in_tree():
		return
	confirm.pressed.emit()
	if not await _wait_for_scene("/battle.tscn"):
		return
	var checkpoint: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	_check(current_scene.spawn_level.level_id == 1 and current_scene.difficulty == "hard"
		and checkpoint is Dictionary and checkpoint.state.difficulty == "hard" and checkpoint.ledger.is_empty()
		and not FileAccess.file_exists(BACKUP),
		"Confirming overwrite starts fresh and removes the previous campaign's fallback")


func _test_inferno_save_and_reload() -> void:
	var menu := _show_menu()
	_button(menu, "Start").pressed.emit()
	_button(menu, "DifficultyInferno").pressed.emit()
	(menu.find_child("InfernoCostSlider", true, false) as HSlider).value = 1.2
	(menu.find_child("InfernoHullSlider", true, false) as HSlider).value = 1.3
	_button(menu, "DifficultyConfirm").pressed.emit()
	var overwrite := _button(menu, "OverwriteConfirm")
	if overwrite != null and overwrite.is_visible_in_tree():
		overwrite.pressed.emit()
	if not await _wait_for_scene("/battle.tscn"):
		return
	var battle := current_scene
	var saved_text := FileAccess.get_file_as_string(SAVE)
	var saved_doc: Variant = JSON.parse_string(saved_text)
	_check(battle.difficulty == "inferno"
		and is_equal_approx(battle.cost_multiplier, 1.2)
		and is_equal_approx(battle.enemy_hull_multiplier, 1.3)
		and saved_doc is Dictionary
		and is_equal_approx(float(saved_doc.state.get("cost_multiplier", 0.0)), 1.2)
		and is_equal_approx(float(saved_doc.state.get("enemy_hull_multiplier", 0.0)), 1.3),
		"Inferno campaign saves both 1.2x cost and 1.3x enemy hull multipliers into save_auto.json")
	_key(KEY_ESCAPE)
	_key(KEY_ESCAPE)
	_button(battle, "MainMenu").pressed.emit()
	if not await _wait_for_scene("/main_menu.tscn"):
		return
	menu = current_scene
	_button(menu, "Continue").pressed.emit()
	if not await _wait_for_scene("/battle.tscn"):
		return
	battle = current_scene
	var state: Dictionary = battle.management_session.get_state()
	var sample_cfg: EnemyShipConfig = EnemySpawner.TYPES[EnemyShipConfig.Type.NORMAL]
	var base_hull := sample_cfg.build_damage_profile().max_hp[ShipParts.Part.HULL]
	var enemy: EnemyShip = battle.spawn_enemy(0, sample_cfg, 880.0)
	_check(battle.difficulty == "inferno"
		and is_equal_approx(battle.cost_multiplier, 1.2)
		and is_equal_approx(battle.enemy_hull_multiplier, 1.3)
		and is_equal_approx(state.cost_multiplier, 1.2)
		and is_equal_approx(state.enemy_hull_multiplier, 1.3)
		and is_equal_approx(enemy.combat.parts.max_hp(ShipParts.Part.HULL), base_hull * 1.3),
		"Continuing an Inferno save restores both multipliers and scales spawned enemy hull HP")
	# Invalid inferno multiplier (non-0.1 step or > 1.3 ceiling) in save must be rejected.
	if saved_doc is Dictionary:
		for invalid_val in [1.15, 1.4]:
			var bad: Dictionary = saved_doc.duplicate(true)
			bad.state.cost_multiplier = invalid_val
			_write(SAVE, JSON.stringify(bad))
			_write(BACKUP, "[]")
			menu = _show_menu()
			_check(not _button(menu, "Continue").visible,
				"Invalid Inferno multiplier %.2f in save is rejected cleanly" % invalid_val)


func _test_inferno_run_clock() -> void:
	CampaignSave.clear()
	var menu := _show_menu()
	_button(menu, "Start").pressed.emit()
	_button(menu, "DifficultyInferno").pressed.emit()
	_button(menu, "DifficultyConfirm").pressed.emit()
	if not await _wait_for_scene("/battle.tscn"):
		return
	var battle := current_scene
	await create_timer(0.12).timeout
	_check(battle._battle_seconds == 0.0 and paused, "The Inferno timer ignores the opening story")
	_key(KEY_ESCAPE)
	var step := 1.0 / Engine.physics_ticks_per_second
	var time_scale := Engine.time_scale
	Engine.time_scale = 0.18
	battle._physics_process(step)
	Engine.time_scale = time_scale
	_check(is_equal_approx(battle._battle_seconds, step), "A time-scale change within a physics batch records one tick")
	await create_timer(0.15).timeout
	_key(KEY_ESCAPE)
	var active_time: float = battle._battle_seconds
	await create_timer(0.12).timeout
	_check(active_time > 0.0 and paused and is_equal_approx(battle._battle_seconds, active_time),
		"The Inferno timer advances in active battle and stops in pause")
	battle.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	var prior_ms := roundi(active_time * 1000.0)
	_check(CampaignSave.load_session().battle_checkpoint().battle_time_ms == prior_ms,
		"Closing the window saves the elapsed time without changing the battle opening")
	_key(KEY_ESCAPE)
	battle.end_delay = 0
	battle._finish(true)
	var port: Control = await _wait_for_management_overlay(battle)
	if port == null:
		return
	await create_timer(0.12).timeout
	_check(is_equal_approx(battle._battle_seconds, active_time), "Port time is excluded from the battle clock")
	var unsettled_port := CampaignSave.load_session()
	_check(unsettled_port.retry_battle().battle_id == 1 and unsettled_port.battle_checkpoint().battle_time_ms == prior_ms,
		"Exiting an unsettled port would replay the battle with the already-spent time preserved")
	await _settle_port_and_depart(port)
	if not await _wait_for_scene("/battle.tscn", battle):
		return
	battle = current_scene
	var saved_text := FileAccess.get_file_as_string(SAVE)
	var legacy: Dictionary = JSON.parse_string(saved_text)
	legacy.erase("battle_time_ms")
	_write(SAVE, JSON.stringify(legacy))
	var old_session := CampaignSave.load_session()
	_check(old_session != null and old_session.retry_battle().battle_id == 2
		and not old_session.battle_checkpoint().has("battle_time_ms"),
		"Version 1 Inferno checkpoints remain playable without inventing elapsed time")
	_write(SAVE, saved_text)
	_check(CampaignSave.load_session().battle_checkpoint().battle_time_ms == prior_ms,
		"A new checkpoint stores cumulative battle time across a port transition")
	_key(KEY_ESCAPE)
	await create_timer(0.10).timeout
	battle.fortress_hp = 0
	battle._finish(false)
	prior_ms += roundi(battle._battle_seconds * 1000.0)
	_button(battle, "RetryBattle").pressed.emit()
	if not await _wait_for_scene("/battle.tscn", battle):
		return
	battle = current_scene
	_key(KEY_ESCAPE)
	await create_timer(0.10).timeout
	battle.fortress_hp = 0
	battle._finish(false)
	var first_record := {"battle_id": 2, "battle_time_ms": prior_ms + roundi(battle._battle_seconds * 1000.0),
		"light": battle.lamp_value}
	_button(battle, "AbandonCampaign").pressed.emit()
	_check(CampaignSave.load_inferno_best() == first_record,
		"Ending an Inferno run records reached battle, time for every attempt, and ending lantern value")
	_watch_breach_ending(battle)
	_check(CampaignSave.load_inferno_best() == first_record, "Clearing the campaign checkpoint preserves its Inferno record")
	CampaignSave.record_inferno_best({"battle_id": 1, "battle_time_ms": 1, "light": 100})
	CampaignSave.record_inferno_best({"battle_id": 2, "battle_time_ms": first_record.battle_time_ms + 1, "light": 100})
	_check(CampaignSave.load_inferno_best() == first_record, "A nearer or slower result cannot replace the record")
	CampaignSave.record_inferno_best({"battle_id": 3, "battle_time_ms": 77000, "light": 33})
	_check(CampaignSave.load_inferno_best().get("battle_id") == 3, "A farther result wins even when it took longer")
	CampaignSave.record_inferno_best({"battle_id": 3, "battle_time_ms": 65001, "light": 22})
	menu = _show_menu()
	_button(menu, "Start").pressed.emit()
	_check((menu.get_node("%InfernoBest") as Label).text == "最好成绩：第 3 关 · 用时 01:05"
		and CampaignSave.load_inferno_best().get("light") == 22,
		"At the same battle only the faster record wins, updates lantern value and displays its time")
	_button(menu, "DifficultyConfirm").pressed.emit()
	if await _wait_for_scene("/battle.tscn"):
		_check(CampaignSave.load_inferno_best().get("battle_time_ms") == 65001, "Starting a new game preserves the record")


func _settle_port_and_depart(port: Control) -> void:
	if port.is_transitioning():
		await port.enter_transition_finished
	var advance := _button(port, "StartBattle")
	advance.pressed.emit()
	port.get("_session").select("regular", "rest")
	for stage in range(4):
		advance.pressed.emit()


func _watch_breach_ending(battle: Node) -> void:
	for i in range(32):
		if _button(battle, "EndingMainMenu").is_visible_in_tree():
			return
		_key(KEY_ENTER)


func _show_menu() -> Control:
	_free_scene()
	var menu := MENU.instantiate() as Control
	root.add_child(menu)
	current_scene = menu
	return menu


func _free_scene() -> void:
	if is_instance_valid(current_scene):
		current_scene.free()


func _wait_for_management_overlay(battle: Node) -> Control:
	var deadline := Time.get_ticks_msec() + 2500
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if is_instance_valid(battle) and battle.has_method("active_management_view"):
			var overlay: Control = battle.active_management_view()
			if overlay != null:
				return overlay
	_check(false, "Management overlay should mount over the battle scene")
	return null


func _wait_for_scene(suffix: String, previous: Node = null) -> bool:
	var deadline := Time.get_ticks_msec() + 2500
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if current_scene != null and current_scene != previous and current_scene.scene_file_path.ends_with(suffix):
			return true
	_check(false, "Scene change to %s should complete" % suffix)
	return false


func _button(scene: Node, id: String) -> BaseButton:
	return scene.find_child(id, true, false) as BaseButton


func _write(path: String, contents: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(contents)
		file.close()


func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL ", message)
