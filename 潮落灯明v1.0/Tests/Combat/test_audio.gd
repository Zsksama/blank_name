extends SceneTree

const BATTLE := preload("res://Scenes/battle.tscn")
const MANAGEMENT := preload("res://Scenes/Management/management.tscn")
const MANAGEMENT_SESSION := preload("res://Scripts/Management/management_session.gd")

var _checks := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FAIL ", message)


func _make_battle(level_index: int = 0) -> Node2D:
	var battle := BATTLE.instantiate()
	battle.show_opening_dialogue = false
	battle.gate_launch_time = 0.0
	battle.spawn_interval_range = Vector2(9999, 9999)
	var levels: Array[EnemySpawnLevel] = [EnemySpawner.LEVELS[level_index]]
	battle.spawn_levels = levels
	root.add_child(battle)
	battle.set_physics_process(false)
	return battle


func _run() -> void:
	var audio := GameAudio.shared()
	_check(audio != null, "GameAudio singleton is available")
	_test_assets_and_buses(audio)
	await _test_battle_player_enemy_fort(audio)
	await _test_boarding_audio(audio)
	await _test_endings_and_management_audio(audio)
	audio.stop_all()
	print("Audio system checks: %d/%d passed" % [_checks - _failed, _checks])
	quit(int(_failed > 0))


func _test_assets_and_buses(audio: GameAudio) -> void:
	for bus_name in [&"Master", &"BGM", &"Ambient", &"SFX", &"UI"]:
		_check(AudioServer.get_bus_index(bus_name) >= 0, "Audio bus exists: %s" % String(bus_name))

	var all_events := GameAudio.EVENTS.size() + GameAudio.AMBIENT_TRACKS.size() + GameAudio.BGM_TRACKS.size()
	_check(all_events == 57 and GameAudio.BGM_TRACKS.has(&"bgm_boss")
		and GameAudio.BGM_TRACKS[&"bgm_boss"].path == "res://Assets/Audio/BGM/bgm_boss.ogg",
		"All 57 audio entries including Round 6 festival/forge/ding SFX and boss BGM are registered (found %d)" % all_events)
	var rally_files: Array = GameAudio.EVENTS[&"boarding_rally"].files
	_check(rally_files.size() == 1 and str(rally_files[0]).ends_with("boarding_rally_drum.ogg")
		and not ResourceLoader.exists("res://Assets/Audio/SFX/boarding_rally_horn.ogg"),
		"boarding_rally retains only boarding_rally_drum.ogg and horn asset is removed")
	_check(float(GameAudio.EVENTS[&"ui_management_festival"].volume_db) <= -10.0
		and GameAudio.EVENTS.has(&"ui_management_forge")
		and GameAudio.EVENTS.has(&"ui_forge_ding"),
		"Festival, forge, and forge ding SFX are registered with soft management mix levels")

	var all_loaded := true
	var missing_files: Array[String] = []
	for event_id: StringName in GameAudio.EVENTS:
		var files: Array = GameAudio.EVENTS[event_id].files
		for path: String in files:
			if not ResourceLoader.exists(path, "AudioStream"):
				all_loaded = false
				missing_files.append(path)
			else:
				var stream := load(path) as AudioStream
				if stream == null or stream.get_length() <= 0.04:
					all_loaded = false
					missing_files.append(path + " (invalid stream)")
	for layer_id: StringName in GameAudio.AMBIENT_TRACKS:
		var path: String = GameAudio.AMBIENT_TRACKS[layer_id]
		var stream := audio._load_stream(path, true)
		if stream == null or stream.get_length() < 5.0 or not (stream is AudioStreamOggVorbis and (stream as AudioStreamOggVorbis).loop):
			all_loaded = false
			missing_files.append(path + " (loop ambient)")
	for track_id: StringName in GameAudio.BGM_TRACKS:
		var path: String = GameAudio.BGM_TRACKS[track_id].path
		var stream := audio._load_stream(path, true)
		if stream == null or stream.get_length() < 15.0 or not (stream is AudioStreamOggVorbis and (stream as AudioStreamOggVorbis).loop):
			all_loaded = false
			missing_files.append(path + " (loop bgm)")
	_check(all_loaded, "Every SFX, ambient, and BGM OGG loads with valid duration & looping (%s)" % [", ".join(missing_files)])


