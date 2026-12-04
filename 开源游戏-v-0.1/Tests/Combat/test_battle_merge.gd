extends SceneTree

const ManagementSession := preload("res://Scripts/Management/management_session.gd")
const Ballistics := preload("res://Scripts/ballistics.gd")

var _checks := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _expect(ok: bool, title: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FAIL ", title)


func _run() -> void:
	await _test_fortress_integration()
	await _test_fortress_fire_and_ending()
	_test_nested_fort_hits()
	_test_next_battle_upgrades()
	var battle = load("res://Scenes/battle.tscn").instantiate()
	battle.show_opening_dialogue = false
	battle.spawn_interval_range = Vector2(9999.0, 9999.0)
	battle.gate_launch_time = 0.0
	root.add_child(battle)
	current_scene = battle
	battle.set_physics_process(false)
	var player: PlayerShip = battle.get_node("PlayerShip")
	var lanes: Lanes = battle.get_node("Lanes")
	var weapon = get_first_node_in_group("player_weapon")
	_expect(weapon != null, "The main battle uses the collaborator's weapon")
	_expect(weapon != null and weapon.ammo == [20, 30, 10], "The opening battle uses v2 ammunition stock")
	_expect(is_equal_approx(lanes.lane_height(), 115.2) and player.z_index == 19, "The ship uses the v2 sea layers")
	_expect(battle.get_node_or_null("Sea") == null and is_equal_approx(player.move_speed, 25.0), "V2 geometry and movement load at startup")
	var slots: Array = battle._turrets.map(func(turret): return turret.lane_index)
	_expect(slots == [0, 1, 3, 4], "Fort cannons protect four lanes and leave the water gate open")
	_expect(battle.get_node_or_null("WaterGateHint") == null, "M15 shows fire coverage from the cannons themselves")

	if weapon != null:
		weapon.set_process(false)
		var opening_ammo: Array[int] = weapon.ammo.duplicate()
		var pivot: Vector2 = weapon.get_node("Turret0").global_position
		_expect(player.combat.hitbox(ShipParts.Part.CANNON).has_point(pivot) and pivot.x > player.position.x,
			"The cannon pivot is within the shared hitbox at the bow")
		_expect(weapon.angle_min == 0.0 and weapon.angle_max == 180.0, "The guns can aim over the full upper half-circle")
		_expect(is_equal_approx(Ballistics.angle_to_point(Vector2.ZERO, Vector2.LEFT), 180.0),
			"A horizontal target astern keeps the gun at 180 degrees")
		var can_answer_enemy_range := true
		for speed: float in weapon.config.shell_speed:
			can_answer_enemy_range = can_answer_enemy_range and not Projectile.velocity_for_speed(
				pivot, pivot + Vector2(400.0, 0.0), speed, weapon.config.gravity).is_zero_approx()
		_expect(can_answer_enemy_range, "Each type of ammunition can reach an enemy at 400 px")
		player.try_change_lane(1)
		weapon.turret_angle = 0.0
		var original_angle: float = weapon.turret_angle
		weapon._update_aim(1.0)
		_expect(player.is_switching() and not weapon.can_fire() and weapon.turret_angle != original_angle,
			"Transition keeps aiming and prevents firing")
		Input.action_press("move_right")
		var locked_x := player.position.x
		for tick in range(10):
			await physics_frame
		_expect(is_equal_approx(player.position.x, locked_x), "No horizontal motion while switching")
		for tick in range(ceili(player.lane_switch_time * Engine.physics_ticks_per_second)):
			await physics_frame
			if not player.is_switching():
				break
		Input.action_release("move_right")
		_expect(player.z_index == 15 and weapon.can_fire() and player.position.x > locked_x,
			"On the tick a lane change ends, both movement and firing are already unlocked")

		weapon.turret_angle = 22.0
		weapon._update_turret_sprites()
		weapon._update_preview()
		var preview: Line2D = weapon.get_node("Preview")
		var prediction := preview.to_global(preview.points[-1])
		var muzzle: Vector2 = weapon.muzzle_global(0)
		_expect(preview.to_global(preview.points[0]).distance_to(muzzle) < 0.01 and preview.z_index == player.z_index,
			"The preview starts at the logical muzzle and stays beneath the lane water overlay")
		var start := player.position
		weapon.try_fire()
		var projectile: Projectile = battle.get_node("Projectiles").get_child(0)
		_expect(projectile.global_position.distance_to(muzzle) < 0.01 and absf(projectile.velocity.length() - weapon.config.shell_speed[0]) < 0.01,
			"The weapon enters the shared sweeper at the actual muzzle with the solid velocity")
		var sprite := projectile.get_node("Sprite2D") as Sprite2D
		_expect(sprite.texture.resource_path.ends_with("/Ammo/solid.png"), "A flying player shell uses the delivered solid ammo texture")
		_expect(weapon.ammo[0] == opening_ammo[0] - 1 and player.position.x < start.x and player.position.y > start.y and player.lane_index == 1,
			"The shot spends ammo and translates the player in its current lane")
		var offset_x := player.position.x
		var water_entries: Array[Vector2] = []
		lanes.water_impact.connect(func(lane: int, point: Vector2):
			if lane == 1:
				water_entries.append(point)
		)
		for tick in range(70):
			await physics_frame
		var splash_matched := water_entries.any(func(point: Vector2): return point.distance_to(prediction) < 1.0)
		_expect(splash_matched and not is_instance_valid(projectile), "Water catches the shell on the exact predicted lane line")
		_expect(player.position.y == start.y and player.position.x == offset_x, "Floating recovers while horizontal recoil persists")

		weapon.select_ammo(1)
		_expect(not weapon.can_fire() and weapon.switch_lock == 1.5, "Switching ammo locks both guns")
		weapon._update_reload(1.5)
		weapon.toggle_fire_mode()
		await create_timer(0.2).timeout
		_expect(battle.get_node("HUD/Mode/Selection").position.x == 0.0, "The HUD highlights the selected salvo mode")
		weapon.try_fire()
		var volley: Array[Projectile] = []
		for shot in battle.get_node("Projectiles").get_children():
			if shot is Projectile and not shot.is_queued_for_deletion():
				volley.append(shot)
		_expect(volley.size() == 2 and weapon.ammo[1] == opening_ammo[1] - 2 and weapon.ammo[0] == opening_ammo[0] - 1,
			"Dual-gun volley spends only the selected ammo, once per gun")
		_expect(volley.size() == 2 and volley.all(func(shot): return shot.ammo == ShipParts.Ammo.ANTI_SAIL and absf(shot.velocity.length() - 680.0) < 0.01),
			"Both volley shells use the configured anti-sail speed and type")

	var foe: EnemyShip = battle.spawn_enemy(0)
	foe.position.x = 800.0
	var stacked: EnemyShip = battle.spawn_enemy(0)
	stacked.position.x = 800.0
	var other: EnemyShip = battle.spawn_enemy(1)
	other.position.x = 800.0
	var hull := foe.combat.aim_point()
	var explosive: Projectile = battle.launch_projectile(Vector2(800.0, hull.y), Vector2.LEFT * 300.0, 0,
		ShipCombat.Team.ALLY, 8.0, ShipParts.Ammo.EXPLOSIVE)
	explosive._physics_process(0.04)
	_expect(explosive.is_queued_for_deletion() and foe.combat.parts.hp(ShipParts.Part.SAIL) < 30.0
		and other.combat.parts.hp(ShipParts.Part.SAIL) == 30.0,
		"An explosive hit damages nearby parts only in its own lane")
	_expect(foe.position.x > 800.0 and stacked.position.x < 800.0 and other.position.x == 800.0,
		"A centered blast pushes overlapping enemies apart and leaves the next lane alone")
	foe.combat.receive_hit(ShipParts.Part.SAIL, ShipParts.Ammo.ANTI_SAIL, 40.0)
	var sail_frame := foe.combat.visual_sprite().texture as AtlasTexture
	_expect(sail_frame != null and sail_frame.atlas == foe.config.sail_sheet and sail_frame.region.position.x == 128.0,
		"The E-01's new art shows its destroyed sail after the hit")

	var player_hull := player.combat.parts.hp(ShipParts.Part.HULL)
	player.combat.receive_hit(ShipParts.Part.HULL, ShipParts.Ammo.SOLID, 60.0)
	var damaged_hull := player.combat.parts.hp(ShipParts.Part.HULL)
	player._update_repair(1.0)
	_expect(player_hull - damaged_hull == 60.0 and player.combat.parts.hp(ShipParts.Part.HULL) > damaged_hull,
		"Hostile damage and player repairs use the same part HP")

	var notices: Array[String] = []
	battle.boarding_nearby.connect(func(enemy_name: String): notices.append(enemy_name))
	foe.position.x = player.position.x
	stacked.position.x = player.position.x
	_expect(player.try_change_lane(0), "The player may switch into two overlapping enemy ships")
	battle._check_boarding(0.0)
	_expect(notices.is_empty(), "Boarding waits until the lane change is complete")
	for tick in range(90):
		if not player.is_switching():
			break
		await physics_frame
	battle._check_boarding(0.0)
	battle._check_boarding(2.0)
	_expect(notices == ["普通船"], "Continuous contact with overlapping ships emits a single boarding notice")
	foe.position.x += 200.0
	battle._check_boarding(2.0)
	_expect(notices.size() == 1, "A second enemy cannot interrupt a boarding fight")
	stacked.position.x += 200.0
	foe.combat.receive_hit(ShipParts.Part.HULL, ShipParts.Ammo.SOLID, 1000.0)
	await process_frame
	await process_frame
	stacked.position.x = player.position.x
	battle._check_boarding(0.0)
	_expect(notices.size() == 2, "A new contact can notify after the first fight ends")
	battle.get_node("Boarding").call("cancel")

	battle.turret_lanes.assign([0, 1, 3, 4, 2, 2, 1, 3, 0])
	battle.build_turrets()
	slots = battle._turrets.map(func(turret): return turret.lane_index)
	_expect(slots == [0, 1, 3, 4, 2, 1, 3], "Upgrades permit one water-gate cannon and at most seven total")

	var first: EnemyShip = battle.spawn_enemy(4)
	first.position.x = 700.0
	var second: EnemyShip = battle.spawn_enemy(4)
	second.position.x = 844.0
	for ship in [first, second]:
		ship.combat.parts.set_hp(ShipParts.Part.HULL, 3.0)
	var sunk_events: Array[EnemyShip] = []
	var kills_before: int = battle.kills
	battle.enemy_sunk.connect(func(enemy: EnemyShip): sunk_events.append(enemy))
	var entry := Vector2(772.0, lanes.lane_bottom_y(4) - 2.0)
	var blast: Projectile = battle.launch_projectile(entry, Vector2.DOWN * 250.0, 4,
		ShipCombat.Team.ALLY, 8.0, ShipParts.Ammo.EXPLOSIVE)
	blast._physics_process(0.04)
	_expect(not first.combat.targetable and not second.combat.targetable and battle.kills == kills_before + 2 and sunk_events.size() == 2,
		"All sinks from the same blast are counted and emit events")
	await process_frame
	_expect(not battle.is_over, "A blast does not end the battle while more ships remain")

	print("Merged battle checks: %d/%d passed" % [_checks - _failed, _checks])
	quit(_failed)


func _test_fortress_integration() -> void:
	var battle = load("res://Scenes/battle.tscn").instantiate()
	battle.difficulty = "normal"
	battle.show_opening_dialogue = false
	battle.spawn_interval_range = Vector2(9999.0, 9999.0)
	root.add_child(battle)
	current_scene = battle
	var player: PlayerShip = battle.get_node("PlayerShip")
	var weapon = player.get_node("Combat/Weapon")
	var lanes: Lanes = battle.get_node("Lanes")
	var fortress: FortWall = battle.get_node_or_null("Fortress/FortVisual")
	var entrance: Vector2 = battle._gate_entrance()
	_expect(fortress != null and (fortress.texture as AtlasTexture).atlas.resource_path.ends_with("fort_coastal_intact.png"),
		"The normal battle scene uses the imported fortress art")
	_expect(fortress != null and is_equal_approx(fortress.scale.x, fortress.scale.y),
		"The wall has no nonuniform sprite transform")
	var left_wall: CollisionShape2D = battle.get_node("Walls/WallLeft/CollisionShape2D")
	var wall_width := (left_wall.shape as RectangleShape2D).size.x
	_expect(is_equal_approx(lanes.sea_left, 224.0)
		and is_equal_approx(left_wall.global_position.x + wall_width * 0.5, lanes.sea_left),
		"The navigation and physics boundaries align with the reference fort's 224 px outer edge")
	_expect(entrance.is_equal_approx(Vector2(154.0, 444.0)),
		"The shoreline route meets the original water arch at its reference position")
	_expect(battle._turrets.all(func(cannon): return cannon is Marker2D and cannon.get_child_count() == 0),
		"Fort cannon slots contain no separate artwork")
	var muzzles: Array = battle._turrets.map(func(cannon): return cannon.muzzle_position())
	_expect(muzzles == [Vector2(202, 172), Vector2(206, 276), Vector2(208, 540), Vector2(206, 660)],
		"The four muzzle markers match the annotated seaward bastion faces")
	_expect(player.position.x < entrance.x and is_equal_approx(player.position.y, entrance.y) and not weapon.can_fire(),
		"The first ship starts inside the water arch along its sill")
	if fortress == null:
		current_scene = null
		battle.free()
		return

	await create_timer(battle.gate_launch_time + 0.08).timeout
	_expect(player.position.x - player.combat.size.x * 0.5 > lanes.sea_left
		and is_equal_approx(player.position.y, lanes.lane_bottom_y(battle.water_gate_lane)),
		"The player clears the whole lower bastion before joining the central waterline")
	var gate_y := lanes.lane_center_y(battle.water_gate_lane)
	var gate_hits: Array[float] = []
	var shell: Projectile = battle.launch_projectile(Vector2(240.0, gate_y), Vector2(-200.0, 0.0),
		battle.water_gate_lane, ShipCombat.Team.ENEMY, 0.0, ShipParts.Ammo.SOLID, 0.0)
	shell.fortress_hit.connect(func(damage: float): gate_hits.append(damage))
	shell._physics_process(0.25)
	_expect(gate_hits.is_empty(), "An incoming shot can cross the recessed gate's outer water")
	shell._physics_process(0.25)
	_expect(gate_hits.size() == 1 and is_equal_approx(shell.global_position.x, 156.0 + shell._radius),
		"The shot strikes the visible gate face before reaching the wall interior")
	var tiers: Array[int] = []
	battle.on_fort_damaged_tier.connect(func(tier: int): tiers.append(tier))
	var start_light: int = battle.lamp_value
	battle._on_fortress_hit(80.0)
	_expect((fortress.texture as AtlasTexture).atlas.resource_path.ends_with("fort_coastal_damaged.png") and battle.lamp_value == start_light - 8,
		"The 60 percent tier updates art and light immediately")
	battle.fortress_hp += 5.0
	battle._on_fortress_hit(5.0)
	battle._on_fortress_hit(70.0)
	_expect(tiers == [1, 2] and (fortress.texture as AtlasTexture).atlas.resource_path.ends_with("fort_coastal_broken.png")
		and battle.lamp_value == start_light - 20, "The 25 percent tier charges once, even across a repeated crossing")

	var ammo: Array[int] = weapon.ammo.duplicate()
	weapon.try_fire()
	player.combat.receive_hit(ShipParts.Part.HULL, ShipParts.Ammo.SOLID, 100.0)
	_expect(not battle.is_over and not player.combat.targetable, "Sinking leaves the battle running")
	await create_timer(battle.player_respawn_delay + 0.05).timeout
	_expect(player.lane_index == battle.water_gate_lane and player.position.x < entrance.x and not weapon.can_fire(),
		"A sunk player respawns inside the gate and sails out before it can fire")
	await create_timer(battle.gate_launch_time).timeout
	_expect(player.combat.targetable and weapon.ammo[0] == ammo[0] - 1,
		"Leaving the gate restores the ship and preserves its spent ammunition")

	var farther: EnemyShip = battle.spawn_enemy(0)
	farther.position.x = 320.0
	var nearer: EnemyShip = battle.spawn_enemy(2)
	nearer.position.x = 345.0
	nearer.action = EnemyShip.Action.FLEE
	var finished: Array[bool] = []
	battle.on_battle_finished.connect(func(won: bool, _breach: bool): finished.append(won))
	battle.end_delay = 0.0
	battle._on_fortress_hit(100.0)
	_expect(battle.is_over and not weapon.can_fire() and (fortress.texture as AtlasTexture).atlas.resource_path.ends_with("fort_coastal_open.png"),
		"A breach immediately reveals the open gate and locks player controls")
	_expect(finished.is_empty() and tiers == [1, 2, 3], "Defeat is recorded after the entrance, with the breach tier charged once")
	battle._on_fortress_hit(100.0)
	await create_timer(battle.gate_breach_time * 0.6).timeout
	_expect(nearer.position.x < 345.0 and farther.position.x == 320.0,
		"The enemy closest to the water gate sails in, even if another enemy has a smaller X")
	await create_timer(battle.gate_breach_time + 0.2).timeout
	_expect(finished == [false] and current_scene == battle and battle.get_node("CampaignDialogue").visible,
		"Gate entry submits one defeat and opens the breach choices")
	var session: ManagementSession = battle.management_session
	var next := battle.find_child("ContinueAfterBreach", true, false) as Button
	var text := battle.find_child("DialogueText", true, false) as Label
	_expect(not next.disabled and text.text.contains("剩余失败次数：2") and session.get_ledger().is_empty(),
		"The breach panel shows the unspent reserve before settling the result")
	next.pressed.emit()
	var state := session.get_state()
	var delta: Dictionary = session.get_ledger()[0].battle_delta
	_expect(state.defeats_left == 1 and state.fort_hp == 0 and delta.ammo.round == -1 and session.is_resting(),
		"Militia advances to port with the actual fortress HP and stock, spending one reserve")
	if current_scene != null:
		current_scene.free()
		current_scene = null


func _test_fortress_fire_and_ending() -> void:
	var battle = load("res://Scenes/battle.tscn").instantiate()
	battle.show_opening_dialogue = false
	battle.difficulty = "hard"
	battle.gate_launch_time = 0.0
	battle.gate_breach_time = 0.1
	battle.spawn_interval_range = Vector2(9999.0, 9999.0)
	root.add_child(battle)
	current_scene = battle
	battle.set_physics_process(false)
	var player: PlayerShip = battle.get_node("PlayerShip")
	player._set_gate_lane(0)
	player.position.x = 350.0
	var nearer: EnemyShip = battle.spawn_enemy(0)
	nearer.position.x = 380.0
	var farther: EnemyShip = battle.spawn_enemy(0)
	farther.position.x = 450.0
	var gate_enemy: EnemyShip = battle.spawn_enemy(2)
	gate_enemy.position.x = 380.0
	battle._update_turrets(4.0)
	var projectiles := battle.get_node("Projectiles") as Node2D
	_expect(projectiles.get_child_count() == 1, "The installed cannon fires only into its own lane")
	if projectiles.get_child_count() == 1:
		var shell: Projectile = projectiles.get_child(0)
		_expect(shell.arc_gravity == 0.0 and shell.lane_index == 0, "The fortress fires a straight shell in its own lane")
		_expect(shell.global_position.is_equal_approx(battle._turrets[0].muzzle_position())
			and shell.z_index > battle.get_node("Fortress").z_index,
			"A fortress shell appears at its inset muzzle over the bastion")
		shell._physics_process(0.32)
		_expect(shell.z_index == shell.lanes.content_z(shell.lane_index),
			"The fortress shell returns to the lane draw order beyond the bastion")
		shell._physics_process(2.18)
		var hull := ShipParts.Part.HULL
		_expect(nearer.combat.parts.hp(hull) < nearer.combat.parts.max_hp(hull)
			and farther.combat.parts.hp(hull) == farther.combat.parts.max_hp(hull)
			and player.combat.parts.hp(hull) == 100.0 and gate_enemy.combat.parts.hp(hull) == gate_enemy.combat.parts.max_hp(hull),
			"Fortress fire hits the foremost enemy and passes through the allied ship")
	for lane in [1, 3, 4]:
		battle.spawn_enemy(lane, null, 520.0)
	for index in range(1, battle._turret_timers.size()):
		battle._turret_timers[index] = 0.0
	battle._update_turrets(0.0)
	var origins: Array[Vector2] = []
	for shell: Projectile in projectiles.get_children().filter(func(node): return node is Projectile):
		if not shell.is_queued_for_deletion():
			origins.append(shell.global_position)
	_expect(origins == [Vector2(206, 276), Vector2(208, 540), Vector2(206, 660)],
		"The remaining lanes also launch their shells directly from the marked stone faces")
	var ending := [0]
	battle.ending_reached.connect(func(): ending[0] += 1)
	battle._on_fortress_hit(400.0)
	await create_timer(0.45).timeout
	var abandon := battle.find_child("AbandonCampaign", true, false) as Button
	_expect(ending[0] == 0 and abandon.is_visible_in_tree(), "A fortress breach waits for the player's choice")
	abandon.pressed.emit()
	_expect(battle.defeats_left == 1 and ending[0] == 1 and current_scene == battle,
		"Abandoning emits the ending hook once without spending the remaining reserve")
	current_scene = null
	battle.free()


func _test_next_battle_upgrades() -> void:
	var session := ManagementSession.new("easy")
	var orders := [
		[["A1", 1], ["A2", 1]], [["A2", 2], ["A3", 1]],
		[["A3", 2], ["B1", 1]], [["C2", 1], ["C2", 2], ["C2", 3], ["C2", 4], ["C2", 5],
			["A3", 3], ["B2", 1], ["B2", 2], ["B3", 1]],
		[], [],
	]
	for order in orders:
		var start := session.retry_battle()
		_expect(session.enter_rest({
			"battle_id": start.battle_id, "won": true, "light": start.light,
			"defeats_left": start.defeats_left, "ammo": start.ammo, "ship_hp": start.ship_hp, "fort_hp": start.fort_hp,
		}), "The upgrade fixture accepts a real battle result")
		session.advance_stage()
		session.select("regular", "rest")
		for stage in 3:
			session.advance_stage()
		for item in order:
			_expect(session.has_method("purchase_upgrade") and session.call("purchase_upgrade", item[0], item[1]),
				"Rank %s/%d can be purchased in the current rest" % item)
		session.advance_stage()
		if session.start_battle().is_empty():
			_expect(false, "The next battle accepts an affordable upgrade order")
			return
		if start.battle_id == 1:
			var first_upgrade = _spawn_upgraded_battle(session)
			_expect(first_upgrade._turrets.map(func(cannon): return cannon.lane_index) == [0, 1, 3, 4, 0, 4],
				"First cannon rank adds a real mount in each outer lane")
			_expect(is_equal_approx(first_upgrade.turret_fire_interval, 3.0), "First cannon rank keeps the original cooldown")
			first_upgrade.free()
		elif start.battle_id == 2:
			var second_upgrade = _spawn_upgraded_battle(session)
			_expect(second_upgrade._turrets.map(func(cannon): return cannon.lane_index) == [0, 1, 3, 4, 0, 4, 2]
				and is_equal_approx(second_upgrade.turret_fire_interval, 2.55),
				"The second cannon rank adds the water-gate mount and stacks the fifteen percent cooldown cut")
			second_upgrade.free()

	var battle = _spawn_upgraded_battle(session)
	var player: PlayerShip = battle.get_node("PlayerShip")
	var slots: Array = battle._turrets.map(func(cannon): return cannon.lane_index)
	_expect(battle.fortress_hp_cap == 240.0 and slots == [0, 1, 3, 4, 0, 4, 2],
		"Two cannon ranks mount seven cannons including the water gate independent of fortress durability")
	_expect(is_equal_approx(battle.turret_fire_interval, 2.55) and is_equal_approx(battle.turret_damage, 7.2)
		and is_equal_approx(battle.turret_fire_range, 499.4),
		"A3 adds 20% damage and 10% range while only A2 shortens the cooldown")
	if slots.size() == 7:
		var muzzles: Array = battle._turrets.map(func(cannon): return cannon.muzzle_position())
		_expect(muzzles[0] != muzzles[4] and muzzles[3] != muzzles[5],
			"The outer-lane cannons fire from distinct mounts")
		var lanes := battle.get_node("Lanes") as Lanes
		for lane in [0, 1, 2, 3, 4]:
			battle.spawn_enemy(lane, null, lanes.sea_left + 490.0)
		battle._turret_timers.fill(0.0)
		battle._update_turrets(0.0)
		var shots := battle.get_node("Projectiles") as Node2D
		_expect(shots.get_child_count() == 5, "Only one cannon per occupied lane fires in the first volley, including the water gate")
		if shots.get_child_count() == 5:
			_expect(shots.get_child(0).global_position.is_equal_approx(muzzles[0])
				and shots.get_child(3).global_position.is_equal_approx(muzzles[3])
				and shots.get_child(4).global_position.is_equal_approx(muzzles[6]),
				"The first shots leave the original outer mounts and the new water-gate mount")
			battle._update_turrets(battle.turret_fire_interval - 0.01)
			_expect(shots.get_child_count() == 5, "Neither gun can fire during its lane's shared cooldown")
			battle._update_turrets(0.02)
			_expect(shots.get_child_count() == 10 and shots.get_child(5).global_position.is_equal_approx(muzzles[4])
				and shots.get_child(8).global_position.is_equal_approx(muzzles[5])
				and shots.get_child(9).global_position.is_equal_approx(muzzles[6]),
				"The next volley alternates the outer mounts while the water-gate cannon fires again")
		player.position.x = 800.0
		var boarder: EnemyShip = battle.spawn_enemy(player.lane_index, null, player.position.x)
		var boarding := battle.get_node("Boarding") as BoardingFight
		_expect(boarding.try_engage(boarder, 0.0, false) and boarding.entry_snapshot.player.power == 110.0,
			"Militia training upgrades the power used to start boarding")
		boarding.cancel()
	_expect(player.combat.parts.max_hp(ShipParts.Part.HULL) == 110.0
		and player.combat.parts.max_hp(ShipParts.Part.SAIL) == 70.0
		and player.combat.parts.max_hp(ShipParts.Part.CANNON) == 70.0
		and player.combat.parts.max_hp(ShipParts.Part.RUDDER) == 50.0
		and player.combat.parts.max_hp(ShipParts.Part.RAM) == 50.0,
		"A ship upgrade adds exactly ten durability to all five parts in actual combat")
	_expect(is_equal_approx(player.move_speed, 29.0) and player.try_change_lane(player.lane_index - 1)
		and is_equal_approx(player._switch_duration, 0.6), "Two mobility ranks independently increase speed and shorten lane change")
	battle._on_fortress_hit(20.0)
	player.combat.receive_hit(ShipParts.Part.HULL, ShipParts.Ammo.SOLID, 8.0)
	player.combat.parts.set_hp(ShipParts.Part.RUDDER, 32.0)
	player.combat.parts.set_hp(ShipParts.Part.RAM, 37.0)
	var result: Dictionary = battle._build_result(true)
	_expect(result.ship_hp.hull == 102 and result.fort_hp >= 221 and result.fort_hp <= 224
		and result.ship_hp.get("rudder") == 32 and result.ship_hp.get("ram") == 37,
		"Returning a battle result preserves the units used for upgraded durability")
	var ending := [0]
	battle.ending_reached.connect(func(): ending[0] += 1)
	battle._finish(true)
	_expect(ending[0] == 1 and not session.is_resting() and session.retry_battle().is_empty(),
		"The seventh actual battle signals the ending and never opens a seventh rest")
	battle.free()


func _spawn_upgraded_battle(session: ManagementSession) -> Node:
	var battle = load("res://Scenes/battle.tscn").instantiate()
	battle.show_opening_dialogue = false
	battle.management_session = session
	battle.gate_launch_time = 0.0
	root.add_child(battle)
	return battle


func _test_nested_fort_hits() -> void:
	var battle = load("res://Scenes/battle.tscn").instantiate()
	battle.difficulty = "normal"
	battle.show_opening_dialogue = false
	battle.gate_launch_time = 0.0
	root.add_child(battle)
	var finish_count := [0]
	battle.on_battle_finished.connect(func(_won: bool, _breach: bool): finish_count[0] += 1)
	battle.on_fort_damaged_tier.connect(func(tier: int):
		if tier == 1:
			battle._on_fortress_hit(45.0)
	)
	battle._on_fortress_hit(155.0)
	_expect(finish_count[0] == 1 and battle.lamp_value == 15,
		"Synchronous damage from a tier listener cannot duplicate the loss or omit a light penalty")
	battle.free()
