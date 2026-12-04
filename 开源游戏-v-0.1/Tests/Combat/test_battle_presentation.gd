extends SceneTree

const BATTLE := preload("res://Scenes/battle.tscn")
const FAST := preload("res://Data/Combat/enemy_fast.tres")
const HEAVY := preload("res://Data/Combat/enemy_heavy.tres")
const BOSS := preload("res://Data/Combat/enemy_boss.tres")
const ManagementSession := preload("res://Scripts/Management/management_session.gd")

var _checks := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var battle = BATTLE.instantiate()
	battle.show_opening_dialogue = false
	battle.gate_launch_time = 0.0
	battle.spawn_interval_range = Vector2(9999.0, 9999.0)
	root.add_child(battle)
	battle.set_physics_process(false)
	var sea = battle.get_node_or_null("Lanes/SeaSurface")
	var tower = battle.get_node_or_null("Fortress/Watchtower")
	_check(sea != null, "M9 is installed in the normal battle scene")
	_check(tower != null, "M11 is installed under the fortress")
	if sea != null:
		await _test_water(battle, sea)
		await _test_player_rig(battle, sea)
	if tower != null:
		await _test_watchtower(battle, tower)
	battle.free()
	_test_upgraded_watchtower()
	await _test_part_break_replay()
	await _test_last_ship_replay_queue()
	_test_weather_profiles()
	_test_ship_wake_and_wreck()
	await _test_boss_arrival_replay()
	await _test_resized_battle_view()
	print("Battle presentation checks: %d/%d passed" % [_checks - _failed, _checks])
	quit(0 if _failed == 0 else 1)



func _test_resized_battle_view() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	root.add_child(viewport)
	var battle = BATTLE.instantiate()
	battle.show_opening_dialogue = false
	battle.gate_launch_time = 0.0
	viewport.add_child(battle)
	battle.set_physics_process(false)
	var lanes := battle.get_node("Lanes") as Lanes
	var sea := lanes.sea
	var band := sea.get_node("WaterLayers/WaterBand%d" % lanes.lane_count) as Polygon2D
	var fortress := battle.get_node("Fortress") as Fortress
	var original_gate := fortress.gate_entrance()
	var original_fort := fortress.art_bounds()
	var original_lane := lanes.lane_bottom_y(lanes.lane_count - 1)
	var hint := battle.get_node("HUD/Hint") as Label
	sea.waves_enabled = false
	await process_frame
	for height in [800, 960, 720]:
		viewport.size = Vector2i(1280, height)
		await process_frame
		await process_frame
		var drawn_bottom := 0.0
		for point in band.polygon:
			drawn_bottom = maxf(drawn_bottom, point.y)
		_check(is_equal_approx(drawn_bottom, float(height)) and hint.get_global_rect().end.y <= drawn_bottom,
			"Textured water extends below the bottom HUD at viewport height %d" % height)
	_check(is_equal_approx(original_lane, lanes.lane_bottom_y(lanes.lane_count - 1))
		and fortress.gate_entrance() == original_gate and fortress.art_bounds() == original_fort,
		"Resizing the presentation preserves the lane and fortress coordinates")
	viewport.free()


func _test_boss_arrival_replay() -> void:
	var battle = BATTLE.instantiate()
	battle.show_opening_dialogue = false
	battle.management_session = ManagementSession.new("normal", 7)
	battle.gate_launch_time = 0.0
	battle.spawn_interval_range = Vector2(9999.0, 9999.0)
	root.add_child(battle)
	battle.set_physics_process(false)
	var panel := battle.get_node("PartBreakReplay") as Control
	var caption := panel.get_node("Caption") as Label
	var player := battle.get_node("PlayerShip") as PlayerShip
	battle.spawn_enemy(2, BOSS, 1120.0)
	battle._process(0.0)
	await create_timer(1.6, true, false, true).timeout
	_check(panel.visible and caption.text == "贼首" and panel.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"The boss arrival holds its named, nonblocking close-up")
	_check(root.get_camera_2d() == null and not player.controls_locked and is_equal_approx(Engine.time_scale, 1.0),
		"The boss close-up keeps controls, camera and normal battle speed available after the entry beat")
	await create_timer(0.95, true, false, true).timeout
	_check(not panel.visible, "The boss close-up dismisses itself after the replay")
	battle.free()


