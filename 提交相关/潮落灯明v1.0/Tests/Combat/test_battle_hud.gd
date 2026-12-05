extends SceneTree

const BATTLE := preload("res://Scenes/battle.tscn")
const SETTINGS_PATH := "user://settings.cfg"

var _checks := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FAIL ", message)


func _battle(storm := false, level: EnemySpawnLevel = null) -> Node2D:
	var battle := BATTLE.instantiate()
	battle.show_opening_dialogue = false
	battle.gate_launch_time = 0.0
	battle.spawn_interval_range = Vector2(9999, 9999)
	if level != null:
		battle.spawn_levels.assign([level])
	elif storm:
		var storm_levels: Array[EnemySpawnLevel] = [EnemySpawner.LEVELS[6]]
		battle.spawn_levels = storm_levels
	root.add_child(battle)
	battle.set_physics_process(false)
	return battle


func _run() -> void:
	var battle := _battle()
	var player: PlayerShip = battle.get_node("PlayerShip")
	var lanes: Lanes = battle.get_node("Lanes")
	var hud := battle.get_node("HUD")
	var ammunition := hud.get_node_or_null("AmmoAndParts/Ammo")
	_check(ammunition != null and hud.has_node("Lamp") and hud.has_node("ReloadRing"),
		"The battle starts with the new anchored HUD")
	hud.set_battle_status("Test", 0, 1, 0, 60, 4, 1.0)
	_check(hud._fort_level.text == "Ⅳ", "The HUD shows the fourth fortress level at maximum durability rank")
	_test_lamp_art(battle)
	if ammunition != null:
		await process_frame
		_test_ammo_art(battle, ammunition)
		await _test_hud(battle, player, ammunition)

	player.lock_controls()
	player._set_gate_lane(0)
	player.position.x = 430.0
	var hull_width := player.combat.size.x
	player.sail_back_to_gate(battle.water_gate_lane, battle._gate_approach(hull_width),
		battle._gate_passage(), battle._gate_berth(hull_width), 0.8)
	for tick in range(8):
		await physics_frame
	_check(player.position.y > lanes.lane_bottom_y(0) and player.z_index >= lanes.content_z(2),
		"The upper-lane return ship draws above the intervening water")
	for tick in range(22):
		await physics_frame
	_check(player.lane_index == 2 and player.z_index == lanes.content_z(2),
		"The returning player restores the destination lane layer")
	for tick in range(21):
		await physics_frame
	_check(player.global_position.is_equal_approx(battle._gate_berth(hull_width)),
		"The returning player finishes inside the reference gate while the keel meets the sill")

	var ship: EnemyShip = battle.spawn_enemy(0, null, 500.0)
	ship.combat.receive_hit(ShipParts.Part.HULL, ShipParts.Ammo.SOLID, 12.0)
	var floats := lanes.get_children().filter(func(child): return child is Label and child.text == "-12")
	_check(floats.size() == 1, "A regular shell shows the resolved hull damage once")
	var sky := battle.get_node_or_null("DaySky") as TextureRect
	_check(sky != null and sky.visible and sky.size.is_equal_approx(Vector2(root.get_visible_rect().size.x, 144.0)),
		"Clear daytime draws the new sky across the playable width")
	_check(battle.has_node("Rain") and not battle.get_node("Rain").visible, "Clear daytime has no rain")
	battle.free()

	_test_morale()

	battle = _battle()
	_test_reload_progress(battle)
	battle.free()

	battle = _battle()
	_test_aim_guide(battle)
	battle.free()

	battle = _battle(true)
	_check(battle.has_node("Rain") and battle.get_node("Rain").visible, "The storm level starts with rain")
	if battle.has_node("Rain"):
		battle.rain_enabled = false
		_check(not battle.get_node("Rain").visible, "The rain switch takes effect in the active level")
	battle.free()
	print("Battle HUD checks: %d/%d passed" % [_checks - _failed, _checks])
	quit(int(_failed > 0))


