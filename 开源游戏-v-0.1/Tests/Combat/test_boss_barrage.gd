extends SceneTree

const BATTLE := preload("res://Scenes/battle.tscn")
const BOSS := "res://Data/Combat/enemy_boss.tres"
const FIREPOWER_2 := "res://Data/Combat/enemy_firepower_2.tres"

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
	_check(parts.max_hp(ShipParts.Part.SAIL) == 80.0 and parts.max_hp(second_sail) == 80.0
		and parts.max_hp(ShipParts.Part.CANNON) == 300.0
		and not boss.combat.hitbox(ShipParts.Part.SAIL).intersects(boss.combat.hitbox(second_sail)),
		"Two independent sails and the 300-HP gun deck have separate hitboxes")
	boss.step(0.01, player.combat, front, true)
	boss.step(3.48, player.combat, front, true)
	_check(not barrage.visible, "The first 3.5 seconds of charging have no red warning")
	boss.step(0.03, player.combat, front, true)
	_check(barrage.visible, "The red warning appears 2.5 seconds before firing")
	boss.combat.receive_hit(second_sail, ShipParts.Ammo.ANTI_SAIL, 100.0)
	_check(barrage.visible and parts.hp(ShipParts.Part.SAIL) == 80.0 and parts.hp(second_sail) == 0.0,
		"Destroying a sail leaves the other sail and the warning intact")
	boss.combat.receive_hit(ShipParts.Part.CANNON, ShipParts.Ammo.SOLID, 355.0)
	boss.step(3.0, player.combat, front, true)
	_check(not barrage.visible and battle.get_node("Projectiles").get_child_count() == 0,
		"Destroying the charged gun deck clears the warning and prevents every shot")
	parts.set_hp(ShipParts.Part.CANNON, 300.0)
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
	_check(parts.hp(ShipParts.Part.HULL) == 240.0 and parts.hp(ShipParts.Part.SAIL) == 74.0
		and parts.hp(ShipParts.Part.SECOND_SAIL) == 74.0,
		"Boarding applies the existing spill damage to both of the boss's sails")
	battle.free()


func _setup() -> Node2D:
	var battle := BATTLE.instantiate()
	battle.show_opening_dialogue = false
	battle.gate_launch_time = 0.0
	battle.spawn_seed = 20
	battle.spawn_interval_range = Vector2(9999, 9999)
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