func _test_ship_wake_and_wreck() -> void:
	var battle = BATTLE.instantiate()
	battle.show_opening_dialogue = false
	battle.gate_launch_time = 0.0
	battle.spawn_levels.assign([EnemySpawner.LEVELS[6]])
	root.add_child(battle)
	var lanes := battle.get_node("Lanes") as Lanes
	var player := battle.get_node("PlayerShip") as PlayerShip
	var art := player.combat.visual_sprite()
	var hull := player.combat.hitbox(ShipParts.Part.HULL)
	player.velocity.x = 20.0
	player._process(0.2)
	var wake := art.get_node_or_null("Wake") as Node2D
	var trail := wake.get_node_or_null("SternTrail") as AnimatedSprite2D if wake != null else null
	_check(trail != null and trail.visible and trail.is_playing(), "A moving player ship plays the existing stern trail")
	_check(art.material == null, "The player ship uses crisp sprite frames without whole-ship shader distortion")
	var frame0 := art.texture as AtlasTexture
	var move_y_before := frame0.region.position.y if frame0 != null else -1.0
	player._process(0.25)
	var frame1 := art.texture as AtlasTexture
	_check(frame1 != null and frame1.region.position.y != move_y_before,
		"The player sail and flags advance through pixel-art frames while moving")
	player.velocity = Vector2.ZERO
	var idle_y_before := frame1.region.position.y if frame1 != null else -1.0
	player._process(0.45)
	var frame2 := art.texture as AtlasTexture
	_check(frame2 != null and frame2.region.position.y != idle_y_before,
		"The player sail and flags continue animating gently while stopped")
	player.combat.parts.set_hp(ShipParts.Part.SAIL, 39.0)
	var torn := art.texture as AtlasTexture
	player.combat.parts.set_hp(ShipParts.Part.SAIL, 0.0)
	var torn_down := art.texture as AtlasTexture
	_check(torn.region.position.x == 64.0 and torn_down.region.position.x == 128.0
		and player.combat.hitbox(ShipParts.Part.HULL) == hull, "Motion preserves both damaged frames and the combat boxes")
	var enemy: EnemyShip = battle.spawn_enemy(0, FAST, 870.0)
	var enemy_wake := enemy.combat.visual_sprite().get_node("Wake") as Node2D
	enemy.combat.visual_sprite().get_node("EnemyShipArt")._process(0.2)
	_check(wake != null and wake.material != null and wake.material == enemy_wake.material
		and float((enemy_wake.material as ShaderMaterial).get_shader_parameter(&"weather_adjust").y) < 1.0,
		"Both ship wakes use the same darkened storm sea palette")
	battle.weather_visuals_enabled = false
	player.velocity = Vector2.ZERO
	player._process(0.2)
	_check(trail != null and not trail.visible and wake.material == null, "Stopping fades the trail and neutral weather clears its tint")
	enemy.combat.apply_raw_damage(ShipParts.Part.HULL, enemy.combat.parts.max_hp(ShipParts.Part.HULL))
	var wreck := lanes.get_node_or_null("WreckDebris") as Node2D
	_check(wreck != null and lanes.has_space(0, 870.0, enemy.combat.navigation_width, EnemyShip.MIN_FRIENDLY_GAP),
		"The hull sinks into floating debris without reserving space in the lane")
	if wreck != null:
		_check(wreck.PIECE_TEXTURES.size() == 3 and wreck.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST,
			"Floating wreck debris renders with all three crisp pixel-art wreckage textures")
		wreck.call("_process", 1.4)
		_check(wreck.modulate.a < 1.0 and not wreck.is_queued_for_deletion(), "Debris sinks and fades while still afloat")
		wreck.call("_process", 1.1)
		_check(wreck.is_queued_for_deletion(), "Debris is released after two and a half seconds")
	var surf := battle.get_node_or_null("Fortress/FortSurf") as Node2D
	_check(surf != null and surf.CRASH_SHEET != null and surf._cycles.size() == lanes.lane_count,
		"Fortress includes M2/M3 shoreline surf and wave-crash animation synchronized across all lanes")
	if surf != null:
		surf._process(0.5)
		_check(surf.material == lanes.water_effect_material,
			"Fortress shoreline surf adopts the active weather water grading")
		var sub_ok: bool = surf._submerged_bands.size() == lanes.lane_count
		for lane_i in range(surf._submerged_bands.size()):
			var band: Node2D = surf._submerged_bands[lane_i]
			if band == null or band.z_index >= lanes.content_z(lane_i) or band.material != lanes.water_effect_material:
				sub_ok = false
		_check(sub_ok, "Fortress submerged seabed foundations render per-lane below ships with synced water grading")
	var fort_node: Fortress = battle.get_node("Fortress")
	var gate_node := battle.get_node_or_null("Fortress/FortGate") as Node2D
	_check(gate_node != null and gate_node.z_index == lanes.content_z(battle.water_gate_lane) - 1,
		"Fortress animated water-gate back layer sits strictly behind the passing player ship")
	fort_node.set_gate_open(1.0)
	_check(is_equal_approx(fort_node.gate_open_amount, 1.0) and gate_node != null and gate_node.visible,
		"Opening the water gate activates the cutout and reveals the raised gate & inner canal")
	fort_node.set_gate_open(0.0)
	_check(is_equal_approx(fort_node.gate_open_amount, 0.0) and gate_node != null and not gate_node.visible,
		"Closing the water gate hides the back pass-through layer cleanly")
	battle.free()


