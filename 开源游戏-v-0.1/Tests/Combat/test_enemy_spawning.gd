extends SceneTree

const BATTLE := preload("res://Scenes/battle.tscn")
const MANAGEMENT_SESSION := preload("res://Scripts/Management/management_session.gd")
const SEED := 155827

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_level_rosters()
	_test_first_arrivals()
	_test_production_snake_centers()
	_test_boss_opening()
	_test_enemy_types()
	_test_new_enemy_stats()
	_test_retreat_speed()
	_test_fast_ship_sway()
	_test_same_lane_patrol()
	_test_fortress_hit_rate(260.0)
	_test_fortress_hit_rate(290.0)
	_test_opening_wave()
	await _test_boarding_contact()
	_test_capacity()
	_test_formations()
	_test_required_snake_ends()
	_test_snake_limits()
	_test_snake_spacing()
	await _test_butterfly_notice()
	await _test_victory_after_retreat()
	await _test_global_retreat_skips_pending_roster()
	print("Enemy spawning checks: %d/%d passed" % [_checks - _failures, _checks])
	quit(0 if _failures == 0 else 1)


func _test_level_rosters() -> void:
	var spawner := _spawner(EnemySpawner.LEVELS[0], SEED)
	var budgets := [24, 42, 55, 62, 80, 95, 110]
	var eligible := [[0], [0, 4], [0, 4, 3], [0, 4, 3, 1], [0, 4, 3, 1, 2]]
	var guaranteed := [[], [], [3], [], [2], [2, 2], [2, 5]]
	var formations := [[], [], [1], [1, 2], [1, 2], [1, 2], [1, 2]]
	_check(EnemySpawner.LEVELS.size() == 7, "The production campaign has seven enemy rosters")
	for index in range(mini(EnemySpawner.LEVELS.size(), budgets.size())):
		var level := EnemySpawner.LEVELS[index]
		spawner.begin(level, "easy", SEED, Vector2(6, 6), "")
		var cost := 0
		for config in spawner.purchased:
			cost += config.cost
		var required_types := spawner.required.map(func(config): return config.enemy_type)
		required_types.sort()
		var allowed: Array = eligible[mini(index, eligible.size() - 1)]
		_check(level.display_name == "第 %d 次来犯" % (index + 1) and level.level_id == index + 1,
			"Level %d has the attack number in its display name" % (index + 1))
		_check(level.budget == budgets[index] and required_types == guaranteed[index]
			and level.formation_pool == formations[index] and level.allowed_types == allowed,
			"Level %d has the specified formation pool, budget and free/eligible ships (budget %d, required %s)"
			% [index + 1, level.budget, required_types])
		_check(level.time_of_day == ("day" if index < 3 else "night")
			and (level.weather == "storm") == (index == 6)
			and (level.wave_amplitude_scale() > 1.0) == (index == 6),
			"Level %d uses the correct daylight, weather, and sea state" % (index + 1))
		_check(cost >= budgets[index] - 2 and cost <= budgets[index]
			and spawner.purchased.all(func(config): return allowed.has(config.enemy_type))
			and spawner.enemy_total == spawner.purchased.size() + guaranteed[index].size(),
			"Level %d spends the whole affordable budget on eligible ships only" % (index + 1))
	spawner.begin(EnemySpawner.LEVELS[1], "easy", SEED, Vector2(6, 6), "")
	var first_plan := spawner.purchased.duplicate()
	spawner.begin(EnemySpawner.LEVELS[1], "easy", SEED, Vector2(6, 6), "")
	_check(spawner.purchased == first_plan, "The same seed reproduces the ordered roster")
	spawner.begin(EnemySpawner.LEVELS[0], "normal", SEED, Vector2(6, 6), "")
	_check(spawner.enemy_total == 12, "The normal multiplier applies to budget before purchasing")
	spawner.begin(EnemySpawner.LEVELS[0], "hard", SEED, Vector2(6, 6), "")
	_check(spawner.enemy_total == 16, "The hard multiplier applies to budget before purchasing")
	spawner.free()


func _test_first_arrivals() -> void:
	var debuts := [
		Vector2i(2, EnemyShipConfig.Type.FIREPOWER_2),
		Vector2i(4, EnemyShipConfig.Type.NORMAL),
		Vector2i(5, EnemyShipConfig.Type.HEAVY),
	]
	for opening: Vector2i in debuts:
		var spawner := _spawner(EnemySpawner.LEVELS[opening.x - 1], SEED)
		var occupied := PackedInt32Array([0, 0, 0, 0, 0])
		spawner.advance(6.0, occupied, false)
		var batch := spawner.advance(0.66, occupied, false)
		_check(not batch.is_empty() and batch[0].config.enemy_type == opening.y,
			"Level %d introduces its new type in the first arrival" % opening.x)
		spawner.free()


