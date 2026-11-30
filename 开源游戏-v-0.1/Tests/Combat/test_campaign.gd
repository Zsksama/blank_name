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
	_test_story_branches()
	_test_fort_reduction()
	await _test_intro_and_debug_win()
	await _test_live_campaign()
	await _test_retry_button()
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
		_check(session.enter_rest(result) and session.is_finished() and not session.is_resting(),
			"A breach on battle %d reaches its ending before any port income" % battle_id)
		var ending = session.call("get_ending") if session.has_method("get_ending") else null
		_check(ending == "breach" and session.retry_battle().is_empty(), "Defeat selects the breach ending")
		var retry: Dictionary = session.call("retry_defeat") if session.has_method("retry_defeat") else {}
		_check(retry.get("battle_id") == battle_id and retry.get("ammo") == start.ammo
			and retry.get("light") == start.light and retry.get("defeats_left") == 1
			and session.get_ledger().is_empty() and not session.is_finished(),
			"Retry rolls back battle inventory and date while consuming one reserve")


func _test_story_branches() -> void:
	var empty_gate := Story.briefing(5, {}).get(1)
	var new_guns := Story.briefing(5, {"A2": 1}).get(1)
	_check(empty_gate.contains("水门还空着") and new_guns.contains("新炮架稳了") and new_guns.contains("中道仍"),
		"The fifth briefing reads the cannon rank and describes the actual covered lanes")
	var vigil: PackedStringArray = Story.ending("vigil").pages
	var dim: PackedStringArray = Story.ending("dim").pages
	var breach: PackedStringArray = Story.ending("breach").pages
	_check(vigil.slice(1, -1) == dim.slice(1, -1) and vigil[2].contains("在历史变迁中被拆除")
		and vigil[-1] != dim[-1] and not "".join(breach).contains("迁界令"),
		"Both victories recount the later history and have their own last line, while the breach closes privately")


func _test_fort_reduction() -> void:
	var expected := [Vector2(0, 0), Vector2(1, 4), Vector2(2, 6), Vector2(4, 10)]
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
		var capped := true
		for i in range(80):
			battle.fortress_hp = battle.fortress_hp_cap
			battle._on_fortress_hit(20.0)
			var reduced: float = 20.0 - (battle.fortress_hp_cap - battle.fortress_hp)
			low = minf(low, reduced)
			high = maxf(high, reduced)
			battle.fortress_hp = battle.fortress_hp_cap
			battle._on_fortress_hit(4.0)
			var inflicted: float = battle.fortress_hp_cap - battle.fortress_hp
			capped = capped and inflicted >= 1.59 and inflicted <= 4.0
		_check(Vector2(low, high) == expected[rank] and capped,
			"Fortress rank %d applies its roll range and leaves at least forty percent of chip damage" % rank)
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
		_send_key(KEY_SPACE)
		await process_frame
		_check(body != null and initial_characters >= 0 and body.visible_ratio == 1.0 and paused,
			"Space reveals the rest of the currently typing line")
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
		_check(session.is_resting() and session.get_state().battle_id == 1
			and current_scene != battle, "The enabled key takes the real victory settlement into the port")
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
		battle.debug_instant_win = true
		battle.end_delay = 0.0
		_send_key(KEY_KP_MULTIPLY)
		if expected_id == 7:
			_check(current_scene == battle and session.is_finished()
				and battle.get_node("CampaignDialogue").visible and session.get_state().day == 7,
				"The seventh win shows an ending without loading another port")
			break
		await scene_changed
		var rest := current_scene
		_check(rest.scene_file_path.ends_with("/management.tscn") and session.is_resting(),
			"Victory %d loads the real five-stage management scene" % expected_id)
		var next := rest.get_node("%StartBattle") as Button
		next.pressed.emit()
		session.select("regular", "rest")
		for stage in range(4):
			next.pressed.emit()
		await scene_changed
	current_scene.free()
	await process_frame


func _test_retry_button() -> void:
	var battle := BATTLE.instantiate()
	battle.show_opening_dialogue = false
	battle.management_session = Session.new("normal", 4)
	root.add_child(battle)
	current_scene = battle
	var session: Session = battle.management_session
	battle._on_fortress_hit(1000.0)
	for i in range(4):
		_send_key(KEY_SPACE)
	var retry := battle.find_child("RetryBattle", true, false) as Button
	_check(retry != null and retry.is_visible_in_tree(), "Defeat with a reserve offers to retry the battle")
	if retry != null and retry.is_visible_in_tree():
		retry.pressed.emit()
		await scene_changed
		_check(current_scene.management_session == session and current_scene.spawn_level.level_id == 4
			and current_scene.defeats_left == 1 and current_scene.fortress_hp == 200.0,
			"Clicking the retry button launches the same battle with its opening fortress and spent reserve")
	current_scene.free()
	await process_frame


func _complete_rest(session: Session) -> void:
	session.advance_stage()
	session.select("regular", "rest")
	for i in range(4):
		session.advance_stage()
	session.start_battle()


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
	_check(session.is_finished() and session.get_state().fort_hp == 0 and not retry.disabled,
		"The management demo simulates a real breach and offers to retry with a reserve")
	if not retry.disabled:
		retry.pressed.emit()
		_check(not loss.disabled and session.retry_battle().get("battle_id") == opening.battle_id
			and session.retry_battle().get("defeats_left") == opening.defeats_left - 1,
			"Retry in the management demo restores the battle controls and consumes a reserve")
	demo.free()


func _result(start: Dictionary, won: bool, light: int) -> Dictionary:
	return {
		"battle_id": start.battle_id, "won": won, "light": light,
		"defeats_left": start.defeats_left if won else start.defeats_left - 1,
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