func _test_lamp_art(battle: Node2D) -> void:
	var lamp := battle.get_node("HUD/Lamp") as TextureRect
	_check(lamp != null, "Battle has the shared lantern artwork")
	if lamp == null:
		return
	for sample in [[34, 0], [35, 32], [69, 32], [70, 64]]:
		battle.lamp_value = sample[0]
		battle._refresh_status()
		var frame := lamp.texture as AtlasTexture
		_check(frame != null and frame.atlas.resource_path.ends_with("/Management/denghuo.png")
			and frame.region.position.x == sample[1], "Battle uses the expected lantern frame at %d" % sample[0])
	var lighting_up := lamp.self_modulate.a
	if lamp.has_method("_process"):
		lamp.call("_process", 0.4)
	var lit := lamp.self_modulate
	if lamp.has_method("_process"):
		lamp.call("_process", 0.7)
	_check(lit.a > lighting_up and lamp.self_modulate != lit,
		"The new tier lights up and breathes after the transition")
	var current_frame := lamp.texture as AtlasTexture
	_check(current_frame != null and current_frame.atlas.get_size() == Vector2(96, 48)
		and current_frame.region.size == Vector2(32, 48) and lamp.get_node_or_null("Plaque") != null,
		"The original lantern uses a full 32x48 frame with its animated plaque")


func _test_ammo_art(battle: Node2D, ammunition: Node) -> void:
	var projectiles := battle.get_node("Projectiles")
	var ammo_files := ["solid.png", "anti_sail.png", "explosive.png"]
	var ammo_types := [ShipParts.Ammo.SOLID, ShipParts.Ammo.ANTI_SAIL, ShipParts.Ammo.EXPLOSIVE]
	var shot_scales: Array[float] = []
	for index in range(ammo_files.size()):
		var filename: String = ammo_files[index]
		var button := ammunition.get_node("Ammo%d" % (index + 1)) as Button
		_check(button.icon != null and button.icon.resource_path.get_file() == filename,
			"Battle capsule uses the delivered ammo art for slot %d" % index)
		battle._on_player_shot(Vector2(700, 220), Vector2(850, -100), 1, ammo_types[index])
		var projectile := projectiles.get_child(-1) as Projectile
		var sprite := projectile.get_node("Sprite2D") as Sprite2D
		_check(sprite.texture.resource_path.get_file() == filename and sprite.texture.get_size() == Vector2(50, 50),
			"The player's shot uses the matching 50px projectile texture for slot %d" % index)
		shot_scales.append(sprite.scale.x)
		projectile.free()
	_check(shot_scales[0] < shot_scales[1], "The solid projectile is drawn smaller than the chain shot")
	var fortress_shell: Projectile = battle.launch_projectile(Vector2(0, 220), Vector2(850, 0), 1,
		ShipCombat.Team.ALLY, 1.0, ShipParts.Ammo.SOLID, 0.0)
	var fortress_sprite := fortress_shell.get_node("Sprite2D") as Sprite2D
	_check(fortress_sprite.texture.resource_path.get_file() == "cannonball.png", "Fortress shells retain their own art")
	fortress_shell.free()


