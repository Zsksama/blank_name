extends SceneTree

const BATTLE := preload("res://Scenes/battle.tscn")
const BOSS := "res://Data/Combat/enemy_boss.tres"
const FIREPOWER_2 := "res://Data/Combat/enemy_firepower_2.tres"
const Session := preload("res://Scripts/Management/management_session.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if ResourceLoader.exists(BOSS) and ResourceLoader.exists(FIREPOWER_2):
		_test_arrow_volley()
		_test_cancel()
		_test_impacts(true, false)
		_test_impacts(true, true)
		_test_impacts(false, false)
		_test_partial_dodge()
		_test_boarding_splash()
		_test_boss_morale_lock()
		await _test_boss_sequence()
		await _test_boss_hints()
	else:
		_check(false, "The new enemy configs are present")
	print("Boss barrage checks: %d/%d passed" % [_checks - _failures, _checks])
	quit(0 if _failures == 0 else 1)


func _test_arrow_volley() -> void:
	var battle := _setup()
	var front := _front(battle)
	var enemy: EnemyShip = battle.spawn_enemy(2, load(FIREPOWER_2), front + 160.0)
	var player: PlayerShip = battle.get_node("PlayerShip")
	enemy.step(0.01, player.combat, front, true)
	enemy.step(0.32, player.combat, front, true)
	var arrows := battle.get_node("Projectiles").get_children()
	_check(arrows.size() == 3 and arrows.all(func(arrow: Projectile):
		return arrow.visual == Projectile.Visual.ARROW and arrow.damage == 4.0),
		"Firepower 2 fires a three-arrow volley dealing four damage per arrow")
	if arrows.size() == 3:
		_check(arrows[0].velocity != arrows[1].velocity and arrows[1].velocity != arrows[2].velocity,
			"The three arrows travel on distinct trajectories")
		var count := arrows.size()
		enemy.step(3.6, player.combat, front, true)
		_check(battle.get_node("Projectiles").get_child_count() == count, "The arrow volley waits four seconds before reloading")
	battle.free()


func _test_cancel() -> void:
	var battle := _setup()
	var front := _front(battle)
	var boss: EnemyShip = battle.spawn_enemy(2, load(BOSS), front + 400.0)
	var player: PlayerShip = battle.get_node("PlayerShip")
	var barrage := boss.get_node_or_null("BossBarrage") as Node2D
	_check(barrage != null, "The boss has its own barrage controller")
	if barrage == null:
		battle.free()
		return
	var parts := boss.combat.parts
	var second_sail := 5 as ShipParts.Part
	_check(parts.max_hp(ShipParts.Part.SAIL) == 550.0 and parts.max_hp(second_sail) == 550.0
		and parts.max_hp(ShipParts.Part.HULL) == 1248.0 and parts.max_hp(ShipParts.Part.CANNON) == 1500.0
		and not boss.combat.hitbox(ShipParts.Part.SAIL).intersects(boss.combat.hitbox(second_sail)),
		"The boss has 1248 hull, 550 HP per independent sail, and 1500 gun deck HP")
	boss.step(0.01, player.combat, front, true)
	boss.step(3.48, player.combat, front, true)
	_check(not barrage.visible, "The first 3.5 seconds of charging have no red warning")
	boss.step(0.03, player.combat, front, true)
	_check(barrage.visible, "The red warning appears 2.5 seconds before firing")
	boss.combat.receive_hit(second_sail, ShipParts.Ammo.ANTI_SAIL, 500.0)
	_check(barrage.visible and parts.hp(ShipParts.Part.SAIL) == 550.0 and parts.hp(second_sail) == 0.0,
		"Destroying a sail leaves the other sail and the warning intact")
	boss.combat.receive_hit(ShipParts.Part.CANNON, ShipParts.Ammo.SOLID, 1800.0)
	boss.step(3.0, player.combat, front, true)
	_check(not barrage.visible and battle.get_node("Projectiles").get_child_count() == 0,
		"Destroying the charged gun deck clears the warning and prevents every shot")
	parts.set_hp(ShipParts.Part.CANNON, 1500.0)
	boss.step(10.8, player.combat, front, true)
	boss.step(3.5, player.combat, front, true)
	_check(not barrage.visible, "Cancellation starts a fresh 14-second cooldown before charging again")
	battle.free()


func _test_impacts(target_player: bool, dodge: bool) -> void:
	var battle := _setup()
	var front := _front(battle)
	var player: PlayerShip = battle.get_node("PlayerShip")
	player.combat.targetable = target_player
	player.position.x = front + 300.0
	var boss: EnemyShip = battle.spawn_enemy(2, load(BOSS), front + 425.0)
	var barrage := boss.get_node_or_null("BossBarrage") as Node2D
	if barrage == null:
		_check(false, "The uncancelled boss attack emits a landing volley")
		battle.free()
		return
	var initial_fort: float = battle.fortress_hp
	var initial_hull := player.combat.parts.hp(ShipParts.Part.HULL)
	var impacts := PackedVector2Array()
	var lanes: Lanes = battle.get_node("Lanes")
	var hit_list := [impacts]
	lanes.water_impact.connect(func(lane: int, point: Vector2):
		if lane == 2:
			hit_list[0].append(point))
	boss.step(0.01, player.combat, front, true)
	boss.step(3.51, player.combat, front, true)
	var warning := barrage.global_position
	if dodge:
		player.combat.lane_index = 3
		player.position.y = lanes.lane_bottom_y(3)
	boss.step(2.51, player.combat, front, true)
	var shells := battle.get_node("Projectiles").get_children()
	var visual := Projectile.Visual.ARROW if target_player else Projectile.Visual.MATCHLOCK
	_check(shells.size() == 5 and shells.all(func(shell: Projectile):
		return shell.damage >= 12.0 and shell.damage <= 18.0 and shell.visual == visual),
		"The finished charge releases exactly five shots of 12–18 damage at either range")
	_check(player.combat.parts.hp(ShipParts.Part.HULL) == initial_hull and battle.fortress_hp == initial_fort,
		"The volley resolves only when the shells reach the warned area")
	for shell: Projectile in shells:
		shell._physics_process(0.85)
	impacts = hit_list[0]
	_check(impacts.size() == 5 and Array(impacts).all(func(point: Vector2):
		return ((point - warning) / Vector2(46.0, 14.0)).length() <= 1.001),
		"All five impact points are inside the fixed water warning")
	if target_player:
		_check(battle.fortress_hp == initial_fort and (player.combat.parts.hp(ShipParts.Part.HULL) == initial_hull if dodge
			else player.combat.parts.hp(ShipParts.Part.HULL) < initial_hull),
			"The occupied lane takes damage, while switching lanes escapes the same warning")
	else:
		_check(battle.fortress_hp < initial_fort and player.combat.parts.hp(ShipParts.Part.HULL) == initial_hull,
			"With no player ship in range the boss can hit the fortress")
	boss.boarding_locked = true
	boss.step(0.75, player.combat, front, true)
	_check(not barrage.visible, "The ring clears after the volley lands even while the boss is boarded")
	boss.step(14.0, player.combat, front, true)
	boss.boarding_locked = false
	boss.step(0.01, player.combat, front, true)
	boss.step(3.48, player.combat, front, true)
	_check(not barrage.visible, "The next warning waits for the new charge after cooldown")
	boss.step(0.03, player.combat, front, true)
	_check(barrage.visible, "Boarding during the airborne volley does not reset or suspend its cooldown")
	battle.free()


func _test_partial_dodge() -> void:
	var battle := _setup()
	var player: PlayerShip = battle.get_node("PlayerShip")
	var lanes: Lanes = battle.get_node("Lanes")
	player.combat.targetable = true
	player.combat.previous_lane = 2
	player.combat.lane_index = 3
	player.position = Vector2(600.0, lanes.lane_bottom_y(2) + 25.0)
	var hull_before := player.combat.parts.hp(ShipParts.Part.HULL)
	battle._on_boss_impact(2, Vector2(600.0, lanes.lane_bottom_y(2) - 27.0), 16.0)
	_check(player.combat.parts.hp(ShipParts.Part.HULL) == hull_before,
		"A shell landing high in the warning misses the hull that is already below it during a lane change")
	battle.free()


func _test_boarding_splash() -> void:
	var battle := _setup()
	var boss: EnemyShip = battle.spawn_enemy(2, load(BOSS), 600.0)
	var boarding := battle.get_node("Boarding") as BoardingFight
	boarding._apply_exchange_damage(boss.combat, 20.0)
	var parts := boss.combat.parts
	_check(parts.hp(ShipParts.Part.HULL) == 1228.0 and parts.hp(ShipParts.Part.SAIL) == 544.0
		and parts.hp(ShipParts.Part.SECOND_SAIL) == 544.0,
		"Boarding applies the existing spill damage to both of the boss's sails")
	battle.free()


func _test_boss_morale_lock() -> void:
	var battle := _setup(7)
	var lock_tag := battle.get_node_or_null("HUD/Morale/LockTag") as Label
	var morale_backing := battle.get_node_or_null("HUD/Morale/Backing") as Control
	var morale_percent := battle.get_node("HUD/Morale/Percent") as Label
	battle._physics_process(0.1)
	_check(lock_tag != null and lock_tag.visible and lock_tag.text == "锁底15%"
		and morale_backing != null and is_equal_approx(morale_backing.morale_floor, 0.15),
		"Battle seven shows the 15%% boss morale floor indicator while morale is above the floor")
	var escort: EnemyShip = battle.spawn_enemy(0, null, 850.0)
	battle.morale_bias = -1.0
	battle._physics_process(0.1)
	_check(is_equal_approx(battle.enemy_morale, 0.15) and escort.action != EnemyShip.Action.FLEE
		and morale_percent.text == "15%" and lock_tag != null and lock_tag.visible and lock_tag.text == "已锁15%",
		"A pending boss pins morale at 15%%, activates the locked visual tag, and keeps the escort fighting, measured %.2f"
		% battle.enemy_morale)
	battle._spawner.resolve_unspawned()
	var first: EnemyShip = battle.spawn_enemy(1, load(BOSS), 900.0)
	var later: EnemyShip = battle.spawn_enemy(3, load(BOSS), 1000.0)
	later.combat.apply_raw_damage(ShipParts.Part.HULL, later.combat.parts.max_hp(ShipParts.Part.HULL))
	battle._physics_process(0.1)
	_check(is_equal_approx(battle.enemy_morale, 0.15) and not battle._retreat_started
		and escort.action != EnemyShip.Action.FLEE and lock_tag != null and lock_tag.visible and lock_tag.text == "已锁15%",
		"The older living boss holds the displayed morale, lock indicator, and escort after the latest arrival sinks, measured %.2f"
		% battle.enemy_morale)
	var player: PlayerShip = battle.get_node("PlayerShip")
	first.combat.parts.set_hp(ShipParts.Part.CANNON, 0.0)
	first.step(0.1, player.combat, _front(battle), true, 0.01)
	_check(first.action != EnemyShip.Action.FLEE, "The boss itself does not retreat even with a disabled gun deck")
	first.combat.apply_raw_damage(ShipParts.Part.HULL, first.combat.parts.max_hp(ShipParts.Part.HULL))
	battle._physics_process(0.1)
	_check(battle.enemy_morale < 0.10 and battle._retreat_started and escort.action == EnemyShip.Action.FLEE
		and lock_tag != null and not lock_tag.visible and is_equal_approx(morale_backing.morale_floor, 0.0),
		"Clearing the last boss removes the floor lock indicator and lets the escort withdraw")
	battle.free()


func _test_boss_sequence() -> void:
	for difficulty in ["easy", "normal", "hard"]:
		var expected: int = {"easy": 1, "normal": 2, "hard": 3}[difficulty]
		var battle := _setup(7, 6.0, difficulty)
		var visible: Array[EnemyShip] = []
		var entrance_times: Array[float] = []
		for turn in range(300):
			battle._physics_process(0.1)
			for boss in _live_bosses(battle):
				if boss.global_position.x <= root.get_visible_rect().end.x and not visible.has(boss):
					visible.append(boss)
					entrance_times.append(0.1 * (turn + 1))
		var bosses := _live_bosses(battle)
		print("Boss entrances · %s · combat seconds %s" % [difficulty, entrance_times])
		_check(visible.size() == expected and bosses.size() == expected and not battle._spawner.has_pending_boss(),
			"%s has exactly %d concurrent bosses on screen without sinking any, measured %s"
			% [difficulty, expected, entrance_times])
		for index in range(1, entrance_times.size()):
			var gap := entrance_times[index] - entrance_times[index - 1]
			_check(absf(gap - 6.0) < 0.15, "%s boss entrances are six seconds apart, measured %.2f" % [difficulty, gap])
		if difficulty == "hard" and bosses.size() == expected:
			battle.morale_bias = -1.0
			bosses.reverse()
			for boss in bosses:
				boss.combat.apply_raw_damage(ShipParts.Part.HULL, boss.combat.parts.max_hp(ShipParts.Part.HULL))
			for escort in battle._live_enemies():
				escort.position.x = root.get_visible_rect().end.x + escort.config.navigation_width
			battle._physics_process(0.1)
			await process_frame
			_check(battle.is_over and battle.kills == 3 and battle.enemies_defeated == battle.enemy_total
				and battle.management_session.get_ending() in ["dim", "vigil"],
				"Sinking all three bosses and making the escorts withdraw accounts for the entire final roster")
		battle.free()


func _live_bosses(battle: Node2D) -> Array[EnemyShip]:
	var ships: Array[EnemyShip] = battle._live_enemies()
	return ships.filter(func(ship: EnemyShip): return ship.config.enemy_type == EnemyShipConfig.Type.BOSS)


func _test_boss_hints() -> void:
	var battle := _setup(7)
	var hint := battle.get_node_or_null("HUD/BossHint") as Control
	_check(hint != null, "Battle seven has a non-modal boss hint panel")
	if hint == null:
		battle.free()
		return
	var line := hint.get_node("Text") as Label
	var front := _front(battle)
	var player: PlayerShip = battle.get_node("PlayerShip")
	var boss: EnemyShip = battle.spawn_enemy(2, load(BOSS), 1600.0)
	battle._process(0.0)
	_check(not hint.visible, "The arrival hint waits until the boss enters the visible screen")
	var barrage := boss.get_node("BossBarrage") as BossBarrage
	barrage.step(0.01, player.combat, boss.position.x - 20.0, true)
	_check(barrage._charge_left == 0.0, "The first boss holds its charge during its entrance")
	boss.position.x = front + 400.0
	battle._process(0.0)
	_check(hint.visible and line.text.contains("两张黑帆") and not paused,
		"The visible boss shows its arrival line without pausing")
	_check(Engine.time_scale < 1.0, "The entrance has a short slow-motion beat")
	var entrance_deadline := Time.get_ticks_msec() + 1000
	while barrage.waiting_for_entrance and Time.get_ticks_msec() < entrance_deadline:
		await process_frame
	_check(not barrage.waiting_for_entrance and is_equal_approx(Engine.time_scale, 1.0)
		and GameAudio.shared().current_bgm == &"bgm_boss",
		"The entrance restores gameplay speed and switches to the boss music")
	_check(barrage.is_charge_visible() and not barrage.visible,
		"The weapon deck signals the charge before a valid landing area is drawn")
	_check(hint.size.y <= 120.0 and hint.get_global_rect().encloses(line.get_global_rect()),
		"The wrapping text fits inside a compact hint panel")
	var previous_canvas := root.canvas_transform
	root.canvas_transform = Transform2D(0.0, Vector2(2.6, 2.6), 0.0, Vector2(-500.0, -250.0))
	battle._process(0.0)
	var hint_transform := hint.get_global_transform_with_canvas()
	_check(hint_transform.origin.is_equal_approx(Vector2(24.0, 90.0))
		and hint_transform.get_scale().is_equal_approx(Vector2.ONE),
		"The hint stays at normal size in the top-left during a boarding zoom")
	root.canvas_transform = previous_canvas
	battle._process(0.0)
	var empty_notice := battle.get_node("HUD/AmmoAndParts/EmptyMessage") as Label
	_check(not hint.get_global_rect().intersects(empty_notice.get_global_rect()),
		"The hint does not cover the empty-ammo notice next to it")
	boss.step(0.01, player.combat, front, true)
	boss.step(3.51, player.combat, front, true)
	_check(hint.visible and line.text.contains("海面亮红圈"), "The first red circle replaces the arrival line")
	if barrage.has_method("_pulse_phase"):
		var start := float(barrage.call("_pulse_phase", 2.5))
		var first := float(barrage.call("_pulse_phase", 2.0))
		var last := float(barrage.call("_pulse_phase", 0.5))
		var end := float(barrage.call("_pulse_phase", 0.0))
		var in_flight := float(barrage.call("_pulse_phase", -0.5))
		_check(first > start and end - last > first - start and in_flight - end > end - last,
			"The red circle pulses faster through the warning and flight")
	else:
		_check(false, "The red circle pulses faster near impact")
	boss.combat.apply_raw_damage(ShipParts.Part.CANNON, 1500.0)
	_check(hint.visible and line.text.contains("火器打哑了"), "An actual gun-deck interruption replaces the warning")
	boss.combat.apply_raw_damage(ShipParts.Part.HULL, 1300.0)
	var next_boss: EnemyShip = battle.spawn_enemy(2, load(BOSS), front + 400.0)
	battle._process(0.0)
	next_boss.step(0.01, player.combat, front, true)
	next_boss.step(3.51, player.combat, front, true)
	_check(line.text.contains("火器打哑了"), "Subsequent bosses do not repeat the arrival and first-circle hints")
	next_boss.step(2.51, player.combat, front, true)
	_check(line.text.contains("火器打哑了"), "The impact hint waits for the uncancelled shells to land")
	for shell: Projectile in battle.get_node("Projectiles").get_children():
		shell._physics_process(0.85)
	_check(hint.visible and line.text.contains("好大的水花"), "Only a real barrage landing shows the impact hint")
	await create_timer(2.2).timeout
	_check(not hint.visible, "The current hint clears after about two seconds")
	battle.free()


func _setup(battle_id: int = 1, spawn_interval: float = 9999.0, difficulty := "normal") -> Node2D:
	var battle := BATTLE.instantiate()
	battle.show_opening_dialogue = false
	battle.gate_launch_time = 0.0
	battle.spawn_seed = 20
	battle.spawn_interval_range = Vector2(spawn_interval, spawn_interval)
	battle.management_session = Session.new(difficulty, battle_id)
	root.add_child(battle)
	battle.set_physics_process(false)
	var player: PlayerShip = battle.get_node("PlayerShip")
	player.combat.targetable = false
	return battle


func _front(battle: Node2D) -> float:
	return battle.get_node("Fortress").target_x(2)


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL ", message)