func _test_production_snake_centers() -> void:
	var level := EnemySpawner.LEVELS[2].duplicate(true) as EnemySpawnLevel
	level.formation_chance = 0.0
	level.max_alive = 5
	var spawner := _spawner(level, SEED)
	var blocked := PackedInt32Array([1, 1, 1, 0, 0])
	spawner.advance(6.0, blocked, false)
	_check(spawner.advance(0.66, blocked, false).is_empty(),
		"Level three keeps its forced opening snake together while fewer than four ships can enter")
	var occupied := PackedInt32Array([0, 0, 0, 0, 0])
	spawner.advance(6.0, occupied, false)
	var opening := spawner.advance(0.66, occupied, false)
	_check(opening.size() >= 4 and opening[0].leads_snake
		and opening[floori(opening.size() * 0.5)].config.enemy_type == EnemyShipConfig.Type.FIREPOWER_1,
		"Level three opens with a snake centered on Firepower Ship 1 even when every chance roll would fail")
	spawner.free()

	for index in range(2, EnemySpawner.LEVELS.size()):
		level = EnemySpawner.LEVELS[index].duplicate(true) as EnemySpawnLevel
		level.formation_pool.assign([EnemySpawnLevel.Formation.SNAKE])
		level.formation_chance = 1.0
		spawner = _spawner(level, SEED)
		var entered := 0
		for turn in range(50):
			occupied.fill(0)
			spawner.advance(6.0, occupied, false)
			var batch := spawner.advance(0.66, occupied, false)
			if not batch.is_empty() and batch[0].leads_snake:
				_check(batch[floori(batch.size() * 0.5)].config.enemy_type == EnemyShipConfig.Type.FIREPOWER_1,
					"Every level %d snake has Firepower Ship 1 in its center" % (index + 1))
			entered += batch.size()
			if spawner.is_exhausted():
				break
		_check(entered == spawner.enemy_total and spawner.is_exhausted(),
			"A level %d roster can finish entering after its last eligible snake center is used" % (index + 1))
		spawner.free()


func _test_boss_opening() -> void:
	if EnemySpawner.LEVELS.size() < 7:
		return
	var spawner := _spawner(EnemySpawner.LEVELS.back(), SEED)
	var occupied := PackedInt32Array([0, 0, 0, 0, 0])
	spawner.advance(6.0, occupied, false)
	var blocked := PackedInt32Array([2, 2, 2, 2, 2])
	_check(spawner.advance(0.66, blocked, false).is_empty(), "The opening boss waits when its lane fills after the cue")
	spawner.advance(6.0, occupied, false)
	var opening := spawner.advance(0.66, occupied, false)
	_check(opening.size() == 1 and opening[0].config.enemy_type == EnemyShipConfig.Type.BOSS and not opening[0].leads_snake,
		"The level seven boss retries in its own opening batch outside all formations")
	_check(spawner.resolve_unspawned() == spawner.enemy_total - opening.size() and spawner.is_exhausted(),
		"Retreat still accounts for the whole pending roster after the opening boss enters")
	spawner.free()


func _test_enemy_types() -> void:
	var battle = _battle()
	var expected := [
		[30.0, 30.0, 38.0, 10.0, 20.0, 24.0, 3, 430.0, 4.0, Projectile.Visual.ARROW],
		[30.0, 55.0, 38.0, 10.0, 20.0, 16.0, 5, 420.0, 4.0, Projectile.Visual.ARROW],
		[50.0, 110.0, 77.0, 10.0, 30.0, 16.0, 8, 460.0, 10.0, Projectile.Visual.MATCHLOCK],
	]
	var textures: Array[Texture2D] = []
	var player := battle.get_node("PlayerShip") as PlayerShip
	var projectiles := battle.get_node("Projectiles") as Node2D
	for type in [EnemyShipConfig.Type.FAST, EnemyShipConfig.Type.NORMAL, EnemyShipConfig.Type.HEAVY]:
		var ship: EnemyShip = battle.spawn_enemy(0, EnemySpawner.TYPES[type])
		var stats: Array = expected[type]
		ship.position.x = 60.0 + stats[7]
		for part in [ShipParts.Part.SAIL, ShipParts.Part.HULL, ShipParts.Part.CANNON, ShipParts.Part.RUDDER, ShipParts.Part.RAM]:
			_check(ship.combat.parts.max_hp(part) == stats[part], "%s has the specified part HP" % ship.config.display_name)
		_check(ship.config.cost == stats[6] and ship._speed() == stats[5] and ship.config.attack_range == stats[7],
			"%s has the specified cost, speed and range" % ship.config.display_name)
		_check(ship.config.sprite not in textures, "Each type has its own source sprite")
		textures.append(ship.config.sprite)
		var deck := ship.combat.hitbox(ShipParts.Part.CANNON)
		var hull := ship.combat.hitbox(ShipParts.Part.HULL)
		_check(deck.position.y < hull.position.y and deck.get_center().x < ship.global_position.x
			and deck.has_point(ship.combat.muzzle_position(-1.0)),
			"The front-deck hitbox covers the weapon's launch point")
		ship.step(0.01, player.combat, 60.0, true)
		ship.step(0.31, player.combat, 60.0, true)
		var shot := projectiles.get_child(-1) as Projectile
		_check(shot != null and shot.visual == stats[9] and shot.damage == stats[8] and ship._reload == 3.0,
			"%s fires the configured shot at its maximum range" % ship.config.display_name)
		if shot != null:
			var sprite := shot.get_node("Sprite2D") as Sprite2D
			var is_arrow: bool = stats[9] == Projectile.Visual.ARROW
			_check(not sprite.visible if is_arrow else sprite.visible and sprite.scale.x < 0.31,
				"Arrows use drawn strokes and matchlocks use smaller cannonball art")
	_check(textures.all(func(texture: Texture2D): return texture != null),
		"All three enemy types load their source sprites")
	battle.free()