func _test_hud(battle: Node2D, player: PlayerShip, ammunition: Node) -> void:
	var hud = battle.get_node("HUD")
	var weapon: PlayerWeapon = player.get_node("Combat/Weapon")
	var first := ammunition.get_node("Ammo1") as Button
	var second := ammunition.get_node("Ammo2") as Button
	var third := ammunition.get_node("Ammo3") as Button
	var ring = hud.get_node("ReloadRing")
	var lamp := hud.get_node("Lamp") as TextureRect
	_check(ring.position.x > battle.get_node("Lanes").sea_left
		and ammunition.get_global_rect().position.x > battle.get_node("Lanes").sea_left,
		"The ammunition and reloading controls leave the whole fortress visible")
	_check(third.get_global_rect().end.x <= lamp.get_global_rect().position.x,
		"The loaded ammo capsules, including the rightmost count, fit before the lantern")
	_check(first.text.contains(str(weapon.ammo[0])) and first.button_pressed, "Selected ammo has a count and highlight")
	_check(second.text.begins_with("绳链"), "Second ammo slot displays renamed 绳链弹")

	# D2: Bottom-left HUD fades translucent when player ship overlaps ReloadRing / Mode
	var saved_player_pos := player.global_position
	var ring_center: Vector2 = ring.get_global_rect().get_center()
	player.global_position = ring_center
	hud._process(0.5)
	_check(hud.is_bottom_left_faded() and ring.modulate.a < 0.6 and hud.get_node("Mode").modulate.a < 0.6,
		"Bottom-left ReloadRing and Mode turn translucent when player ship overlaps them")
	player.global_position = Vector2(900.0, 260.0)
	hud._process(0.5)
	_check(not hud.is_bottom_left_faded() and ring.modulate.a > 0.9,
		"Bottom-left HUD restores full opacity once player ship leaves the area")
	player.global_position = saved_player_pos
	var original_ammo := weapon.ammo.duplicate()
	await _click(second.get_global_rect().get_center())
	_check(weapon.ammo_selected == 1 and ring.weapon.ammo_selected == 1 and second.button_pressed,
		"The upper and lower ammo controls share the selected weapon slot")
	await _click(ring.get_global_rect().get_center() + Vector2(-17, -11))
	_check(weapon.ammo_selected == 0 and first.button_pressed, "A lower ammo control updates the upper capsules")
	_check(weapon.ammo == original_ammo, "Clicking ammo controls never fires the cannons")
	weapon._update_reload(2.0)
	await _click(Vector2(814.0, 250.0))
	_check(weapon.ammo[0] == original_ammo[0] - 1, "A separate click on water still fires the cannon")
	weapon.ammo[2] = 0
	weapon.state_changed.emit()
	await _click(third.get_global_rect().get_center())
	_check(weapon.ammo_selected == 0 and hud.get_node("AmmoAndParts/EmptyMessage").visible
		and hud.get_node("EmptyClick").stream != null, "An empty ammo click shows the feedback without switching")

	var part_row := hud.get_node("AmmoAndParts/Parts")
	var part_labels := ["撞角", "火器与弓手", "舰体", "帆", "舵"]
	for index in range(part_labels.size()):
		_check(part_row.get_child(index).tooltip_text.begins_with(part_labels[index]), "Correct part order at slot %d" % index)
	var sail = part_row.get_child(3)
	var cap := player.combat.parts.max_hp(ShipParts.Part.SAIL)
	player.combat.parts.set_hp(ShipParts.Part.SAIL, cap * 0.75)
	var damaged: Color = sail.tint
	player.combat.parts.set_hp(ShipParts.Part.SAIL, cap * 0.10)
	_check(sail.tint != damaged and sail.tooltip_text.ends_with("10%"), "The sail shows the 75% and 10% transitions")

	battle.enemies_defeated = 8
	battle._refresh_status()
	_check(hud.get_node("EnemyCount").text == "敌人 8 / %d" % battle.enemy_total, "Enemy progress uses resolved enemies and the full roster")
	var lamp_y: float = hud.get_node("Lamp").position.y
	var ammo_y: float = hud.get_node("AmmoAndParts").position.y
	var reload_y: float = ring.position.y
	hud.set_boarding(true)
	await hud._boarding_tween.finished
	_check(hud.get_node("Lamp").position.y == lamp_y and hud.get_node("AmmoAndParts").position.y < ammo_y
		and ring.position.y < reload_y, "Boarding raises the combat controls while the lamp stays fixed")
	hud.set_boarding(false)

	var pause_button := hud.get_node("Pause") as Button
	await _click(pause_button.get_global_rect().get_center())
	_check(paused and hud.get_node("Grayscale/Screen").visible, "Pause freezes the battle and grays the screen")
	await _click(pause_button.get_global_rect().get_center())
	_check(not paused and not hud.get_node("Grayscale/Screen").visible, "The same control resumes the battle")
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	root.push_input(escape)
	var pause_menu := hud.find_child("PauseMenu", true, false) as Control
	_check(paused and pause_menu != null and pause_menu.visible, "Escape opens the battle pause menu")
	if pause_menu != null:
		var settings := pause_menu.find_child("Settings", true, false) as Button
		settings.pressed.emit()
		var volume := pause_menu.find_child("MasterVolume", true, false) as HSlider
		var had_settings := FileAccess.file_exists(SETTINGS_PATH)
		var previous_settings := FileAccess.get_file_as_bytes(SETTINGS_PATH) if had_settings else PackedByteArray()
		var old_volume := AudioServer.get_bus_volume_db(0)
		var was_muted := AudioServer.is_bus_mute(0)
		volume.value = 49.0 if volume.value == 50.0 else 50.0
		_check(volume.is_visible_in_tree() and is_equal_approx(AudioServer.get_bus_volume_db(0), linear_to_db(volume.value / 100.0)),
			"Pause settings apply the selected volume immediately")
		AudioServer.set_bus_volume_db(0, old_volume)
		AudioServer.set_bus_mute(0, was_muted)
		if had_settings:
			var file := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
			if file != null:
				file.store_buffer(previous_settings)
				file.close()
		else:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS_PATH))
		root.push_input(escape)
		_check(paused and not volume.is_visible_in_tree(), "Escape closes settings and keeps the battle paused")
	root.push_input(escape)
	_check(not paused and (pause_menu == null or not pause_menu.visible), "Escape also resumes combat")
	paused = false