func _test_battle_player_enemy_fort(audio: GameAudio) -> void:
	audio.reset_stats()
	var battle := _make_battle(0)
	_check(audio.current_bgm == &"bgm_battle", "Battle scene starts battle BGM")
	_check(audio.is_ambient_active(&"ambient_sea") and audio.is_ambient_active(&"ambient_wind"),
		"Battle scene enables sea and wind ambient layers")
	_check(not audio.is_ambient_active(&"ambient_storm_rain"), "Clear daytime battle keeps storm rain off")
	_check(audio.count_of(&"player_gate_launch") >= 1, "Launching player from water gate plays player_gate_launch")
	_check(audio.count_of(&"player_part_destroyed") == 0, "Initial battle start does not trigger false part break sound")

	var player: PlayerShip = battle.get_node("PlayerShip")
	var weapon: PlayerWeapon = player.get_node("Combat/Weapon")
	var lanes: Lanes = battle.get_node("Lanes")
	var hud: BattleHUD = battle.get_node("HUD")
	var replay: PartBreakReplay = battle.get_node("PartBreakReplay")

	# Player ammo select, fire mode, cannons, reload work & ready
	audio.reset_stats()
	weapon.select_ammo(0)
	_check(audio.count_of(&"player_ammo_select") == 0, "Re-selecting current ammo does not trigger ammo select SFX")
	weapon.select_ammo(1)
	_check(audio.count_of(&"player_ammo_select") == 1, "Changing ammo plays player_ammo_select")
	weapon.switch_lock = 0.0
	weapon.try_fire()
	_check(audio.count_of(&"player_cannon_fire_anti_sail") == 1 and audio.count_of(&"player_reload_work") == 1,
		"Anti-sail fire triggers anti-sail cannon & reload work SFX")
	weapon._update_reload(2.0)
	_check(audio.count_of(&"player_reload_ready") == 1, "Reload completion triggers player_reload_ready")

	# Salvo fires 2 solid shots and merges reload work/ready to 1
	audio.reset_stats()
	weapon.select_ammo(0)
	weapon.switch_lock = 0.0
	weapon.toggle_fire_mode()
	_check(audio.count_of(&"ui_fire_mode") == 1, "Toggling fire mode plays ui_fire_mode")
	weapon.try_fire()
	_check(audio.count_of(&"player_cannon_fire_solid") == 2 and audio.count_of(&"player_reload_work") == 1,
		"Salvo plays up to 2 solid cannon voices and merges reload work to 1")
	weapon._update_reload(2.0)
	_check(audio.count_of(&"player_reload_ready") == 1, "Simultaneous dual reload completion merges to 1 ready sound")

	# Explosive shot & empty ammo click
	weapon.select_ammo(2)
	weapon.switch_lock = 0.0
	weapon.toggle_fire_mode()
	weapon.try_fire()
	_check(audio.count_of(&"player_cannon_fire_explosive") == 1, "Explosive ammo plays player_cannon_fire_explosive")
	hud._show_empty_ammo(2)
	_check(audio.count_of(&"player_ammo_empty") >= 1 and hud.get_node("EmptyClick").stream != null,
		"Empty ammo feedback plays player_ammo_empty")

	# Pause toggle works while paused
	audio.reset_stats()
	hud._toggle_pause()
	_check(paused and audio.count_of(&"ui_pause_toggle") == 1, "Pausing plays ui_pause_toggle")
	audio._last_play_ms.erase(&"ui_pause_toggle")
	hud._toggle_pause()
	_check(not paused and audio.count_of(&"ui_pause_toggle") == 2, "Resuming plays ui_pause_toggle")

	# Enemy spawn, watchtower lock, hits, sail break, replay break, explosions, water splash
	audio.reset_stats()
	var fast: EnemyShip = battle.spawn_enemy(0, EnemySpawner.TYPES[EnemyShipConfig.Type.FAST], 620.0)
	var heavy: EnemyShip = battle.spawn_enemy(1, EnemySpawner.TYPES[EnemyShipConfig.Type.HEAVY], 650.0)
	battle.get_node("Fortress").watchtower.refresh_target()
	_check(audio.count_of(&"fort_watchtower_lock") == 1, "Watchtower locking an enemy plays fort_watchtower_lock")

	# Enemy hits: wood, metal, sail
	heavy.combat.receive_hit(ShipParts.Part.HULL, ShipParts.Ammo.SOLID, 10.0, Vector2.INF, true)
	heavy.combat.receive_hit(ShipParts.Part.CANNON, ShipParts.Ammo.SOLID, 10.0, Vector2.INF, true)
	heavy.combat.receive_hit(ShipParts.Part.SAIL, ShipParts.Ammo.ANTI_SAIL, 10.0, Vector2.INF, true)
	_check(audio.count_of(&"player_hit_wood") == 1 and audio.count_of(&"player_hit_metal") == 1
		and audio.count_of(&"player_hit_sail") == 1, "Enemy hull/cannon/sail hits play wood/metal/sail SFX")

	# Enemy sail break & part replay freeze
	fast.combat.receive_hit(ShipParts.Part.SAIL, ShipParts.Ammo.ANTI_SAIL, 200.0, Vector2.INF, true)
	_check(audio.count_of(&"enemy_sail_break") == 1, "Destroying enemy sail plays enemy_sail_break")
	if replay.is_playing():
		replay._freeze_pose()
		_check(audio.count_of(&"ui_part_replay_break") == 1, "PartBreakReplay freeze plays ui_part_replay_break")

	# Player shell explosion & filtered water splash
	var shell: Projectile = battle.launch_projectile(Vector2(500, 260), Vector2(100, 0), 0, ShipCombat.Team.ALLY, 12.0, ShipParts.Ammo.EXPLOSIVE)
	shell.from_player = true
	shell._explode(Vector2(620, 260))
	shell.queue_free()
	_check(audio.count_of(&"player_shell_explode") == 1, "Explosive detonation plays player_shell_explode")
	lanes.splash_at(0, 500.0, false, false)
	_check(audio.count_of(&"player_shell_splash") == 0, "Non-player water impact does not play player_shell_splash")
	lanes.splash_at(0, 500.0, false, true)
	_check(audio.count_of(&"player_shell_splash") == 1, "Player water impact plays player_shell_splash")

	# Enemy arrows & matchlocks
	battle._on_enemy_fired(Vector2(620, 260), Vector2(-200, 0), 0, 4.0, fast)
	battle._on_enemy_fired(Vector2(650, 360), Vector2(-200, 0), 1, 10.0, heavy)
	_check(audio.count_of(&"enemy_arrow_fire") == 1 and audio.count_of(&"enemy_matchlock_fire") == 1,
		"Enemy arrow and matchlock attacks play their respective firing SFX")

	# Fortress turret fire, hit, damage tier, breach
	for i in range(battle._turret_timers.size()):
		battle._turret_timers[i] = 0.0
	battle._update_turrets(0.016)
	_check(audio.count_of(&"fort_cannon_fire") >= 1, "Fortress turret firing plays fort_cannon_fire")
	battle._on_fortress_hit(10.0)
	_check(audio.count_of(&"fort_hit") == 1, "Fortress taking damage plays fort_hit")
	audio._last_play_ms.erase(&"fort_damage_tier")
	battle._on_fortress_hit(battle.fortress_hp_cap * 0.45)
	_check(audio.count_of(&"fort_damage_tier") == 1, "Fortress crossing into damage tier 1 plays fort_damage_tier")

	# Player hit, player part destroyed, player sink
	player.combat.receive_hit(ShipParts.Part.HULL, ShipParts.Ammo.SOLID, 5.0)
	_check(audio.count_of(&"player_ship_hit") == 1, "Player ship hit plays player_ship_hit")
	player.combat.parts.set_hp(ShipParts.Part.SAIL, 0.0)
	_check(audio.count_of(&"player_part_destroyed") == 1, "Player part crossing into DESTROYED plays player_part_destroyed")
	player.combat.apply_raw_damage(ShipParts.Part.HULL, player.combat.parts.max_hp(ShipParts.Part.HULL))
	_check(audio.count_of(&"player_ship_sink") == 1, "Player sinking plays player_ship_sink")

	# Enemy sink + morale drop, then retreat priority + retreat exit
	battle.enemies_defeated = 0
	battle.morale_bias = 0.0
	heavy.combat.apply_raw_damage(ShipParts.Part.HULL, heavy.combat.parts.max_hp(ShipParts.Part.HULL))
	_check(audio.count_of(&"enemy_ship_sink") == 1 and audio.count_of(&"enemy_morale_drop") == 1,
		"Enemy sinking plays enemy_ship_sink and enemy_morale_drop")
	audio.reset_stats()
	battle.morale_bias = -0.95
	battle._begin_retreat_if_needed()
	_check(audio.count_of(&"enemy_retreat_start") == 1, "Global retreat triggers enemy_retreat_start")
	_check(not audio.play_sfx(&"enemy_morale_drop"), "enemy_retreat_start takes priority over simultaneous enemy_morale_drop")
	battle._on_enemy_retreated(fast)
	_check(audio.count_of(&"enemy_retreat_exit") == 1, "Enemy retreating off-screen plays enemy_retreat_exit")

	# Fortress breach
	audio.reset_stats()
	battle._on_fortress_hit(battle.fortress_hp + 50.0)
	_check(audio.count_of(&"fort_breach") == 1, "Fortress reaching 0 HP plays fort_breach")

	battle.free()
	_check(not audio.is_ambient_active(&"ambient_sea") and not audio.is_ambient_active(&"ambient_wind"),
		"Exiting battle stops battle ambience")

	# Level 5 storm rain ambience
	var storm_battle := _make_battle(6)
	_check(audio.is_ambient_active(&"ambient_storm_rain"), "Storm level enables ambient_storm_rain")
	storm_battle.rain_enabled = false
	_check(not audio.is_ambient_active(&"ambient_storm_rain"), "Disabling rain stops ambient_storm_rain")
	storm_battle.free()