func _test_new_enemy_stats() -> void:
	var types := EnemySpawner.TYPES
	var expected := [
		[EnemyShipConfig.Type.FIREPOWER_1, [20.0, 25.0, 20.0, 10.0, 15.0], 22.0, 320.0, 420.0, 60.0, 1.0, 4],
		[EnemyShipConfig.Type.FIREPOWER_2, [30.0, 45.0, 25.0, 10.0, 20.0], 16.0, 130.0, 180.0, 90.0, 1.1, 6],
		[EnemyShipConfig.Type.BOSS, [550.0, 1248.0, 1500.0, 30.0, 40.0, 550.0], 12.0, 260.0, 450.0, 300.0, 2.5, 25],
	]
	for stats: Array in expected:
		var config: EnemyShipConfig = types.get(stats[0])
		_check(config != null, "The spawner can create enemy type %d" % stats[0])
		if config == null:
			continue
		_check(config.build_damage_profile().max_hp == PackedFloat64Array(stats[1])
			and config.speed == stats[2] and config.stop_distance == stats[3] and config.attack_range == stats[4]
			and config.boarding_power == stats[5] and config.boarding_tonnage == stats[6] and config.cost == stats[7],
			"%s uses the specified combat stats (speed %.0f, HP %s)"
			% [config.display_name, config.speed, config.build_damage_profile().max_hp])
	var firepower_1: EnemyShipConfig = types.get(EnemyShipConfig.Type.FIREPOWER_1)
	var firepower_2: EnemyShipConfig = types.get(EnemyShipConfig.Type.FIREPOWER_2)
	if firepower_1 != null and firepower_2 != null:
		_check(firepower_1.attack_style == Projectile.Visual.MATCHLOCK and firepower_1.attack_damage == 6.0
			and firepower_1.attack_interval == 3.0 and firepower_1.volley_size == 1,
			"Firepower Ship 1 fires one six-damage matchlock shot every three seconds")
		_check(firepower_2.attack_style == Projectile.Visual.ARROW and firepower_2.attack_damage == 4.0
			and firepower_2.attack_interval == 4.0 and firepower_2.volley_size == 3
			and firepower_2.player_stop_distance == 130.0,
			"Firepower Ship 2 closes in for a three-arrow volley, four damage per arrow every four seconds")


func _test_retreat_speed() -> void:
	var battle = _battle()
	var player := battle.get_node("PlayerShip") as PlayerShip
	var expected := [3.0, 3.45, 3.45, 3.45, 3.45]
	for config: EnemyShipConfig in EnemySpawner.TYPES.values():
		if config.enemy_type == EnemyShipConfig.Type.BOSS:
			continue
		for sail_fraction in [1.0, 0.5]:
			# Leave room for the full retreat speed before the sinking animation slows the ship at the right edge.
			var start_x := 700.0
			var ship: EnemyShip = battle.spawn_enemy(0, config, start_x)
			ship.combat.parts.set_hp(ShipParts.Part.SAIL, ship.combat.parts.max_hp(ShipParts.Part.SAIL) * sail_fraction)
			ship.step(0.5, player.combat, 60.0, true)
			var advance := start_x - ship.position.x
			var turn_x := ship.position.x
			ship.step(0.5, player.combat, 60.0, true, 0.09)
			var retreat := ship.position.x - turn_x
			_check(ship.action == EnemyShip.Action.FLEE and advance > 0.0
				and is_equal_approx(retreat, expected[config.enemy_type] * advance),
				"%s uses its type-specific retreat multiplier at %.0f%% sail health, measured %.2f"
				% [config.display_name, sail_fraction * 100.0, retreat / advance])
			ship.free()
	battle.free()


