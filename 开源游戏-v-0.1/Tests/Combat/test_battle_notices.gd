extends SceneTree

const BATTLE := preload("res://Scenes/battle.tscn")
const RULES_PATH := "res://Scripts/Combat/battle_notice_rules.gd"
const IMPORTANT_IDS := [&"A1", &"A2", &"A4", &"A5", &"I1", &"I2"]

var _checks := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var battle = _battle()
	_check(not battle.debug_instant_win, "Instant win defaults to off in the battle scene")
	_check(battle.has_node("HUD/BattleNotices"), "The normal battle scene has the shared notice display")
	battle.free()
	_check(ResourceLoader.exists(RULES_PATH), "The shared policy and line catalogue are available")
	if ResourceLoader.exists(RULES_PATH):
		var script := load(RULES_PATH) as Script
		_test_rate_limits(script)
		_test_idle_pools(script)
		await _test_important_hooks()
		await _test_fort_notice_once()
		await _test_regular_layout_and_input()
		await _test_boarding_approach()
		await _test_idle_priority()
		_test_debug_replay()
	print("Battle notices checks: %d/%d passed" % [_checks - _failed, _checks])
	quit(int(_failed > 0))


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FAIL ", message)


func _battle() -> Node2D:
	var battle := BATTLE.instantiate()
	battle.show_opening_dialogue = false
	battle.gate_launch_time = 0.0
	battle.spawn_interval_range = Vector2(9999.0, 9999.0)
	root.add_child(battle)
	battle.set_physics_process(false)
	return battle


func _test_rate_limits(script: Script) -> void:
	var rules = script.new()
	_check(rules.request(&"A1") == &"A1", "The first event is accepted immediately")
	rules.advance(1.49, 200)
	_check(rules.request(&"A2") == &"", "A second event within 1.5 seconds is discarded")
	rules.advance(3.51, 200)
	_check(rules.request(&"A2") == &"A2", "The discarded event does not occupy a rate slot or its once key")
	rules.advance(2.0, 200)
	_check(rules.request(&"A3") == &"", "The third event within ten seconds is discarded")
	rules.advance(3.01, 200)
	_check(rules.request(&"A3") == &"A3", "The ten-second cap releases its oldest display slot")
	rules.advance(5.01, 200)
	_check(rules.request(&"A4") == &"A4", "The fourth event can be shown once both old short-window slots expire")
	rules.advance(2.0, 200)
	_check(rules.request(&"A5") == &"", "The fifth event within thirty seconds is discarded")
	rules.advance(12.97, 200)
	rules.advance(0.03, 200)
	_check(rules.request(&"A5") == &"A5", "The thirty-second cap releases a slot after the oldest notice expires")

	rules = script.new()
	_check(rules.request(&"E2-1") == &"E2-1", "A repeatable battle event is accepted")
	rules.advance(18.35, 200)
	rules.advance(1.55, 200)
	_check(rules.request(&"E2-1") == &"", "A repeat remains muted before its twenty-second cooldown")
	rules.advance(0.2, 200)
	_check(rules.request(&"E2-1") == &"E2-1", "The same line can recur after twenty seconds")

	for group in [[&"B3", 15.0], [&"D1", 15.0], [&"D4", 20.0], [&"D5-1", 20.0], [&"D3", 30.0]]:
		rules = script.new()
		_check(rules.request(group[0]) != &"", "%s is eligible on first request" % group[0])
		rules.advance(group[1] - 1.9, 200)
		rules.advance(1.7, 200)
		_check(rules.request(group[0]) == &"", "%s group is muted before cooldown" % group[0])
		rules.advance(0.3, 200)
		_check(rules.request(group[0]) != &"", "%s is eligible when its group recovers" % group[0])


func _test_idle_pools(script: Script) -> void:
	for example in [[121, "G1-"], [120, "G2-"], [51, "G2-"], [50, "G3-"], [0, "G3-"]]:
		var rules = script.new()
		_check(rules.advance(5.99, example[0]) == &"", "Idle cannot speak in the first six seconds")
		var id: StringName = rules.advance(6.02, example[0])
		_check(String(id).begins_with(example[1]), "Idle selects the correct pool at fortress HP %d" % example[0])
		rules.stop()
		_check(rules.advance(60.0, example[0]) == &"", "Stopping battle suppresses further idle notices")