func _test_boarding_audio(audio: GameAudio) -> void:
	audio.reset_stats()
	var battle := _make_battle(0)
	var boarding: BoardingFight = battle.get_node("Boarding")
	var player: PlayerShip = battle.get_node("PlayerShip")
	var enemy: EnemyShip = battle.spawn_enemy(player.lane_index, EnemySpawner.TYPES[EnemyShipConfig.Type.HEAVY], player.global_position.x + 80.0)

	# Engage with lane overlap (light crash) + rally
	_check(boarding.try_engage(enemy, 0.0, true), "Boarding engages cleanly")
	_check(audio.count_of(&"boarding_crash") == 1 and audio.count_of(&"boarding_rally") == 1,
		"Boarding entry plays boarding_crash and boarding_rally")

	# QTE press scales pitch up with multiplier
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_SPACE
	ev.pressed = true
	boarding._input(ev)
	var first_pitch := float(audio.recent_events[-1].pitch)
	ev.pressed = false
	boarding._input(ev)
	boarding.qte_multiplier = 1.45
	audio._last_play_ms.erase(&"boarding_qte_press")
	ev.pressed = true
	boarding._input(ev)
	var high_pitch := float(audio.recent_events[-1].pitch)
	_check(audio.count_of(&"boarding_qte_press") == 2 and high_pitch > first_pitch,
		"Boarding QTE presses play boarding_qte_press and climb in pitch")

	# Exchange round + crew shout (after rally stagger window)
	audio._last_play_ms[&"boarding_rally"] = Time.get_ticks_msec() - 2000
	boarding._exchange()
	audio._last_play_ms.erase(&"boarding_exchange")
	boarding._exchange()
	_check(audio.count_of(&"boarding_exchange") >= 2, "Boarding exchange rounds play boarding_exchange")
	_check(audio.count_of(&"boarding_crew_shout") >= 1, "Boarding exchange plays staggered boarding_crew_shout")

	# Boarding FLEE, WIN, LOSE outcomes
	boarding._finish(BoardingFight.Result.FLEE)
	_check(audio.count_of(&"boarding_retreat") == 1, "Boarding flee plays boarding_retreat")
	audio._last_play_ms.erase(&"boarding_crash")
	boarding._cooldowns.clear()
	enemy.boarding_locked = false
	_check(boarding.try_engage(enemy, 25.0, false), "High-speed boarding ram engages")
	_check(audio.count_of(&"boarding_crash") == 2, "High-speed ramming triggers heavy boarding_crash")
	boarding._finish(BoardingFight.Result.WIN)
	_check(audio.count_of(&"boarding_win") == 1, "Boarding victory plays boarding_win")
	boarding._cooldowns.clear()
	enemy.boarding_locked = false
	_check(boarding.try_engage(enemy, 0.0, true), "Re-engage for loss test")
	boarding._finish(BoardingFight.Result.LOSE)
	_check(audio.count_of(&"boarding_lose") == 1, "Boarding defeat plays boarding_lose")

	battle.free()