func _test_fast_ship_sway() -> void:
	seed(SEED)
	var battle = _battle()
	var player := battle.get_node("PlayerShip") as PlayerShip
	var fortress := battle.get_node("Fortress") as Fortress
	var front := fortress.target_x(0)
	var fast: EnemyShip = battle.spawn_enemy(0, EnemySpawner.TYPES[EnemyShipConfig.Type.FAST], front + 540.0)
	fast._sway_phase = 0.0
	var distant := _measure_sway(fast, player, front, 180)
	_check(distant.fastest_right == 0.0 and distant.strongest_weave == 0.0 and is_equal_approx(fast.position.x, front + 468.0),
		"The fast ship moves straight at cruise speed before reaching the fortress")
	fast.position.x = front + 299.0
	fast._stop_offset = -60.0
	fast._sway_phase = 0.0
	var running := _measure_sway(fast, player, front, 300)
	var advanced := fast.position.x < front + 275.0
	fast._stop_offset = 0.0
	fast.position.x = front + fast.config.stop_distance
	var stationary := _measure_sway(fast, player, front, 660)
	_check(advanced and running.fastest_right > 10.0 and running.fastest_left < -15.0,
		"Near the fortress the fast ship reverses horizontally while making progress")
	_check(stationary.span >= 20.0 and stationary.span <= 75.01 and stationary.farthest_x <= front + 300.01
		and stationary.peak_speed <= 14.01 and fast.action == EnemyShip.Action.ATTACK_FORTRESS,
		"The stopped fast ship patrols inside its closer sway range")
	_check(maxf(running.water_gap, stationary.water_gap) < 0.01,
		"A weaving fast ship keeps its keel on the lane waterline")
	_check(maxf(running.peak_speed, stationary.peak_speed) <= 24.01, "Horizontal movement is capped at 24 px/s")
	battle.free()


func _test_same_lane_patrol() -> void:
	seed(SEED)
	var battle = _battle()
	var player := battle.get_node("PlayerShip") as PlayerShip
	var front: float = battle.get_node("Fortress").target_x(0)
	var normal := EnemySpawner.TYPES[EnemyShipConfig.Type.NORMAL]
	var first: EnemyShip = battle.spawn_enemy(0, normal, front + 282.0)
	var second: EnemyShip = battle.spawn_enemy(0, normal, front + 405.0)
	var shots := [0, 0]
	first.fired.connect(func(_origin, _velocity, _lane, _damage): shots[0] += 1)
	second.fired.connect(func(_origin, _velocity, _lane, _damage): shots[1] += 1)
	var closest := INF
	var moving := [false, false]
	var rightmost := -INF
	for frame in range(1500):
		first.step(1.0 / 60.0, player.combat, front, true)
		second.step(1.0 / 60.0, player.combat, front, true)
		closest = minf(closest, second.position.x - first.position.x)
		rightmost = maxf(rightmost, second.position.x)
		moving[0] = moving[0] or first.horizontal_speed > 0.1
		moving[1] = moving[1] or second.horizontal_speed > 0.1
	_check(closest >= 89.99 and closest < 120.0, "Same-lane firing ships can partially overlap with a 90 px floor")
	_check(moving.all(func(value): return value) and rightmost <= front + normal.attack_range + 0.01,
		"Both ships move back at their own pace without leaving their firing range")
	_check(shots[0] >= 5 and shots[1] >= 5, "Both ships keep firing during the patrol")
	battle.free()


func _measure_sway(ship: EnemyShip, player: PlayerShip, fortress_front: float, frames: int) -> Dictionary:
	var high := -INF
	var low := INF
	var fastest_left := 0.0
	var fastest_right := 0.0
	var strongest_weave := 0.0
	var water_gap := 0.0
	var water_y := ship.lanes.lane_bottom_y(ship.lane_index)
	for frame in range(frames):
		var last := ship.position
		ship.step(1.0 / 60.0, player.combat, fortress_front, true)
		var x := ship.position.x
		if frame > 100:
			high = maxf(high, x)
			low = minf(low, x)
		var speed := (x - last.x) * 60.0
		fastest_left = minf(fastest_left, speed)
		fastest_right = maxf(fastest_right, speed)
		strongest_weave = maxf(strongest_weave, ship.weave_strength)
		water_gap = maxf(water_gap, absf(ship.position.y - water_y))
	return {"span": high - low, "farthest_x": high, "fastest_left": fastest_left, "fastest_right": fastest_right,
		"peak_speed": maxf(-fastest_left, fastest_right), "water_gap": water_gap, "strongest_weave": strongest_weave}