func _test_reload_progress(battle: Node2D) -> void:
	var weapon := battle.get_node("PlayerShip/Combat/Weapon") as PlayerWeapon
	var dial = battle.get_node("HUD/ReloadRing")
	weapon.toggle_fire_mode()
	weapon.try_fire()
	weapon.select_ammo(1)
	var duration: Array[float] = weapon.reload_left.duplicate()
	_check(duration.size() == 2 and duration[0] > 0.0 and duration[1] > 0.0 and weapon.switch_lock > 0.0,
		"A salvo starts both reload arcs and allows an ammo switch during reload")

	var stable := true
	# Start with a physics tick before the first draw, then read each tick several times.
	for tick in range(24):
		weapon._update_reload(1.0 / 60.0)
		for frame in range(3):
			dial._process(1.0 / 180.0)
			for index in range(2):
				var expected: float = 1.0 - weapon.reload_left[index] / duration[index]
				stable = stable and is_equal_approx(weapon.reload_progress(index), expected)
	_check(stable, "Both reload arcs use the full firing duration despite delayed or repeated HUD frames")


func _test_aim_guide(battle: Node2D) -> void:
	var weapon := battle.get_node("PlayerShip/Combat/Weapon") as PlayerWeapon
	var guide := weapon.get_node("Preview") as Line2D
	weapon._update_preview()
	var reticle := guide.get_node_or_null("LandingReticle") as Node2D
	_check(guide.visible and guide.width > 2.0 and guide.gradient != null
		and guide.gradient.sample(0.0).a > guide.gradient.sample(1.0).a,
		"The active ballistic guide is wider and fades toward the endpoint")
	_check(reticle != null and reticle.position.is_equal_approx(guide.points[-1]),
		"The guide reticle sits at the actual sampled endpoint")
	var resting := guide.modulate.a
	weapon.ammo[0] = 1
	weapon.try_fire()
	weapon._process(0.016)
	_check(guide.visible and guide.modulate.a > resting,
		"Firing the last shell briefly highlights the guide")
	weapon._process(0.3)
	_check(not guide.visible, "The empty weapon hides the guide once the shot highlight ends")