func _test_upgraded_watchtower() -> void:
	var session := ManagementSession.new("easy")
	var orders := [
		[["A4", 1], ["A5", 1]], [["A4", 2]],
		[["A5", 2], ["C2", 1], ["C2", 2]], [["A4", 3], ["A5", 3]],
	]
	for order in orders:
		var start := session.retry_battle()
		session.enter_rest({
			"battle_id": start.battle_id, "won": true, "light": start.light,
			"defeats_left": start.defeats_left, "ammo": start.ammo,
			"ship_hp": start.ship_hp, "fort_hp": start.fort_hp,
		})
		session.advance_stage()
		session.select("regular", "rest")
		for stage in 3:
			session.advance_stage()
		for item in order:
			_check(session.has_method("purchase_upgrade") and session.call("purchase_upgrade", item[0], item[1]),
				"Watchtower ranks purchase in order")
		session.advance_stage()
		session.start_battle()

	var battle = BATTLE.instantiate()
	battle.show_opening_dialogue = false
	battle.management_session = session
	battle.gate_launch_time = 0.0
	root.add_child(battle)
	var tower := battle.get_node("Fortress/Watchtower") as Watchtower
	var ships: Array[EnemyShip] = []
	for lane in range(5):
		ships.append(battle.spawn_enemy(lane, FAST, 425.0 + lane * 150.0))
	tower.refresh_target()
	_check(ships.slice(0, 4).all(func(ship): return ship.combat.hit_damage_multiplier == 2.0)
		and ships[4].combat.hit_damage_multiplier == 1.0, "Four distinct locks each double damage to the target ship")
	tower.set_frozen(true)
	ships[0].combat.parts.set_hp(ShipParts.Part.HULL, 2.0)
	_check(ships[0].combat.hit_damage_multiplier == 2.0 and ships[4].combat.hit_damage_multiplier == 1.0,
		"All marks hold during boarding")
	tower.set_frozen(false)
	_check(ships[0].combat.hit_damage_multiplier == 1.0
		and ships.slice(1).all(func(ship): return ship.combat.hit_damage_multiplier == 2.0),
		"Breaking a marked part frees that slot and preserves the other locks")
	tower.free()
	_check(ships.all(func(ship): return ship.combat.hit_damage_multiplier == 1.0),
		"Removing the tower releases every damage multiplier")
	battle.free()


func _test_part_break_replay() -> void:
	var battle = BATTLE.instantiate()
	battle.show_opening_dialogue = false
	battle.gate_launch_time = 0.0
	root.add_child(battle)
	battle.set_physics_process(false)
	var panel := battle.get_node_or_null("PartBreakReplay") as Control
	_check(panel != null and not panel.visible, "The battle scene starts with its replay panel closed")
	if panel == null:
		battle.free()
		return
	var caption := panel.get_node("Caption") as Label
	var ship: EnemyShip = battle.spawn_enemy(2, FAST, 800.0)
	_hit_for_replay(battle, ship, ShipParts.Part.SAIL, false)
	_check(ship.combat.parts.condition(ShipParts.Part.SAIL) == ShipParts.Condition.DESTROYED
		and not panel.visible, "Fort cannon damage can destroy a sail without starting replay")
	battle._on_boarding_active_changed(true)
	_hit_for_replay(battle, ship, ShipParts.Part.CANNON, true)
	_check(not panel.visible, "Boarding suppresses a player projectile replay even when the part is destroyed")
	battle._on_boarding_active_changed(false)
	_hit_for_replay(battle, ship, ShipParts.Part.SAIL, true)
	_check(panel.visible and panel.mouse_filter == Control.MOUSE_FILTER_IGNORE
		and not paused and Engine.time_scale < 1.0,
		"Player damage opens a nonblocking replay and briefly slows the battle")
	_hit_for_replay(battle, ship, ShipParts.Part.SAIL, true)
	_hit_for_replay(battle, ship, ShipParts.Part.CANNON, true)
	var speed_deadline := Time.get_ticks_msec() + 500
	while not is_equal_approx(Engine.time_scale, 1.0) and Time.get_ticks_msec() < speed_deadline:
		await process_frame
	_check(is_equal_approx(Engine.time_scale, 1.0), "Repeated hits cannot leave battle speed reduced")
	await create_timer(1.4, false).timeout
	_check(panel.visible and caption.text == "帆：被破坏！", "The first replay freezes on the destroyed sail")
	_check(panel.get_global_rect().position.y >= 88.0 and panel.z_index < battle.get_node("Crosshair").z_index,
		"The replay leaves the level display above it and the reticle in front")
	await create_timer(2.05, false).timeout
	_check(panel.visible and caption.text == "火器与弓手：被破坏！", "The second part follows in order without repeating the sail")
	await create_timer(1.0, false).timeout
	_check(not panel.visible, "The panel slides out after the queue drains")
	battle.free()