func _test_fortress_hit_rate(distance: float) -> void:
	var battle = _battle()
	battle._rng.seed = SEED
	var player := battle.get_node("PlayerShip") as PlayerShip
	var projectiles := battle.get_node("Projectiles") as Node2D
	var fortress := battle.get_node("Fortress") as Fortress
	var front := fortress.target_x(0)
	var sample_x := front + distance
	var hits := [0, 0]
	for type in [EnemyShipConfig.Type.FAST, EnemyShipConfig.Type.NORMAL]:
		var config := EnemySpawner.TYPES[type]
		for i in range(24):
			var ship: EnemyShip = battle.spawn_enemy(0, config, sample_x)
			ship._stop_offset = -60.0
			ship._sway_phase = TAU * i / 24.0
			ship.step(1.0 / 60.0, player.combat, front, true)
			battle._turret_timers[0] = 0.0
			battle._update_turrets(0.0)
			if projectiles.get_child_count() == 0:
				ship.free()
				continue
			var shell := projectiles.get_child(0) as Projectile
			for frame in range(170):
				ship.step(1.0 / 60.0, player.combat, front, true)
				shell._physics_process(1.0 / 60.0)
				if shell.is_queued_for_deletion():
					break
			if ship.combat.parts.hp(ShipParts.Part.HULL) < ship.combat.parts.max_hp(ShipParts.Part.HULL):
				hits[type] += 1
			shell.free()
			ship.free()
			for smoke in projectiles.get_children():
				smoke.free()
	var format := "Fortress hull hits %.1f px from the fort edge over 24 phases each: fast %d, normal %d"
	print(format % [distance, hits[0], hits[1]])
	_check(hits[1] >= 18 and hits[0] < hits[1],
		"Fast ships evade more real fortress shots at %.1f px" % distance)
	battle.free()


func _test_opening_wave() -> void:
	var battle = _battle()
	var enemies := battle.get_node("Enemies") as Node2D
	var spawner := battle.get_node("EnemySpawner") as EnemySpawner
	var conch := spawner.get_node("Conch") as AudioStreamPlayer
	var cue_count := [0]
	spawner.batch_announced.connect(func(_formation, _arrivals):
		cue_count[0] += 1
		_check(conch.playing and enemies.get_child_count() == 0, "The conch begins before any ship enters")
	)
	_check(battle.enemy_total == 8, "The easy opening level buys eight fast ships with its budget of 24")
	battle.set_boarding_active(true)
	battle._update_spawn(12.0)
	_check(enemies.get_child_count() == 0 and cue_count[0] == 0, "Boarding freezes the batch countdown")
	battle.set_boarding_active(false)
	paused = true
	battle._update_spawn(12.0)
	_check(cue_count[0] == 0, "SceneTree pause also freezes the batch countdown")
	paused = false
	var elapsed := 0.0
	while elapsed < 10.2 and cue_count[0] == 0:
		elapsed += 0.1
		battle._update_spawn(0.1)
	battle.set_boarding_active(true)
	battle._update_spawn(12.0)
	_check(conch.stream_paused and enemies.get_child_count() == 0,
		"Boarding also freezes a batch whose conch has already started")
	battle.set_boarding_active(false)
	while elapsed < 11.0 and enemies.get_child_count() == 0:
		elapsed += 0.1
		battle._update_spawn(0.1)
	_check(enemies.get_child_count() >= 1 and enemies.get_child_count() <= 5 and elapsed >= 6.0,
		"The first wave enters after the batch interval and contains one to five ships")
	_check(cue_count[0] == 1, "A multi-ship batch has just one spawn cue")
	for enemy: EnemyShip in enemies.get_children():
		_check(enemy.config.speed == 24.0 and enemy.config.attack_damage == 4.0,
			"The first level only deploys fast ships")
	battle.free()


func _test_boarding_contact() -> void:
	var battle = _battle()
	var player := battle.get_node("PlayerShip") as PlayerShip
	var enemies := battle.get_node("Enemies") as Node2D
	var contact: EnemyShip = battle.spawn_enemy(player.lane_index)
	contact.position.x = player.position.x
	var notifications: Array[EnemyShip] = []
	battle.boarding_contact_started.connect(func(ship): notifications.append(ship))
	battle._check_boarding(0.0)
	battle._update_spawn(12.0)
	_check(notifications == [contact] and enemies.get_child_count() == 1,
		"The live boarding fight freezes automatic spawning as soon as boarding is announced")
	contact.position.x += 300.0
	battle._check_boarding(0.0)
	battle.set_boarding_active(false)
	battle._update_spawn(12.0)
	_check(enemies.get_child_count() == 1, "Separation or external resume cannot unpause spawning during a real boarding fight")
	contact.combat.receive_hit(ShipParts.Part.HULL, ShipParts.Ammo.SOLID, 1000.0)
	await process_frame
	await process_frame
	battle._update_spawn(10.1)
	battle._update_spawn(0.66)
	_check(not battle._live_enemies().is_empty(), "The real fight ending resumes the same automatic spawn countdown")
	battle.free()


