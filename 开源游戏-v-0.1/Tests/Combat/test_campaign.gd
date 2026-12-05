extends SceneTree

const BATTLE := preload("res://Scenes/battle.tscn")
const DEMO := preload("res://Scenes/Management/management_demo.tscn")
const Session := preload("res://Scripts/Management/management_session.gd")
const Rules := preload("res://Scripts/Management/management_rules.gd")
const Story := preload("res://Scripts/Combat/campaign_story.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_campaign_ends()
	_test_defeat_checkpoint()
	_test_previous_fort_breach()
	_test_water_gate_briefing()
	_test_ending_history()
	_test_fort_reduction()
	await _test_intro_and_debug_win()
	await _test_live_campaign()
	await _test_story_disabled()
	await _test_retry_button()
	_test_last_breach()
	await _test_credits_and_icon()
	await _test_breach_ending_actions()
	await _test_demo_retry()
	print("Campaign checks: %d/%d passed" % [_checks - _failures, _checks])
	quit(0 if _failures == 0 else 1)


func _test_campaign_ends() -> void:
	for light in [69, 70]:
		var session := Session.new()
		var seasons := PackedStringArray()
		var accepted_all := true
		for battle_id in range(1, 8):
			var start := session.retry_battle()
			if start.get("battle_id") != battle_id or not session.enter_rest(_result(start, true, light)):
				accepted_all = false
				break
			if session.is_resting():
				seasons.append(Rules.season_for(battle_id).title)
				_complete_rest(session)
		_check(accepted_all and seasons.size() == 6 and not session.is_resting(),
			"Seven consecutive wins accept exactly six rests and end the campaign")
		var distinct := true
		for title in seasons:
			distinct = distinct and seasons.count(title) == 1
		_check(seasons.size() == 6 and distinct, "Each of the six rests shows a distinct seasonal card")
		var ending = session.call("get_ending") if session.has_method("get_ending") else null
		_check(ending == ("vigil" if light == 70 else "dim"), "The final light threshold selects one of two victory endings")


func _test_defeat_checkpoint() -> void:
	for battle_id in [1, 4, 7]:
		var session := Session.new("normal", battle_id)
		var start := session.retry_battle()
		var result := _result(start, false, 12)
		result.ammo = {"round": 0, "chain": 0, "grape": 0}
		_check(session.enter_rest(result) and session.can_retry_defeat() and not session.is_finished()
			and not session.is_resting() and session.get_ledger().is_empty(),
			"A breach on battle %d waits for a choice before settlement" % battle_id)
		_check(session.get_ending().is_empty() and session.get_state().defeats_left == start.defeats_left,
			"A pending breach neither selects an ending nor charges a reserve")
		var retry := session.retry_defeat()
		_check(retry.get("battle_id") == battle_id and retry.get("ammo") == start.ammo
			and retry.get("light") == start.light and retry.get("defeats_left") == start.defeats_left
			and session.get_ledger().is_empty() and not session.is_finished(),
			"Retry restores the opening inventory and date without charging a reserve")


func _test_previous_fort_breach() -> void:
	var session := Session.new()
	session.enter_rest(_result(session.retry_battle(), false, 12))
	var retry := session.retry_defeat()
	session.enter_rest(_result(retry, true, 60))
	_complete_rest(session)
	var battle := BATTLE.instantiate()
	battle.management_session = session
	root.add_child(battle)
	var body := battle.find_child("DialogueText", true, false) as Label
	_check(body != null and body.text.contains("上回义兵弟兄齐心"),
		"Winning a retry retains the last battle's breached-fort branch at the next briefing")
	battle.free()
	session.enter_rest(_result(session.retry_battle(), true, 60))
	_complete_rest(session)
	var following := BATTLE.instantiate()
	following.management_session = session
	root.add_child(following)
	body = following.find_child("DialogueText", true, false) as Label
	_check(body != null and body.text.lstrip("　").begins_with("头儿快看海东"),
		"A clean battle clears the breached-fort branch for the next briefing")
	following.free()


func _test_water_gate_briefing() -> void:
	for rank: int in [1, 2]:
		var session := Session.new("normal", 4)
		session.enter_rest(_result(session.retry_battle(), true, 60))
		session.advance_stage()
		session.select("regular", "rest")
		for step in range(3):
			session.advance_stage()
		session.purchase_upgrade("A2", 1)
		if rank == 2:
			session.purchase_upgrade("A2", 2)
		session.advance_stage()
		session.start_battle()
		var armed := rank == 2
		var battle := BATTLE.instantiate()
		battle.management_session = session
		root.add_child(battle)
		_check((battle._turrets_by_lane.get(battle.water_gate_lane, []) as Array).size() == int(armed),
			"A2 rank %d mounts %d water-gate cannon" % [rank, int(armed)])
		var lanes := battle.get_node("Lanes") as Lanes
		var shots := battle.get_node("Projectiles")
		var range_end: float = lanes.sea_left + battle.turret_fire_range
		var heavy: EnemyShip = battle.spawn_enemy(battle.water_gate_lane,
			EnemySpawner.TYPES[EnemyShipConfig.Type.HEAVY], range_end + 20.0)
		battle._update_turrets(10.0)
		_check(shots.get_child_count() == 0, "Even an armed gate waits for an enemy within its range")
		heavy.position.x = range_end - 20.0
		battle._update_turrets(0.1)
		var shot := shots.get_child(0) as Projectile if shots.get_child_count() > 0 else null
		_check((shot != null and shot.lane_index == battle.water_gate_lane) if armed else shot == null,
			"A2 rank %d matches expected middle-lane fire (armed: %s)" % [rank, armed])
		for step in range(4):
			_send_key(KEY_ENTER)
		var body := battle.find_child("DialogueText", true, false) as Label
		var sentence := "水门顶上新添那门炮刚架稳" if armed else "中道水门仍空着"
		_check(body != null and body.text.contains(sentence),
			"A2 rank %d briefing reflects the actual water-gate mount (armed: %s)" % [rank, armed])
		battle.free()


func _test_ending_history() -> void:
	var vigil: PackedStringArray = Story.ending("vigil").pages
	var dim: PackedStringArray = Story.ending("dim").pages
	var breach: PackedStringArray = Story.ending("breach").pages
	_check(vigil.size() >= 6 and dim.size() >= 6 and vigil.slice(2, -1) == dim.slice(2, -1)
		and vigil[1].contains("端午初晴") and dim[1].contains("往后入夜")
		and not "".join(breach).contains("迁界令"),
		"Both victories recount the later history and have their own last line, while the breach closes privately")


func _test_fort_reduction() -> void:
	var expected := [Vector2(0, 0), Vector2(1, 3), Vector2(2, 5), Vector2(3, 7)]
	var expected_caps := [0.0, 0.05, 0.10, 0.20]
	for rank in range(4):
		var session := Session.new()
		if rank > 0:
			session.enter_rest(_result(session.retry_battle(), true, 70))
			session.advance_stage()
			session.select("regular", "rest")
			for i in range(3):
				session.advance_stage()
			for tier in range(1, rank + 1):
				session.purchase_upgrade("A1", tier)
			session.advance_stage()
			session.start_battle()
		var battle := BATTLE.instantiate()
		battle.show_opening_dialogue = false
		battle.gate_launch_time = 0.0
		battle.management_session = session
		root.add_child(battle)
		battle._rng.seed = 532
		var low := INF
		var high := -INF
		var minimum_chip_damage := INF
		for i in range(80):
			battle.fortress_hp = battle.fortress_hp_cap
			battle._on_fortress_hit(100.0)
			var reduced: float = 100.0 - (battle.fortress_hp_cap - battle.fortress_hp)
			low = minf(low, reduced)
			high = maxf(high, reduced)
			battle.fortress_hp = battle.fortress_hp_cap
			battle._on_fortress_hit(4.0)
			var inflicted: float = battle.fortress_hp_cap - battle.fortress_hp
			minimum_chip_damage = minf(minimum_chip_damage, inflicted)
		_check(is_equal_approx(battle._fort_reduction_cap, expected_caps[rank]),
			"Fortress rank %d uses a %.0f%% reduction cap" % [rank, expected_caps[rank] * 100.0])
		_check(Vector2(low, high) == expected[rank], "Fortress rank %d reduction measured %.0f–%.0f" % [rank, low, high])
		var expected_chip: float = 4.0 * (1.0 - expected_caps[rank])
		_check(is_equal_approx(minimum_chip_damage, expected_chip),
			"Fortress rank %d takes at least %.0f percent of a four-point hit, measured %.2f" % [
				rank, (1.0 - expected_caps[rank]) * 100.0, minimum_chip_damage])
		battle.free()


func _test_intro_and_debug_win() -> void:
	var battle := BATTLE.instantiate()
	battle.gate_launch_time = 0.0
	battle.spawn_interval_range = Vector2(900, 900)
	battle.end_delay = 0.0
	root.add_child(battle)
	current_scene = battle
	await process_frame
	var dialogue := battle.get_node_or_null("CampaignDialogue")
	_check(dialogue != null and paused, "The first battle opens a dialogue and holds combat")
	if dialogue != null:
		var body := dialogue.find_child("DialogueText", true, false) as Label
		var initial_characters := body.visible_characters if body != null else -1
		_send_key(KEY_E)
		await process_frame
		_check(body != null and initial_characters >= 0 and body.visible_ratio == 1.0 and paused,
			"A non-Space key reveals the rest of the currently typing line")
		var first_line := body.text
		var point := body.get_global_rect().get_center()
		var motion := InputEventMouseMotion.new()
		motion.position = point
		motion.global_position = point
		root.push_input(motion, true)
		for pressed in [true, false]:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.position = point
			click.global_position = point
			click.pressed = pressed
			root.push_input(click, true)
		await process_frame
		_check(body.text != first_line and paused, "Clicking the dialogue body advances to the next line")
		_send_key(KEY_ESCAPE)
		await process_frame
		_check(not paused and not dialogue.visible, "Escape skips the briefing and releases gameplay")
	_send_key(KEY_KP_MULTIPLY)
	await process_frame
	_check(not battle.is_over, "Keypad multiply is disabled by default")
	if battle.get("debug_instant_win") != null:
		battle.set("debug_instant_win", true)
		var session: Session = battle.management_session
		_send_key(KEY_KP_MULTIPLY)
		await process_frame
		await process_frame
		var rest: Control = battle.active_management_view()
		_check(session.is_resting() and session.get_state().battle_id == 1
			and current_scene == battle and rest != null and rest.is_transitioning()
			and not (rest.get_node("Backdrop") as Control).visible,
			"The enabled key keeps the battle alive behind a transparent sliding management overlay")
		if rest != null and rest.is_transitioning():
			await rest.enter_transition_finished
			await process_frame
		_check(rest != null and not rest.is_transitioning(),
			"The management enter transition finishes and unlocks input")
	else:
		_check(false, "The enabled key takes the real victory settlement into the port")
	if is_instance_valid(current_scene):
		current_scene.free()
	await process_frame


func _test_live_campaign() -> void:
	var battle := BATTLE.instantiate()
	root.add_child(battle)
	current_scene = battle
	var session: Session = battle.management_session
	for expected_id in range(1, 8):
		battle = current_scene
		_check(battle.spawn_level.level_id == expected_id and paused,
			"Battle %d loads via the real scene and presents an opening" % expected_id)
		_send_key(KEY_ESCAPE)
		if expected_id in [1, 7]:
			var ship: EnemyShip = battle.spawn_enemy(0)
			ship.combat.receive_hit(ShipParts.Part.SAIL, ShipParts.Ammo.ANTI_SAIL, 1000.0, Vector2.INF, true)
			ship.combat.apply_raw_damage(ShipParts.Part.HULL, 1000.0)
		battle.debug_instant_win = true
		battle.end_delay = 0.0
		_send_key(KEY_KP_MULTIPLY)
		if expected_id == 7:
			_check(current_scene == battle and session.is_finished()
				and battle.get_node("CampaignDialogue").visible and session.get_state().day == 7,
				"The seventh win shows an ending without loading another port")
			var body := battle.find_child("DialogueText", true, false) as Label
			var found_report := false
			for step in range(24):
				_send_key(KEY_ENTER)
				if is_instance_valid(body):
					found_report = found_report or body.text.contains("沉敌数 2　破坏部位数 4　接舷胜场 0")
				if battle.get_node_or_null("CreditsRoll") != null:
					break
			var credits := battle.get_node_or_null("CreditsRoll")
			_check(found_report and credits != null and credits.visible and not credits.is_completed(),
				"Finishing the seventh ending shows the report and automatically launches the scrolling credits")
			if credits != null:
				credits.advance_roll(1.5)
				_check(credits.scroll_progress() > 0.0, "The credits widget scrolls upward continuously")
				_send_key(KEY_ESCAPE)
				await process_frame
				var menu_btn := battle.find_child("CreditsMainMenu", true, false) as Button
				var codex_btn := battle.find_child("CreditsCodex", true, false) as Button
				_check(credits.is_completed() and menu_btn != null and menu_btn.is_visible_in_tree()
					and menu_btn.text == "主界面" and codex_btn != null and codex_btn.is_visible_in_tree()
					and codex_btn.text == "图鉴",
					"Completing credits presents the Main Menu and Codex choices")
			break
		var wait_deadline := Time.get_ticks_msec() + 5000
		while battle.active_management_view() == null and Time.get_ticks_msec() < wait_deadline:
			await process_frame
		var rest: Control = battle.active_management_view()
		_check(current_scene == battle and rest != null and rest.scene_file_path.ends_with("/management.tscn")
			and session.is_resting(),
			"Victory %d mounts the real five-stage management overlay over the living battle scene" % expected_id)
		if rest != null and rest.is_transitioning():
			await rest.enter_transition_finished
		var next := rest.get_node("%StartBattle") as Button
		next.pressed.emit()
		session.select("regular", "rest")
		for stage in range(4):
			next.pressed.emit()
		await scene_changed
	current_scene.free()
	await process_frame


func _test_story_disabled() -> void:
	var battle := BATTLE.instantiate()
	var has_flag := typeof(battle.get("story_enabled")) == TYPE_BOOL
	_check(has_flag, "Battle scenes expose the story_enabled switch")
	if not has_flag:
		battle.free()
		return
	battle.set("story_enabled", false)
	battle.management_session = Session.new("normal", 7)
	battle.gate_launch_time = 0.0
	root.add_child(battle)
	_check(not paused and not battle.management_session.story_enabled and battle.get_node_or_null("CampaignDialogue") == null,
		"Disabling story runs the opening without a pause or a dialogue")
	battle._finish(true)
	_check(battle.management_session.is_finished() and battle.get_node_or_null("CampaignDialogue") == null,
		"Disabling story preserves settlement while skipping the ending dialogue")
	battle.free()
	await process_frame


func _test_retry_button() -> void:
	var battle := BATTLE.instantiate()
	battle.show_opening_dialogue = false
	battle.management_session = Session.new("normal", 4)
	root.add_child(battle)
	current_scene = battle
	var session: Session = battle.management_session
	battle._on_fortress_hit(1000.0)
	var retry := battle.find_child("RetryBattle", true, false) as Button
	_check(retry != null and retry.is_visible_in_tree(), "Defeat with a reserve offers to retry the battle")
	if retry != null and retry.is_visible_in_tree():
		retry.pressed.emit()
		await scene_changed
		_check(current_scene.management_session == session and current_scene.spawn_level.level_id == 4
			and current_scene.defeats_left == 2 and current_scene.fortress_hp == 200.0,
			"Clicking retry launches the same battle with its opening fortress and full reserve")
	if is_instance_valid(current_scene):
		current_scene.free()
	await process_frame


func _test_last_breach() -> void:
	var session := Session.new("inferno", 7)
	var start := session.retry_battle()
	_check(session.enter_rest(_result(start, false, 72)) and session.continue_after_defeat()
		and session.get_state().defeats_left == 0 and session.is_finished() and session.get_ending() == "vigil"
		and not session.continue_after_defeat(), "Militia on the seventh battle spends one reserve and reaches a victory ending once")


func _complete_rest(session: Session) -> void:
	session.advance_stage()
	session.select("regular", "rest")
	for i in range(4):
		session.advance_stage()
	session.start_battle()


func _test_credits_and_icon() -> void:
	var icon_path := String(ProjectSettings.get_setting("application/config/icon", ""))
	var icon_img := Image.new()
	var icon_ok := icon_path == "res://icon.png" and icon_img.load(ProjectSettings.globalize_path(icon_path)) == OK
	_check(icon_ok and icon_img.get_size() == Vector2i(256, 256),
		"Project window icon is set to the 256x256 PNG player ship icon")

	for target_pair in [["CreditsCodex", "/codex.tscn"], ["CreditsMainMenu", "/main_menu.tscn"]]:
		var battle := BATTLE.instantiate()
		battle.show_opening_dialogue = false
		battle.gate_launch_time = 0.0
		battle.management_session = Session.new("normal", 7)
		root.add_child(battle)
		current_scene = battle
		battle._finish(true)
		for i in range(24):
			_send_key(KEY_ENTER)
			if battle.get_node_or_null("CreditsRoll") != null:
				break
		var credits := battle.get_node_or_null("CreditsRoll")
		if credits != null:
			await process_frame
			await process_frame
			var content := credits.find_child("CreditsContent", true, false) as VBoxContainer
			var clip := content.get_parent() as Control
			var roll_seconds := (content.get_combined_minimum_size().y + clip.size.y + 64.0) / CreditsRoll.SCROLL_SPEED
			credits.advance_roll(roll_seconds)
			await process_frame
			var btn := battle.find_child(target_pair[0], true, false) as Button
			if btn != null and btn.is_visible_in_tree():
				btn.pressed.emit()
				await scene_changed
		_check(current_scene != null and current_scene.scene_file_path.ends_with(target_pair[1]),
			"Post-credits %s opens %s" % [target_pair[0], target_pair[1]])
		if is_instance_valid(current_scene):
			current_scene.free()
		await process_frame


func _test_breach_ending_actions() -> void:
	for target in [["EndingMainMenu", "/main_menu.tscn"], ["EndingCodex", "/codex.tscn"]]:
		var session := Session.new()
		var checkpoint := session.battle_checkpoint()
		checkpoint.state.defeats_left = 0
		session.restore_battle_checkpoint(checkpoint)
		var battle := BATTLE.instantiate()
		battle.show_opening_dialogue = false
		battle.management_session = session
		root.add_child(battle)
		current_scene = battle
		battle._on_fortress_hit(1000.0)
		var next := battle.find_child("ContinueAfterBreach", true, false) as Button
		var retry := battle.find_child("RetryBattle", true, false) as Button
		var text := battle.find_child("DialogueText", true, false) as Label
		_check(next.disabled and next.tooltip_text == "失败次数已用尽" and not retry.disabled
			and text.text.contains("剩余失败次数：0") and not session.continue_after_defeat(),
			"At zero reserves the breach panel disables only continuing")
		var abandon := battle.find_child("AbandonCampaign", true, false) as Button
		abandon.pressed.emit()
		var action := battle.find_child(target[0], true, false) as Button
		for step in range(24):
			if action.is_visible_in_tree():
				break
			_send_key(KEY_ENTER)
		_check(session.get_ending() == "breach" and action.is_visible_in_tree()
			and not retry.is_visible_in_tree() and not abandon.is_visible_in_tree()
			and battle.get_node_or_null("CreditsRoll") == null,
			"Finishing the breach story shows only its exits without starting the credits")
		if action.is_visible_in_tree():
			action.pressed.emit()
			await scene_changed
			_check(current_scene.scene_file_path.ends_with(target[1]), "Breach exit opens " + target[1])
		if is_instance_valid(current_scene):
			current_scene.free()
		await process_frame


func _test_demo_retry() -> void:
	var demo := DEMO.instantiate()
	root.add_child(demo)
	var session: Session = demo.get("_session")
	var next := demo.get_node("Management/%StartBattle") as Button
	var loss := demo.get_node("%MockLoss") as Button
	var retry := demo.get_node("%Retry") as Button
	next.pressed.emit()
	session.select("regular", "rest")
	for stage in range(4):
		next.pressed.emit()
	await create_timer(0.93).timeout
	var opening := session.retry_battle()
	loss.pressed.emit()
	_check(session.can_retry_defeat() and not session.is_finished() and not retry.disabled,
		"The management demo simulates a pending breach and offers to retry")
	if not retry.disabled:
		retry.pressed.emit()
		_check(not loss.disabled and session.retry_battle().get("battle_id") == opening.battle_id
			and session.retry_battle().get("defeats_left") == opening.defeats_left,
			"Retry in the management demo restores the opening and preserves the reserve")
	demo.free()


func _result(start: Dictionary, won: bool, light: int) -> Dictionary:
	return {
		"battle_id": start.battle_id, "won": won, "light": light,
		"defeats_left": start.defeats_left,
		"fort_hp": start.fort_hp if won else 0, "ship_hp": start.ship_hp, "ammo": start.ammo,
	}


func _send_key(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL ", message)