func _hit_for_replay(battle: Node, ship: EnemyShip, part: ShipParts.Part, player_shot: bool) -> void:
	var parts := ship.combat.parts
	parts.set_hp(part, parts.max_hp(part) * 0.12)
	var point := ship.combat.hitbox(part).get_center()
	var shell: Projectile
	if player_shot:
		battle._on_player_shot(point, Vector2.RIGHT, ship.lane_index, ShipParts.Ammo.SOLID)
		shell = battle.get_node("Projectiles").get_child(-1) as Projectile
	else:
		shell = battle.launch_projectile(point, Vector2.RIGHT, ship.lane_index,
			ShipCombat.Team.ALLY, 80.0, ShipParts.Ammo.SOLID, 0.0)
	shell._resolve_hits(point, point)
	shell.queue_free()


func _test_last_ship_replay_queue() -> void:
	var level := EnemySpawnLevel.new()
	level.budget = 0
	level.must_spawn[EnemyShipConfig.Type.FAST] = 1
	var battle := BATTLE.instantiate()
	battle.show_opening_dialogue = false
	battle.spawn_levels.assign([level])
	battle.gate_launch_time = 0.0
	battle.end_delay = 0.2
	root.add_child(battle)
	current_scene = battle
	battle.set_physics_process(false)
	battle._update_spawn(10.0)
	battle._update_spawn(0.7)
	var enemy := battle.get_node("Enemies").get_child(0) as EnemyShip
	enemy.position.x = 800.0
	var results: Array[bool] = []
	battle.on_battle_finished.connect(func(won: bool, _breach: bool): results.append(won))
	var caption := battle.get_node("PartBreakReplay/Caption") as Label
	_hit_for_replay(battle, enemy, ShipParts.Part.SAIL, true)
	_hit_for_replay(battle, enemy, ShipParts.Part.HULL, true)
	await process_frame
	_check(results == [true], "The last sinking settles victory before replay playback finishes")
	var captions: Array[String] = []
	var deadline := Time.get_ticks_msec() + 6500
	while is_instance_valid(battle) and battle.active_management_view() == null and Time.get_ticks_msec() < deadline:
		if is_instance_valid(caption) and not caption.text.is_empty() and not captions.has(caption.text):
			captions.append(caption.text)
		await process_frame
	var overlay: Control = battle.active_management_view() if is_instance_valid(battle) else null
	_check(captions == ["帆：被破坏！", "舰体：被破坏！"] and is_instance_valid(battle)
		and overlay != null and overlay.scene_file_path == "res://Scenes/Management/management.tscn",
		"Both final-ship clips play in order before the management overlay slides in over battle")
	if is_instance_valid(current_scene):
		current_scene.queue_free()
	await process_frame


func _test_weather_profiles() -> void:
	for level_id in range(1, 8):
		var battle = BATTLE.instantiate()
		battle.show_opening_dialogue = false
		battle.management_session = ManagementSession.new("easy", level_id)
		root.add_child(battle)
		var sky := battle.get_node("DaySky") as TextureRect
		var clouds := battle.get_node_or_null("Weather/Clouds") as ColorRect
		var fort := battle.get_node("Fortress/FortVisual") as Node2D
		var rain := battle.get_node("Rain") as CanvasLayer
		var matchup := sky.visible and clouds != null and clouds.visible and rain.visible == (level_id == 7)
		_check(matchup and (fort.self_modulate == Color.WHITE) == (level_id <= 3),
			"Level %d applies its sky, clouds, fortress tint and rain through the battle entry" % level_id)
		if level_id == 7 and matchup:
			var lanes := battle.get_node("Lanes") as Lanes
			var old_waterline := lanes.lane_bottom_y(0)
			battle.weather_visuals_enabled = false
			_check(not clouds.visible and fort.self_modulate == Color.WHITE and rain.visible
				and is_equal_approx(old_waterline, lanes.lane_bottom_y(0)),
				"The weather visual switch clears cloud and tint without moving the lanes or hiding rain")
		battle.free()


func _test_player_rig(battle: Node, sea: SeaSurface) -> void:
	var player := battle.get_node("PlayerShip") as PlayerShip
	var art := player.combat.visual_sprite()
	var hull := ShipParts.Part.HULL
	var sail := ShipParts.Part.SAIL
	var full_hp := player.combat.parts.max_hp(sail)
	var intact := art.texture
	var bounds := player.combat.hitbox(hull)
	player.combat.parts.set_hp(sail, full_hp * 0.4)
	var torn := art.texture
	player.combat.parts.set_hp(sail, 0.0)
	var ruined := art.texture
	sea._process(0.0)
	var mirror: Sprite2D = sea._sources[art.get_instance_id()].mirror
	_check(intact != torn and torn != ruined and mirror != null and mirror.texture == ruined,
		"Torn and destroyed sails change the hull sprite and its reflection together")
	player.combat.parts.set_hp(sail, full_hp)
	_check(art.texture == intact and player.combat.hitbox(hull) == bounds,
		"Repair restores the sail without moving the hull hitbox")

	var oars := art.get_node_or_null("Oars")
	_check(oars != null and oars.get_child_count() == 7, "The player ship carries seven visible rowing oars")
	if oars == null or oars.get_child_count() < 2:
		return
	var first := oars.get_child(0) as Sprite2D
	var last := oars.get_child(-1) as Sprite2D
	var rest := first.transform
	Input.action_press(&"move_right")
	await create_timer(0.28, false).timeout
	Input.action_release(&"move_right")
	_check(first.transform != rest and not is_equal_approx(first.rotation, last.rotation),
		"Moving the ship sweeps the oars with a slight phase offset")
	await create_timer(0.23, false).timeout
	_check(first.transform.is_equal_approx(rest), "The oars ease back to rest after the ship stops")
	_check(player.try_change_lane(player.lane_index - 1), "The player can row across lanes")
	await create_timer(0.18, false).timeout
	_check(first.transform != rest and player.is_switching(), "Oars keep rowing during lateral passage between lanes")
	await player.lane_change_finished
	await create_timer(0.23, false).timeout
	_check(first.transform.is_equal_approx(rest), "The oars settle after a completed lane change")