func _test_capacity() -> void:
	var level := EnemySpawner.LEVELS[2].duplicate(true) as EnemySpawnLevel
	level.formation_pool.assign([EnemySpawnLevel.Formation.BUTTERFLY])
	level.formation_chance = 1.0
	var spawner := _spawner(level, SEED)
	var signal_kinds: Array[int] = []
	spawner.batch_announced.connect(func(kind, _arrivals): signal_kinds.append(kind))
	var occupied := PackedInt32Array([2, 2, 2, 2, 2, 2, 2, 1, 0, 0])
	_check(spawner.advance(6.0, occupied, false).is_empty() and signal_kinds.is_empty(),
		"A full screen skips an entire batch without a conch")
	occupied[7] = 0
	spawner.advance(5.9, occupied, false)
	_check(signal_kinds.is_empty(), "Opening a slot does not replay the skipped batch")
	spawner.advance(0.11, occupied, false)
	var admitted := spawner.advance(0.66, occupied, false)
	_check(signal_kinds == [EnemySpawnLevel.Formation.NONE] and admitted.size() == 1,
		"Limited capacity downgrades the formation and keeps the total at 15")
	_check(admitted.size() == 1 and admitted[0].config.cost == 3 and admitted[0].lane >= 7,
		"The opening picks an inexpensive ship and avoids lanes with two ships")
	var full_lanes := spawner._select_batch(PackedInt32Array([2, 2, 2, 2, 2]))
	_check(full_lanes.is_empty() and full_lanes.is_typed(),
		"Locally full lanes return an empty typed batch even when the global cap has room")
	spawner.free()


func _test_formations() -> void:
	var butterfly := EnemySpawner.LEVELS[2].duplicate(true) as EnemySpawnLevel
	butterfly.formation_pool.assign([EnemySpawnLevel.Formation.BUTTERFLY])
	butterfly.formation_chance = 1.0
	var spawner := _spawner(butterfly, SEED)
	var empty := PackedInt32Array([0, 0, 0, 0, 0])
	spawner.advance(6.0, empty, false)
	var group := spawner.advance(0.66, empty, false)
	var lanes: Array[int] = []
	for arrival in group:
		if not lanes.has(arrival.lane):
			lanes.append(arrival.lane)
	_check(group.size() == 5 and lanes.size() == 5, "The butterfly enters together across five different lanes")
	spawner.free()

	var snake := _legacy_snake_level()
	snake.formation_chance = 1.0
	snake.max_alive = 5
	spawner = _spawner(snake, SEED)
	var announced: Array[EnemySpawner.Arrival] = []
	spawner.batch_announced.connect(func(_kind, arrivals): announced.assign(arrivals))
	var saw_snake := false
	for i in range(8):
		var occupied := PackedInt32Array([0, 0, 0, 0, 0])
		announced.clear()
		spawner.advance(6.0, occupied, false)
		if announced.is_empty() or not announced[0].leads_snake:
			spawner.advance(0.66, occupied, false)
			continue
		saw_snake = true
		var head := announced[0]
		var tail := announced[announced.size() - 1]
		_check(announced.size() >= 4 and announced.size() <= 5, "A snake announces four or five ships together")
		_check(head.config.cost == 5 and tail.config.cost == 5 and announced.slice(1, -1).all(
			func(arrival: EnemySpawner.Arrival): return arrival.config.cost == 3),
			"The long snake places the two required normal ships at the ends")
		var chain := true
		for index in range(1, announced.size()):
			chain = chain and announced[index].lane == head.lane and announced[index].predecessor == announced[index - 1]
		_check(chain, "All ships queue behind the preceding ship on the same lane")
		occupied[head.lane] = 1
		_check(spawner.advance(0.66, occupied, false).is_empty(), "A snake waits together if its lane fills after the cue")
		occupied[head.lane] = 0
		var other_lane := (head.lane + 1) % occupied.size()
		occupied[other_lane] = 2
		_check(spawner.advance(0.1, occupied, false).is_empty(), "A snake waits together if world capacity shrinks after the cue")
		occupied[other_lane] = 0
		var entering := spawner.advance(0.1, occupied, false)
		_check(entering == announced and occupied[head.lane] == announced.size(),
			"The full announced batch enters the same lane in a single tick when space returns")
		break
	_check(saw_snake, "The fixed seed exercises the long snake")
	spawner.free()


func _test_required_snake_ends() -> void:
	var level := _legacy_snake_level()
	level.formation_chance = 0.0
	var spawner := _spawner(level, SEED)
	var last_batch: Array[EnemySpawner.Arrival] = []
	for i in range(16):
		var occupied := PackedInt32Array([0, 0, 0, 0, 0])
		spawner.advance(6.0, occupied, false)
		last_batch = spawner.advance(0.66, occupied, false)
		if spawner.is_exhausted():
			break
	_check(last_batch.size() == 4 and last_batch[0].leads_snake
		and last_batch[0].config.enemy_type == EnemyShipConfig.Type.NORMAL
		and last_batch[3].config.enemy_type == EnemyShipConfig.Type.NORMAL
		and last_batch.all(func(arrival): return arrival.lane == last_batch[0].lane),
		"The required normal ships still lead and cap a full snake when every chance roll failed")
	spawner.free()