func _test_important_hooks() -> void:
	for id in IMPORTANT_IDS:
		var battle = _battle()
		var hud := battle.get_node("HUD")
		var batch: Array[EnemySpawner.Arrival] = []
		match id:
			&"A1":
				battle.spawn_enemy(2, null, 1100.0)
			&"A2":
				var ship: EnemyShip = battle.spawn_enemy(2, null, 1100.0)
				# Let the deferred watchtower lock resolve during the first-entry notice.
				await process_frame
				await process_frame
				hud.call("advance_battle_notices", 1.6, 200)
				await process_frame
				await process_frame
				ship.action = EnemyShip.Action.ATTACK_FORTRESS
				ship.fired.emit(Vector2(1050, 360), Vector2(-100, -50), 2, 1.0)
			&"A4":
				battle.fortress_hp = 51.0
				battle._on_fortress_hit(1.0)
			&"A5":
				battle.fortress_hp = 1.0
				battle._on_fortress_hit(1.0)
			&"I1":
				battle.get_node("EnemySpawner").batch_announced.emit(EnemySpawnLevel.Formation.SNAKE, batch)
			&"I2":
				battle.get_node("EnemySpawner").batch_announced.emit(EnemySpawnLevel.Formation.BUTTERFLY, batch)
		await process_frame
		await process_frame
		var card := hud.get_node_or_null("BattleNotices/Important/%s" % id) as Control
		_check(card != null, "%s appears in the important display from its battle event" % id)
		if card != null:
			var label := card.get_node("Text") as Label
			_check(label.get_theme_font_size(&"font_size") in range(26, 31), "%s has the important font size" % id)
			_check(absf(card.get_global_rect().get_center().x - root.get_visible_rect().get_center().x) < 1.0,
				"%s is horizontally centred" % id)
		var old_alert := hud.get_node("Alert") as Label
		_check(not old_alert.visible or old_alert.text.is_empty() or old_alert.modulate.a == 0.0,
			"%s does not also activate the old Alert" % id)
		battle.free()


func _test_fort_notice_once() -> void:
	var battle = _battle()
	var hud := battle.get_node("HUD") as BattleHUD
	hud.notify_battle(&"A1")
	battle.fortress_hp = 51.0
	battle._on_fortress_hit(1.0)
	_check(not battle.management_session.has_shown_fort_notice(&"A4"),
		"A fort threshold dropped by the 1.5-second limit does not consume the campaign occurrence")
	hud.advance_battle_notices(1.6, battle.fortress_hp)
	await process_frame
	await process_frame
	battle.fortress_hp = 51.0
	battle._on_fortress_hit(1.0)
	_check(battle.management_session.has_shown_fort_notice(&"A4") and hud.has_node("BattleNotices/Important/A4"),
		"A later eligible threshold crossing shows and records the campaign occurrence")
	battle.free()


func _test_regular_layout_and_input() -> void:
	var battle = _battle()
	var hud := battle.get_node("HUD")
	hud.call("notify_battle", &"A3")
	await process_frame
	await process_frame
	var card := hud.get_node_or_null("BattleNotices/Regular/A3") as Control
	_check(card != null, "A regular event shows its own left HUD card")
	if card == null:
		battle.free()
		return
	var text := card.get_node("Text") as Label
	_check(text.text == "百姓莫怕，城有咱守", "The displayed line preserves the approved text")
	_check(text.get_theme_font_size(&"font_size") in range(18, 21), "The regular size is 18 to 20 px")
	_check(card.get_global_rect().get_center().x < root.get_visible_rect().size.x * 0.33, "Regular cards are in the upper-left")
	for path in ["AmmoAndParts/Ammo", "AmmoAndParts/Parts", "FortHealth"]:
		var covered := hud.get_node(path) as Control
		_check(not card.get_global_rect().intersects(covered.get_global_rect()), "Regular card leaves %s clear" % path)
	_check(card.mouse_filter == Control.MOUSE_FILTER_IGNORE and text.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"The card and its label ignore pointer input")
	var player := battle.get_node("PlayerShip") as PlayerShip
	var weapon := player.get_node("Combat/Weapon") as PlayerWeapon
	var start_lane := player.lane_index
	var ammo_before := weapon.ammo[0]
	var point := card.get_global_rect().get_center()
	var click := InputEventMouseButton.new()
	click.position = point
	click.global_position = point
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	Input.action_press(&"fire")
	root.push_input(click, true)
	await physics_frame
	await process_frame
	Input.action_release(&"fire")
	click.pressed = false
	root.push_input(click, true)
	_check(weapon.ammo[0] == ammo_before - 1, "Clicking through a notice still fires the cannon")
	var lane_action := &"move_up" if start_lane > 0 else &"move_down"
	Input.action_press(lane_action)
	await physics_frame
	await process_frame
	Input.action_release(lane_action)
	_check(not paused and player.lane_index != start_lane, "Player can change lanes while a popup shows")
	var boss_hint := hud.get_node("BossHint") as Control
	boss_hint.show()
	await process_frame
	await process_frame
	_check(not card.get_global_rect().intersects(boss_hint.get_global_rect()),
		"A visible boss hint and a regular popup each keep their own space")
	battle.free()