func _test_endings_and_management_audio(audio: GameAudio) -> void:
	# Battle victory SFX
	audio.reset_stats()
	var b_win := _make_battle(0)
	b_win._finish(true)
	_check(audio.count_of(&"ui_battle_win") == 1, "Battle win plays ui_battle_win")
	b_win.free()

	# The breach itself waits for the player's choice before playing a result cue.
	audio.reset_stats()
	var b_loss := _make_battle(0)
	b_loss.defeats_left = 2
	b_loss._finish(false)
	_check(audio.count_of(&"ui_battle_loss") == 0 and audio.count_of(&"ui_ending") == 0,
		"An undecided breach does not play the ending or result cue")
	b_loss.free()

	# Confirming abandonment opens the loss ending.
	audio.stop_all()
	audio.reset_stats()
	var b_end := _make_battle(0)
	b_end.defeats_left = 1
	b_end._finish(false)
	b_end._abandon_after_breach()
	_check(audio.count_of(&"ui_ending") == 1 and audio.count_of(&"ui_battle_loss") == 0,
		"Abandoning the campaign plays ui_ending")
	b_end.free()

	# Management view: bgm, open, page, choice, gong, generic button click
	audio.reset_stats()
	var session := MANAGEMENT_SESSION.new("normal", 1)
	var opening := session.retry_battle()
	session.enter_rest({
		"battle_id": opening.battle_id, "won": true,
		"light": opening.light, "defeats_left": opening.defeats_left, "ammo": opening.ammo,
		"ship_hp": opening.ship_hp, "fort_hp": opening.fort_hp,
	})
	var mgmt := MANAGEMENT.instantiate()
	mgmt.bind_session(session)
	root.add_child(mgmt)
	await process_frame
	_check(audio.current_bgm == &"bgm_management", "Management scene switches to management BGM")
	_check(audio.count_of(&"ui_management_open") == 1, "Entering management plays ui_management_open")
	_check(audio.count_of(&"ui_management_festival") == 1, "Entering seasonal story stage plays ui_management_festival")

	mgmt._move_event(-1)
	_check(audio.count_of(&"ui_management_page") == 0, "The first stage has no previous page cue")
	mgmt._advance()
	_check(audio.count_of(&"ui_management_page") == 1, "Advancing to the next management stage plays ui_management_page")

	mgmt._choose("rest")
	_check(audio.count_of(&"ui_management_choice") == 1, "Selecting a valid management option plays ui_management_choice")
	audio._last_play_ms.erase(&"ui_management_choice")
	mgmt._choose("rest")
	_check(audio.count_of(&"ui_management_choice") == 1, "Re-selecting the same option does not re-trigger ui_management_choice")
	audio._last_play_ms.erase(&"ui_management_page")
	mgmt._move_event(1)
	_check(audio.count_of(&"ui_management_page") == 2, "Changing the displayed event plays ui_management_page")

	# Advance into Forge stage and verify ui_management_forge + ui_forge_ding
	mgmt._advance()
	mgmt._toggle_ammo(true, "round")
	mgmt._begin_forge()
	_check(audio.count_of(&"ui_management_forge") == 1, "Starting forge QTE plays ui_management_forge")
	mgmt._finish_forge(0.5)
	_check(audio.count_of(&"ui_forge_ding") == 1, "Stopping forge QTE plays ui_forge_ding")

	for step in 2:
		mgmt._advance()
	_check(audio.count_of(&"ui_management_gong") == 1, "Confirming battle departure plays ui_management_gong")

	# Main menu loops ambient_sea with no dedicated BGM
	var main_menu_scene := load("res://Scenes/main_menu.tscn") as PackedScene
	var menu_node := main_menu_scene.instantiate()
	root.add_child(menu_node)
	await process_frame
	_check(audio.current_bgm == &"" and audio.is_ambient_active(&"ambient_sea"),
		"Main menu loops ambient_sea without dedicated menu BGM")
	menu_node.free()
	_check(not audio.is_ambient_active(&"ambient_sea"), "Leaving main menu fades out ambient_sea")

	# Generic button helper
	var btn := Button.new()
	root.add_child(btn)
	GameAudio.bind_button(btn)
	btn.pressed.emit()
	_check(audio.count_of(&"ui_button_click") == 1, "Generic bound buttons play ui_button_click")
	btn.free()
	mgmt.free()