func _test_snake_limits() -> void:
	for limits: Vector2i in [Vector2i(0, 15), Vector2i(45, 3)]:
		var level := _legacy_snake_level()
		level.budget = limits.x
		level.max_alive = limits.y
		level.formation_chance = 1.0
		var spawner := _spawner(level, SEED)
		var entered := 0
		var only_plain := true
		for i in range(20):
			var occupied := PackedInt32Array([0, 0, 0, 0, 0])
			spawner.advance(6.0, occupied, false)
			var arrivals := spawner.advance(0.66, occupied, false)
			entered += arrivals.size()
			only_plain = only_plain and arrivals.size() <= limits.y and arrivals.all(func(arrival): return not arrival.leads_snake)
			if spawner.is_exhausted():
				break
		_check(spawner.is_exhausted() and entered == spawner.enemy_total and only_plain,
			"A level without room or ships for a full snake still dispatches its entire roster")
		spawner.free()


func _test_snake_spacing() -> void:
	var battle = _battle("res://Assets/Audio/SFX/enemy_spawn.ogg", 3, SEED, "normal")
	var spawner := battle.get_node("EnemySpawner") as EnemySpawner
	var lanes := battle.get_node("Lanes") as Lanes
	var important := battle.get_node("HUD/BattleNotices/Important") as Control
	var snake: Array[EnemySpawner.Arrival] = []
	spawner.batch_announced.connect(func(kind, arrivals):
		if kind == EnemySpawnLevel.Formation.SNAKE and snake.is_empty():
			snake.assign(arrivals)
	)
	var in_view := false
	var stays_in_line := true
	var showed_cue := false
	for tick in range(800):
		battle._physics_process(0.1)
		showed_cue = showed_cue or important.has_node("I1")
		if snake.is_empty() or not snake.all(func(arrival):
			return is_instance_valid(arrival.ship) and arrival.ship.combat.targetable):
			continue
		var head := snake[0].ship
		for index in range(1, snake.size()):
			var previous := snake[index - 1].ship
			var ship := snake[index].ship
			var gap := ship.global_position.x - previous.global_position.x
			stays_in_line = stays_in_line and ship.formation_predecessor == previous \
				and ship.lane_index == head.lane_index and gap >= 143.99
		var tail := snake[snake.size() - 1].ship
		if tail.global_position.x + tail.config.size.x * 0.5 <= lanes.sea_right:
			in_view = true
			break
	_check(snake.size() >= 4 and snake.size() <= 5 and in_view,
		"The third level brings all four or five ships in its opening snake on screen together")
	_check(in_view and stays_in_line, "The same-lane ships stay ordered and separated during the whole approach")
	_check(showed_cue, "The seeded snake announces its formation through the battle HUD")
	battle.free()


func _test_butterfly_notice() -> void:
	var level := EnemySpawner.LEVELS[3].duplicate(true) as EnemySpawnLevel
	level.formation_pool.assign([EnemySpawnLevel.Formation.BUTTERFLY])
	level.formation_chance = 1.0
	var battle = _battle("res://Assets/Audio/SFX/enemy_spawn.ogg", 4, SEED, "easy", level)
	var hud := battle.get_node("HUD") as BattleHUD
	var important := hud.get_node("BattleNotices/Important") as Control
	var spawner := battle.get_node("EnemySpawner") as EnemySpawner
	var saw := {"plain": false, "butterfly": false}
	var previous_notices := [important.get_child_count()]
	spawner.batch_announced.connect(func(kind, _arrivals):
		if kind == EnemySpawnLevel.Formation.NONE:
			saw.plain = important.get_child_count() == previous_notices[0]
		elif kind == EnemySpawnLevel.Formation.BUTTERFLY:
			saw.butterfly = important.has_node("I2")
	)
	var spaced_opening := false
	for i in range(240):
		previous_notices[0] = important.get_child_count()
		battle._update_spawn(0.1)
		if not spaced_opening and important.has_node("A1"):
			# Give the opening arrival and the later formation separate notice slots.
			spaced_opening = true
			await process_frame
			await process_frame
			hud.advance_battle_notices(1.6, battle.fortress_hp)
			await process_frame
			await process_frame
		if saw.butterfly and saw.plain:
			break
	_check(saw.plain, "Ordinary batches do not show a formation notice")
	_check(saw.butterfly, "The seeded butterfly announces its formation through the battle HUD")
	battle.morale_bias = -0.91
	battle._physics_process(0.01)
	_check(not important.has_node("I2") and not spawner.get_node("Conch").playing,
		"Global retreat dismisses the cancelled formation notice and stops its conch")
	battle.free()