func _test_water(battle: Node, sea: Node) -> void:
	var player := battle.get_node("PlayerShip") as PlayerShip
	var lanes := battle.get_node("Lanes") as Lanes
	var weapon := player.get_node("Combat/Weapon") as PlayerWeapon
	weapon.set_process(false)
	var muzzle := weapon.muzzle_global()
	var bounds := player.combat.hitbox(ShipParts.Part.HULL)
	var position_before := player.global_position
	var far: float = sea.surface_y(0, 600.0)
	var near: float = sea.surface_y(4, 600.0)
	sea._process(0.3)
	_check(not is_equal_approx(sea.surface_y(0, 600.0) - far, sea.surface_y(4, 600.0) - near),
		"Lane wave motion differs with depth and phase")
	_check(player.global_position == position_before and player.combat.hitbox(ShipParts.Part.HULL) == bounds
		and weapon.muzzle_global() == muzzle, "M9 leaves the logical anchor, hitbox and firing origin fixed")
	var lane := player.lane_index
	var base := lanes.lane_bottom_y(lane)
	var before_pressure: float = sea.surface_y(lane, 600.0)
	player.position.x = 600.0
	sea._process(0.0)
	var under_ship: float = sea.surface_y(lane, 600.0)
	_check(absf(under_ship - base) < absf(before_pressure - base),
		"The hull locally reduces the swell on its active lane")
	player.global_position = position_before
	sea._process(0.0)
	var weather := EnemySpawner.LEVELS[6]
	sea.set_weather(weather.wave_amplitude_scale(), weather.wave_speed_scale())
	sea._process(0.0)
	_check(is_equal_approx(1.8 * absf(before_pressure - base), absf(sea.surface_y(lane, 600.0) - base)),
		"Level five's storm height scale increases the wave")
	var old_clock: float = sea._clock
	sea._process(0.25)
	_check(is_equal_approx(sea._clock - old_clock, 0.25 * weather.wave_speed_scale()),
		"Level five also advances the wave faster")
	sea.set_weather(1.0, 1.0)
	for index in range(36):
		lanes.splash_at(lane, 600.0)
	sea._process(0.1)
	_check(absf(sea.surface_y(lane, 600.0) - base) < 12.0, "Repeated impacts clamp wave disturbance")
	var snapshot: float = sea.surface_y(player.lane_index, 375.0)
	paused = true
	await create_timer(0.1, true, false, true).timeout
	_check(sea.surface_y(player.lane_index, 375.0) == snapshot, "A tree pause freezes the water")
	paused = false
	sea.waves_enabled = false
	sea._process(0.1)
	_check(is_equal_approx(sea.surface_y(player.lane_index, 375.0), lanes.lane_bottom_y(player.lane_index)),
		"The wave comparison switch leaves a flat water surface")
	sea.waves_enabled = true
	_test_reflections(battle, sea, lane, base)
	_test_lane_change_reflection(player, lanes, sea)
	_test_wave_detail(sea, lanes)
	_test_spray_pool(sea, lane, base)


func _test_reflections(battle: Node, sea: Node, lane: int, water_y: float) -> void:
	var ball: Projectile = battle.launch_projectile(Vector2(660.0, water_y - 14.0), Vector2.RIGHT, lane,
		ShipCombat.Team.ALLY, 1.0, ShipParts.Ammo.SOLID, 0.0)
	var arrow: Projectile = battle.launch_projectile(Vector2(690.0, water_y - 14.0), Vector2.LEFT, lane,
		ShipCombat.Team.ENEMY, 1.0, ShipParts.Ammo.SOLID, 0.0, Projectile.Visual.ARROW)
	var shot_id := ball.get_node("Sprite2D").get_instance_id()
	var arrow_id := arrow.get_node("Sprite2D").get_instance_id()
	sea._process(0.0)
	var mirror: Sprite2D = sea._sources[shot_id].mirror
	_check(mirror.visible and mirror.z_index == ball.z_index + 2 and not sea._sources.has(arrow_id),
		"Cannonballs are reflected above the cover and arrows are excluded")
	sea.reflections_enabled = false
	sea._process(0.0)
	_check(not mirror.visible, "One switch hides the current reflections")
	ball.free()
	arrow.free()
	_check(not sea._sources.has(shot_id), "Spent shots release their reflection registration")
	sea.reflections_enabled = true