func _test_morale() -> void:
	var level := EnemySpawnLevel.new()
	level.budget = 0
	level.must_spawn[EnemyShipConfig.Type.NORMAL] = 2
	var battle := _battle(false, level)
	var player: PlayerShip = battle.get_node("PlayerShip")
	var bar: ProgressBar = battle.get_node("HUD/Morale/Bar")
	var percent: Label = battle.get_node("HUD/Morale/Percent")
	var count: Label = battle.get_node("HUD/EnemyCount")
	battle.morale_bias = -0.53
	battle._refresh_status()
	battle._on_boarding_morale_changed(-10.0)
	_check(is_equal_approx(bar.value, battle.enemy_morale) and percent.text == "37%",
		"The morale HUD immediately reflects the boarding penalty")
	var flag := battle.get_node_or_null("HUD/Morale/Flag") as Control
	var flag_y := flag.position.y if flag != null else INF
	for batch in range(2):
		battle._update_spawn(10000.0)
		battle._update_spawn(0.7)
	var enemies := battle.get_node("Enemies")
	var sunk := enemies.get_child(0) as EnemyShip
	var survivor := enemies.get_child(1) as EnemyShip
	sunk.position.x = 810.0
	survivor.position.x = 900.0
	battle.morale_bias = 0.098 - 0.5
	sunk.combat.apply_raw_damage(ShipParts.Part.HULL, sunk.combat.parts.max_hp(ShipParts.Part.HULL))
	var before: float = battle.enemy_morale
	_check(before > 0.10 and is_equal_approx(bar.value, before),
		"A sinking applies the immediate morale penalty and leaves the rest to decay")
	player.combat.apply_raw_damage(ShipParts.Part.HULL, player.combat.parts.max_hp(ShipParts.Part.HULL))
	battle._physics_process(0.0)
	_check(not player.combat.targetable and survivor.action != EnemyShip.Action.FLEE
		and is_equal_approx(bar.value, before),
		"Player sinking does not trigger retreat while the displayed morale is above ten percent")
	battle._physics_process(2.0)
	_check(survivor.action == EnemyShip.Action.FLEE and is_equal_approx(bar.value, 0.098) and percent.text == "9%",
		"The continuous drop crosses the retreat threshold in the AI and in the displayed percent together")
	_check(flag != null and flag.position.y > flag_y, "The pennant follows the declining morale")
	var lock_tag := battle.get_node_or_null("HUD/Morale/LockTag") as Label
	var morale_backing := battle.get_node_or_null("HUD/Morale/Backing") as Control
	var morale_overlay := battle.get_node_or_null("HUD/Morale/GaugeOverlay") as Control
	var expected_bar_rect := Rect2(morale_backing.position + morale_backing.bar_rect.position, morale_backing.bar_rect.size)
	_check(morale_overlay != null and bar.position.is_equal_approx(expected_bar_rect.position)
		and bar.size.is_equal_approx(expected_bar_rect.size),
		"The morale bar sits strictly inside its recessed backing frame with zero offset")
	_check(lock_tag != null and not lock_tag.visible and morale_backing != null
		and is_equal_approx(morale_backing.morale_floor, 0.0),
		"Non-boss battles keep the morale floor lock indicator hidden")
	battle.get_node("HUD").set_enemy_morale(0.15, 0.15)
	_check(lock_tag != null and lock_tag.visible and lock_tag.text == "已锁15%" and percent.text == "15%"
		and morale_backing != null and is_equal_approx(morale_backing.morale_floor, 0.15),
		"Holding morale at the boss floor shows the locked floor badge and keeps percent at 15%")
	battle.get_node("HUD").set_enemy_morale(0.15, 0.0)
	_check(lock_tag != null and not lock_tag.visible
		and morale_backing != null and is_equal_approx(morale_backing.morale_floor, 0.0),
		"Clearing the morale floor hides the lock badge even when the morale value is unchanged")
	_check(BattleHUD._morale_tier_color(0.95) != BattleHUD._morale_tier_color(0.55)
		and BattleHUD._morale_tier_color(0.55) != BattleHUD._morale_tier_color(0.20)
		and BattleHUD._morale_tier_color(0.20) != BattleHUD._morale_tier_color(0.05),
		"Morale gauge uses four distinct tier colors across high, mid, low, and retreat bands")
	_check(count.text == "敌人 1 / 2", "Turning to flee leaves the live ship uncounted when the roster has already entered")
	battle.free()


func _click(point: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input(motion, true)
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = point
		click.global_position = point
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		# push_input dispatches GUI events without modifying Input's action polling state.
		if pressed:
			Input.action_press(&"fire")
		else:
			Input.action_release(&"fire")
		root.push_input(click, true)
		await physics_frame
		await process_frame