func _test_boarding_approach() -> void:
	var battle = _battle()
	var player := battle.get_node("PlayerShip") as PlayerShip
	var boarding := battle.get_node("Boarding") as BoardingFight
	var hud := battle.get_node("HUD") as BattleHUD
	var regular := hud.get_node("BattleNotices/Regular")
	var ship: EnemyShip = battle.spawn_enemy(player.lane_index, null, 1200.0)
	await process_frame
	await process_frame
	hud.advance_battle_notices(1.6, battle.fortress_hp)
	await process_frame
	await process_frame
	battle._check_boarding(0.0)
	_check(not regular.has_node("boarding_approach"), "A distant ship cannot cue the boarding notice")
	var part := ShipParts.Part.HULL
	var gap := ship.combat.hitbox(part).position.x - player.combat.hitbox(part).end.x
	ship.position.x -= gap - 14.0
	ship.lane_index = (player.lane_index + 1) % ship.lanes.lane_count
	battle._check_boarding(0.0)
	_check(not regular.has_node("boarding_approach"), "A nearby ship in another lane cannot cue the boarding notice")
	ship.lane_index = player.lane_index
	battle._check_boarding(0.0)
	var notice := regular.get_node_or_null("boarding_approach") as Control
	_check(notice != null and not boarding.active and not player.controls_locked,
		"Near same-lane hulls prompt boarding before contact without changing controls")
	if notice != null:
		_check((notice.get_node("Text") as Label).text.contains("接舷"), "The new notice explains how to board")
		hud.dismiss_battle_notice(&"boarding_approach")
	hud.advance_battle_notices(32.0, battle.fortress_hp)
	await process_frame
	await process_frame
	hud.advance_battle_notices(1.6, battle.fortress_hp)
	await process_frame
	await process_frame
	battle._check_boarding(0.0)
	_check(not regular.has_node("boarding_approach"), "The same battle cannot display the approach notice again")
	battle.free()


func _test_idle_priority() -> void:
	var battle = _battle()
	var hud := battle.get_node("HUD")
	var notices := hud.get_node("BattleNotices")
	var rules: RefCounted = notices.get("_rules")
	var idle_at: float = rules.get("_next_idle_at")
	hud.call("advance_battle_notices", idle_at - 0.01, 120)
	await process_frame
	await process_frame
	hud.call("advance_battle_notices", 0.02, 120)
	hud.call("notify_battle", &"A3")
	await process_frame
	await process_frame
	var regular := notices.get_node("Regular")
	_check(regular.get_child_count() == 1 and regular.has_node("A3"),
		"A combat event wins when an idle notice becomes due on the same frame")
	battle.free()


func _test_debug_replay() -> void:
	if not OS.is_debug_build():
		return
	var battle = _battle()
	var notices := battle.get_node("HUD/BattleNotices")
	var regular := notices.get_node("Regular")
	var important := notices.get_node("Important")
	var f8 := InputEventKey.new()
	f8.keycode = KEY_F8
	f8.pressed = true
	root.push_input(f8)
	var cycle := notices.get("_debug_cycle") as Tween
	_check(cycle != null, "F8 starts the display's debug playback")
	if cycle != null:
		cycle.pause()
		var shown: Dictionary[StringName, bool] = {}
		for step in range(47):
			for panel in regular.get_children() + important.get_children():
				shown[panel.name] = true
			cycle.custom_step(1.1001)
		_check(shown.size() == 47 and shown.has(&"D5-2") and shown.has(&"boarding_approach"),
			"Playback shows the 46 original lines and the boarding approach line, measured %d" % shown.size())
	battle.free()