func _test_lane_change_reflection(player: PlayerShip, lanes: Lanes, sea: SeaSurface) -> void:
	var position_before := player.position
	player.position.x = 500.0
	sea._process(0.0)
	var art := player.combat.visual_sprite()
	var mirror: Sprite2D = sea._sources[art.get_instance_id()].mirror
	var starting_lane := player.lane_index
	for destination in [starting_lane - 1, starting_lane]:
		var source_lane := player.lane_index
		_check(player.try_change_lane(destination), "The player begins a real lane change")
		var continuous := true
		var aligned := true
		for frame in range(41):
			if frame > 0:
				player._physics_process(player.lane_switch_time / 40.0)
			sea._process(0.0)
			var mix_amount := clampf(inverse_lerp(lanes.lane_bottom_y(source_lane),
				lanes.lane_bottom_y(destination), player.position.y), 0.0, 1.0)
			var art_origin := sea.to_local(art.global_position)
			var expected_plane := lerpf(sea.surface_y(source_lane, art_origin.x),
				sea.surface_y(destination, art_origin.x), mix_amount)
			continuous = continuous and mirror.visible
			aligned = aligned and absf(0.5 * (mirror.position.y + art_origin.y) - expected_plane) < 0.01
		_check(continuous and aligned, "The mirror stays visible at the interpolated surface on every switch frame")
	player.position = position_before


func _test_wave_detail(sea: SeaSurface, lanes: Lanes) -> void:
	var horizon := sea.get_node("WaterLayers/WaterBand0") as Polygon2D
	var near_water := sea.get_node("WaterLayers/WaterBand4") as Polygon2D
	_check(is_zero_approx(horizon.polygon[0].x) and is_equal_approx(lanes.sea_left, 224.0),
		"Water fills the silhouette and the navigable lanes start clear of the fortress")
	var material := horizon.material as ShaderMaterial
	_check(material != null and near_water.material == material,
		"The same water material carries ripples from the horizon to the near lanes")
	if material == null:
		return
	var before: float = material.get_shader_parameter(&"water_clock")
	var tint := Color(0.74, 0.85, 1.0)
	sea.set_weather(1.8, 1.28, tint)
	sea.reflections_enabled = false
	sea._process(0.25)
	var after: float = material.get_shader_parameter(&"water_clock")
	_check(is_equal_approx(after - before, 0.32) and material.get_shader_parameter(&"detail_tint") == tint,
		"Surface details use the weather clock and tint even with reflections disabled")
	var row_count := sea._profile_image.get_height()
	var last_sample := sea._profile_image.get_width() - 1
	var middle := floori(last_sample * 0.5)
	var x := lerpf(lanes.sea_left, lanes.sea_right, float(middle) / last_sample)
	var profile_y := sea._profile_image.get_pixel(middle, 3).r
	_check(row_count == lanes.lane_count + 1 and is_equal_approx(profile_y, sea.to_global(Vector2(x, sea.surface_y(2, x))).y),
		"The surface detail profile follows the actual waterline with reflections disabled")
	sea.waves_enabled = false
	sea._process(0.25)
	_check(is_zero_approx(material.get_shader_parameter(&"detail_amount")),
		"Disabling waves hides the animated surface details")
	sea.set_weather(1.0, 1.0)
	sea.waves_enabled = true
	sea.reflections_enabled = true
	sea._process(0.0)


func _test_spray_pool(sea: Node, lane: int, water_y: float) -> void:
	var spray = sea.get_node("WaterLayers/Spray%d" % lane)
	var height := func(x: float) -> float: return sea.surface_y(lane, x)
	var splashed := false
	spray.debris(Vector2(500.0, water_y - 16.0), ShipParts.Part.HULL)
	for frame in range(20):
		spray.advance(0.05, height)
		splashed = splashed or spray._drops.any(func(drop): return drop.spray and drop.life > 0.0)
	_check(splashed, "Falling fragments are replaced with spray when they reach the wave")
	var pool_size: int = spray._drops.size()
	for tick in range(300):
		spray.debris(Vector2(500.0, water_y - 20.0), ShipParts.Part.SAIL)
		spray.splash(Vector2(500.0, water_y), 8)
		spray.advance(0.1, height)
	_check(spray._drops.size() == pool_size, "A thirty-second barrage does not grow the spray pool")