func _test_victory_after_retreat() -> void:
	var battle = _battle("res://Assets/Audio/SFX/missing.ogg")
	var enemies := battle.get_node("Enemies") as Node2D
	var player := battle.get_node("PlayerShip") as PlayerShip
	var steps := 0
	var total: int = battle.enemy_total
	while battle.enemies_defeated < total - 1 and steps < 900:
		battle._update_spawn(0.1)
		for ship: EnemyShip in enemies.get_children():
			if battle.enemies_defeated < total - 1 and ship.combat.targetable:
				ship.combat.receive_hit(ShipParts.Part.HULL, ShipParts.Ammo.SOLID, 999.0)
		steps += 1
	battle._advance_morale(2.0)
	_check(battle.kills == total - 1 and is_equal_approx(battle.enemy_morale, 1.0 / total) and not battle.is_over,
		"The purchased total is the morale denominator and sinking all but one ship leaves battle active")
	var finished: Array[bool] = []
	battle.on_battle_finished.connect(func(won: bool, _breach: bool): finished.append(won))
	while battle.enemies_defeated < total and steps < 1200:
		battle._update_spawn(0.1)
		for ship: EnemyShip in enemies.get_children():
			if ship.combat.targetable:
				ship.position.x = 1345.0
				ship.set_morale(0.05, 0.1)
				ship.step(0.1, player.combat, 60.0, true)
		steps += 1
	await process_frame
	_check(finished == [true] and battle.kills == total - 1 and battle.enemies_defeated == total,
		"The final retreat resolves the level even with a missing conch asset")
	battle.free()


func _test_global_retreat_skips_pending_roster() -> void:
	var battle = _battle("res://Assets/Audio/SFX/enemy_spawn.ogg", 2)
	var announcements: Array[int] = []
	battle._spawner.batch_announced.connect(func(_formation, arrivals): announcements.append(arrivals.size()))
	battle._update_spawn(10.0)
	battle._update_spawn(0.66)
	battle._update_spawn(10.0)
	var enemies := battle.get_node("Enemies") as Node2D
	var entered := enemies.get_child_count()
	var total: int = battle.enemy_total
	_check(entered > 0 and announcements.size() == 2 and entered + announcements[1] < total,
		"The retreat fixture has live ships, an announced batch and a reserve roster")
	for index in range(entered):
		(enemies.get_child(index) as EnemyShip).position.x = 950.0 + 100.0 * index
	var finished: Array[bool] = []
	battle.on_battle_finished.connect(func(won: bool, _breach: bool): finished.append(won))

	battle.morale_bias = -0.89
	battle._physics_process(0.01)
	_check(battle.enemies_defeated == 0 and not battle._spawner.is_exhausted(),
		"Eleven percent morale keeps the announced and reserve ships on the roster")
	battle.morale_bias = -0.91
	battle._physics_process(0.01)
	_check(battle._spawner.is_exhausted() and battle.enemies_defeated == total - entered and battle.kills == 0,
		"Global retreat resolves the announced batch and reserve roster without crediting sinkings")
	battle._update_spawn(60.0)
	_check(enemies.get_child_count() == entered and announcements.size() == 2 and finished.is_empty(),
		"No further ships enter or announce while the live ships are withdrawing")
	for ship: EnemyShip in enemies.get_children():
		ship.position.x = maxf(ship.lanes.sea_right, root.get_visible_rect().end.x) + ship.config.size.x
	battle._physics_process(0.01)
	await process_frame
	_check(finished == [true] and battle.enemies_defeated == total and battle.kills == 0,
		"The last exit wins immediately and all ships are accounted for once")
	battle.free()


func _spawner(level: EnemySpawnLevel, fixed_seed: int) -> EnemySpawner:
	var spawner := EnemySpawner.new()
	root.add_child(spawner)
	spawner.begin(level, "easy", fixed_seed, Vector2(6, 6), "")
	return spawner


func _legacy_snake_level() -> EnemySpawnLevel:
	var level := EnemySpawnLevel.new()
	level.budget = 45
	level.allowed_types.assign([EnemyShipConfig.Type.FAST, EnemyShipConfig.Type.NORMAL])
	level.must_spawn[EnemyShipConfig.Type.NORMAL] = 2
	level.formation_pool.assign([EnemySpawnLevel.Formation.SNAKE])
	level.reserve_required_for_snake = true
	return level


func _battle(sound_path: String = "res://Assets/Audio/SFX/enemy_spawn.ogg", level_id: int = 1,
		fixed_seed: int = SEED, difficulty: String = "easy", level: EnemySpawnLevel = null):
	var battle = BATTLE.instantiate()
	battle.difficulty = difficulty
	battle.management_session = MANAGEMENT_SESSION.new(difficulty, level_id)
	battle.spawn_seed = fixed_seed
	battle.spawn_sound_path = sound_path
	battle.gate_launch_time = 0.0
	battle.show_opening_dialogue = false
	if level != null:
		var levels: Array[EnemySpawnLevel] = [level]
		battle.spawn_levels = levels
	root.add_child(battle)
	battle.set_physics_process(false)
	return battle


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)