func _test_watchtower(battle: Node, tower: Node) -> void:
	_check(not tower.visible, "An empty sea has no watchtower marker")
	var fortress := battle.get_node("Fortress") as Fortress
	var bastion_front := fortress.target_x(0)
	var gate_front := fortress.target_x(2)
	var bastion_ship: EnemyShip = battle.spawn_enemy(0, HEAVY, bastion_front + 340.0)
	var gate_ship: EnemyShip = battle.spawn_enemy(2, HEAVY, gate_front + 360.0)
	tower.refresh_target()
	_check(bastion_ship.position.x > gate_ship.position.x and tower.target == bastion_ship,
		"The watchtower compares distance from the fort face on each lane")
	bastion_ship.free()
	gate_ship.free()
	tower.refresh_target()
	var heavy: EnemyShip = battle.spawn_enemy(0, HEAVY, 725.0)
	var fast: EnemyShip = battle.spawn_enemy(1, FAST, 690.0)
	heavy.horizontal_speed = -10.0
	fast.horizontal_speed = 0.0
	await physics_frame
	await process_frame
	_check(tower.target == fast and tower.target_part == ShipParts.Part.HULL,
		"C1: Watchtower locks onto FAST ship HULL even when a farther ship has higher horizontal speed")
	heavy.position.x = 670.0
	tower.refresh_target()
	_check(tower.target == fast, "A valid target keeps its lock when another ship comes closer")
	var hull := ShipParts.Part.HULL
	var before := fast.combat.parts.hp(hull)
	var hull_box := fast.combat.hitbox(hull)
	var combat_config := battle.get_node("CombatConfig") as CombatConfig
	combat_config.shell_damage[0] = 8.0
	battle._on_player_shot(Vector2(hull_box.position.x - 12.0, hull_box.get_center().y),
		Vector2.RIGHT * 400.0, fast.lane_index, ShipParts.Ammo.SOLID)
	var shell := battle.get_node("Projectiles").get_child(-1) as Projectile
	shell._physics_process(0.08)
	_check(is_equal_approx(before - fast.combat.parts.hp(hull), 1.5 * combat_config.shell_damage[0]),
		"The player's projectile gets 50 percent more hull damage while the hull is marked")
	fast.combat.parts.set_hp(ShipParts.Part.HULL, 2.0)
	_check(tower.target == heavy and tower.target_part == ShipParts.Part.CANNON
		and fast.combat.hit_damage_multiplier == 1.0 and heavy.combat.hit_damage_multiplier == 1.5,
		"Destroying the marked fast-ship hull immediately transfers the full-ship damage bonus")
	_check(tower.marker_color == Color.BLACK, "A broken marked part flashes the marker black")
	tower._process(0.3)
	_check(tower.marker_color != Color.BLACK, "The marker returns to its normal colors after the transition")
	var player := battle.get_node("PlayerShip") as PlayerShip
	player.position.x = 960.0
	var boarder: EnemyShip = battle.spawn_enemy(player.lane_index, null, player.position.x)
	boarder.horizontal_speed = 0.0
	var boarding := battle.get_node("Boarding") as BoardingFight
	_check(boarding.try_engage(boarder, 0.0, false), "The ordinary boarding entry connects to the watchtower")
	var mark: Transform2D = tower.global_transform
	var wave_clock: float = battle.get_node("Lanes").sea._clock
	heavy.global_position.x += 40.0
	fast.combat.receive_hit(hull, ShipParts.Ammo.SOLID, 100.0)
	await create_timer(0.12, true, false, true).timeout
	_check(tower.target == heavy and tower.global_transform == mark, "A boarding lock holds its last visual pose")
	var wave_elapsed: float = battle.get_node("Lanes").sea._clock - wave_clock
	_check(wave_elapsed > 0.0 and wave_elapsed < 0.025 and boarding.get_node("Interface/Overlay").visible,
		"The wave slows with the world while the boarding interface is active")
	boarding.cancel()
	_check(tower.target == heavy and tower.target_part == ShipParts.Part.CANNON,
		"Finishing boarding immediately marks the remaining ship's weapons")
	heavy.position.x = 320.0
	var unmarked: EnemyShip = battle.spawn_enemy(1, HEAVY, 320.0)
	# 用同样的入射角比较标记效果，避免分别命中火器和舰体。
	var marked_ray: Vector2 = heavy.combat.aim_point() - battle._turrets[0].muzzle_position()
	var unmarked_ray: Vector2 = unmarked.combat.aim_point() - battle._turrets[1].muzzle_position()
	unmarked.position.x += marked_ray.x * unmarked_ray.y / marked_ray.y - unmarked_ray.x
	var heavy_hp := heavy.combat.parts.hp(hull)
	var unmarked_hp := unmarked.combat.parts.hp(hull)
	battle._turret_timers.fill(0.0)
	battle._update_turrets(0.0)
	var fort_shots := 0
	for child in battle.get_node("Projectiles").get_children():
		var fort_shell := child as Projectile
		if fort_shell != null and not fort_shell.is_queued_for_deletion():
			fort_shots += 1
			fort_shell._physics_process(2.0)
	_check(fort_shots == 2, "The automated fortress fires at both heavy ships")
	var normal_damage := unmarked_hp - unmarked.combat.parts.hp(hull)
	_check(normal_damage > 0.0 and is_equal_approx(heavy_hp - heavy.combat.parts.hp(hull), normal_damage * 1.5),
		"The fortress projectile applies the same damage multiplier")
	unmarked.free()
	battle.fortress_hp = 0.0
	battle.get_node("Fortress").show_damage(3)
	heavy.global_position.x = 1341.0
	heavy.step(2.0, player.combat, 60.0, false, 0.01)
	await physics_frame
	await process_frame
	_check(tower.target == boarder and tower.visible, "The tower retargets after retreat even at a ruined fortress")
	var broken_backup: EnemyShip = battle.spawn_enemy(1, HEAVY, 950.0)
	var cannon := ShipParts.Part.CANNON
	broken_backup.combat.parts.set_hp(cannon, 0.0)
	tower.set_frozen(true)
	boarder.combat.parts.set_hp(cannon, 0.0)
	_check(tower.target == boarder, "A marked part destroyed during boarding keeps the lock frozen")
	tower.set_frozen(false)
	_check(tower.target == broken_backup, "When all parts are broken the fallback excludes the ship that lost its part")
	tower.refresh_target()
	_check(tower.target == broken_backup, "Repeated updates do not cycle among broken fallback targets")
	broken_backup.free()
	tower.refresh_target()
	_check(tower.target == boarder, "The last remaining ship can be marked with a broken part")
	boarder.free()
	await physics_frame
	await process_frame
	_check(tower.target == null and not tower.visible, "The marker hides when the last target leaves the tree")
	_test_b4_b5_upgrades()


func _test_b4_b5_upgrades() -> void:
	var session := ManagementSession.new("easy")
	for battle_id in range(1, 4):
		var st := session.retry_battle()
		session.enter_rest({
			"battle_id": st.battle_id, "won": true, "light": 75,
			"defeats_left": st.defeats_left, "ammo": st.ammo,
			"ship_hp": st.ship_hp, "fort_hp": st.fort_hp,
		})
		session.advance_stage()
		session.select("regular", "rest")
		for _step in 3:
			session.advance_stage()
		if battle_id == 1:
			session.purchase_upgrade("B4", 1)
			session.purchase_upgrade("B4", 2)
		elif battle_id == 2:
			session.purchase_upgrade("B5", 1)
		session.advance_stage()
		session.start_battle()

	var battle = BATTLE.instantiate()
	battle.show_opening_dialogue = false
	battle.management_session = session
	battle.gate_launch_time = 0.0
	battle.spawn_interval_range = Vector2(9999, 9999)
	root.add_child(battle)
	battle.set_physics_process(false)

	# B4: +25% player cannon damage
	var cfg := battle.get_node("CombatConfig") as CombatConfig
	battle._on_player_shot(Vector2(300, 300), Vector2.RIGHT * 400.0, 2, ShipParts.Ammo.SOLID)
	var shot := battle.get_node("Projectiles").get_child(-1) as Projectile
	_check(is_equal_approx(shot.damage, cfg.shell_damage[0] * 1.25),
		"B4 rank 2 boosts player cannon damage by +25%% (%.2f)" % shot.damage)
	shot.free()

	# B5 rank 1: every 20s heals 1% of max HP per damaged part using fractional accumulation & freezes on pause
	var player := battle.get_node("PlayerShip") as PlayerShip
	var parts := player.combat.parts
	parts.set_hp(ShipParts.Part.HULL, 80.0)
	parts.set_hp(ShipParts.Part.RUDDER, 30.0)
	paused = true
	battle._update_field_repair(60.0)
	_check(is_equal_approx(parts.hp(ShipParts.Part.HULL), 80.0)
		and is_equal_approx(parts.hp(ShipParts.Part.RUDDER), 30.0),
		"B5 field repair freezes its timer while the game is paused")
	paused = false
	# 1 tick (20s): HULL (100 * 1% = 1.0) -> +1; RUDDER (40 * 1% = 0.4) -> +0 (carry 0.4)
	battle._update_field_repair(20.0)
	_check(is_equal_approx(parts.hp(ShipParts.Part.HULL), 81.0)
		and is_equal_approx(parts.hp(ShipParts.Part.RUDDER), 30.0),
		"B5 tick 1 heals 1 hull and accumulates 0.4 rudder without per-tick rounding")
	# 2 more ticks (40s): RUDDER carry 0.4 + 0.4 + 0.4 = 1.2 -> +1 (31.0), HULL -> 83.0
	battle._update_field_repair(40.0)
	_check(is_equal_approx(parts.hp(ShipParts.Part.HULL), 83.0)
		and is_equal_approx(parts.hp(ShipParts.Part.RUDDER), 31.0),
		"B5 accumulates fractional rudder repair across ticks (3 ticks -> +1 HP, 0.2 carry)")
	battle.free()


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FAIL ", message)
