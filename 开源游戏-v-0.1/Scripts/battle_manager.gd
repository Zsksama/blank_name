extends Node2D

signal enemy_sunk(ship: EnemyShip)
signal enemy_retreated(ship: EnemyShip)
signal boarding_nearby(enemy_name: String)
signal boarding_contact_started(ship: EnemyShip)
signal boarding_finished(result: int)
signal on_fort_damaged_tier(tier: int)
signal on_battle_finished(won: bool, by_fort_breach: bool)
signal ending_reached

const PROJECTILE_SCENE := preload("res://Scenes/projectile.tscn")
const ENEMY_SCENE := preload("res://Scenes/enemy_ship.tscn")
const TURRET_SCENE := preload("res://Scenes/turret.tscn")
const ManagementSession := preload("res://Scripts/Management/management_session.gd")
const ManagementRules := preload("res://Scripts/Management/management_rules.gd")
const ManagementUpgrades := preload("res://Scripts/Management/management_upgrades.gd")
const CampaignStory := preload("res://Scripts/Combat/campaign_story.gd")
const CampaignDialogue := preload("res://Scripts/ui/campaign_dialogue.gd")
const CreditsRoll := preload("res://Scripts/ui/credits_roll.gd")
const CampaignSave := preload("res://Scripts/Management/campaign_save.gd")
const AMMO_KEYS := ["round", "chain", "grape"]
const PART_KEYS := {
	ShipParts.Part.HULL: "hull", ShipParts.Part.SAIL: "rigging", ShipParts.Part.CANNON: "guns",
	ShipParts.Part.RUDDER: "rudder", ShipParts.Part.RAM: "ram",
}
const FORT_LIGHT_LOSS := [8, 12, 25]
const MAX_TURRETS := 7
const MORALE_DROP_TIME := 2.0
const BOSS_MORALE_FLOOR := 0.15
const BOARDING_NOTICE_DISTANCE := 24.0
const BARRAGE_SHIP_REACH := 16.0
const BARRAGE_WALL_REACH := 64.0
const BARRAGE_SPLASH_STRENGTH := 2.5
const HIT_STOP_SECONDS := 0.036
const BOSS_ENTRY_BEAT := 0.24

@export_group("敌船")
@export var enemy_config: EnemyShipConfig = preload("res://Data/Combat/enemy_e01.tres")
@export var spawn_levels: Array[EnemySpawnLevel] = EnemySpawner.LEVELS.duplicate()
@export var spawn_seed: int = -1
@export var spawn_interval_range := Vector2(6.0, 10.0)
@export_file("*.ogg") var spawn_sound_path := "res://Assets/Audio/SFX/enemy_spawn.ogg"
@export var spawn_x: float = 1330.0

@export_group("碉堡")
@export var turret_lanes: Array[int] = [0, 1, 3, 4]
@export var water_gate_lane: int = 2
@export var max_fortress_hp: int = 200
@export var turret_fire_interval: float = 3.0
@export var turret_fire_range: float = ManagementUpgrades.FORT_BASE_RANGE
@export var turret_shell_speed: float = 180.0
@export var turret_damage: float = 6.0
@export_range(0.0, 12.0, 0.1) var turret_weave_spread_deg := 6.0

@export_group("水门")
@export var gate_launch_time: float = 1.6
@export var gate_breach_time: float = 2.2
@export var player_respawn_delay: float = 3.0
@export var player_sunk_light_loss: int = 10

@export_group("接舷")
@export_range(0.0, 10.0, 0.1) var boarding_distance := 0.0

@export_group("天气表现")
@export var weather_visuals_enabled := true:
	set(value):
		weather_visuals_enabled = value
		if is_node_ready() and spawn_level != null:
			_refresh_weather()
@export var clouds_enabled := true:
	set(value):
		clouds_enabled = value
		if is_node_ready() and spawn_level != null:
			_refresh_weather()
@export var rain_enabled := true:
	set(value):
		rain_enabled = value
		if is_node_ready() and spawn_level != null:
			_refresh_weather()

@export_group("结算")
@export_enum("easy", "normal", "hard", "inferno") var difficulty := "normal":
	set(value):
		difficulty = value
		_difficulty_overridden = true
@export_range(1.0, 1.3, 0.1) var cost_multiplier := 1.0:
	set(value):
		cost_multiplier = value
		_cost_multiplier_overridden = true
@export_range(1.0, 1.3, 0.1) var enemy_hull_multiplier := 1.0:
	set(value):
		enemy_hull_multiplier = value
		_hull_multiplier_overridden = true
@export var end_delay: float = 3.0
@export var management_scene: String = "res://Scenes/Management/management.tscn"

@export_group("剧情")
@export var story_enabled := true

@export_group("调试")
@export var debug_instant_win := false

@onready var _lanes: Lanes = $Lanes
@onready var _config: CombatConfig = $CombatConfig
@onready var _turret_root: Fortress = $Fortress
@onready var _player: PlayerShip = $PlayerShip
@onready var _weapon: PlayerWeapon = $PlayerShip/Combat/Weapon
@onready var _crosshair: Node2D = $Crosshair
@onready var _enemies: Node2D = $Enemies
@onready var _projectiles: Node2D = $Projectiles
@onready var _hud: BattleHUD = $HUD
@onready var _part_replay: PartBreakReplay = $PartBreakReplay
@onready var _boss_hint: Panel = $HUD/BossHint
@onready var _boss_hint_text: Label = $HUD/BossHint/Text
@onready var _banner: Label = $HUD/Banner
@onready var _weather: BattleWeather = $Weather
@onready var _rain = $Rain
@onready var _boarding: BoardingFight = $Boarding

var kills: int = 0
var enemy_total: int:
	get:
		return _spawner.enemy_total if _spawner != null else 0
var enemy_morale: float:
	get:
		var remaining := float(enemy_total - enemies_defeated) / maxf(1.0, enemy_total)
		for drop in _morale_drops:
			remaining += drop.x * (drop.y / MORALE_DROP_TIME)
		var morale := remaining + morale_bias
		var floor_value := boss_morale_floor()
		if floor_value > 0.0 and morale < floor_value:
			return floor_value
		return clampf(morale, 0.01, 1.0)
var morale_bias := 0.0
var enemies_defeated := 0
var spawn_level: EnemySpawnLevel
var fortress_hp: float = 0.0
var fortress_hp_cap: float = 0.0
var lamp_value: int = 0
var defeats_left: int = 0
var is_over: bool = false
var management_session: ManagementSession
var campaign_autosave := false
var replace_autosave_on_open := false
var _opening_checkpoint: Dictionary
var show_opening_dialogue := true
var _dialogue: CampaignDialogue
var _credits: CreditsRoll
var _ending_title := ""
var _management_overlay: CanvasLayer
var _management_view: Control
var _intro_paused := false
var _victory_pending := false
var _settled := false
var _breach_started := false
var _fort_reduction := Vector2i.ZERO
var _fort_reduction_cap := 0.0
var _player_damage_multiplier := 1.0
var _field_repair_interval := 0.0
var _field_repair_rate := 0.0
var _field_repair_timer := 0.0
var _field_repair_carry: Dictionary = {}
var _battle_start: Dictionary
var _worst_fort_tier := 0
var _enemy_arrival_announced := false
var _fort_attack_announced := false
var _visible_enemy_types: Dictionary[EnemyShipConfig.Type, bool] = {}
var _visible_bosses: Dictionary[int, bool] = {}
var _boss_entrance_started := false
var _boss_entrance_in_progress := false
var _shown_boss_hints: Dictionary[String, bool] = {}
var _boss_hint_tween: Tween
var _slow_until_usec := 0
var _normal_time_scale := 1.0
var _parts_destroyed := 0
var _boarding_wins := 0
var _battle_seconds := 0.0
var _difficulty_overridden := false
var _cost_multiplier_overridden := false
var _hull_multiplier_overridden := false

var _turrets: Array[FortCannon] = []
var _turrets_by_lane: Dictionary[int, Array] = {}
var _turret_timers: Array[float] = []
var _next_turret_slot := PackedInt32Array()
var _spawner: EnemySpawner
var _boarding_spawn_suspended := false
var _player_lane_settled := false
var _retreat_started := false
var _morale_drops: Array[Vector2] = []
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	# 玩家先更新换道和移动，敌船再选目标，最后推进炮弹。
	process_physics_priority = 10
	_rng.randomize()
	_weapon.config = _config
	_weapon.shot_requested.connect(_on_player_shot)
	_player.sunk.connect(_on_player_sunk)
	_player.lane_change_finished.connect(func(): _player_lane_settled = true)
	water_gate_lane = _lanes.clamp_lane_index(water_gate_lane)
	_fit_fortress()
	_apply_battle_start()
	if campaign_autosave:
		_opening_checkpoint = management_session.battle_checkpoint()
		_save_opening_checkpoint()
	_player.enable_part_break_audio()
	_hud.bind(_player, _weapon, _save_opening_checkpoint)
	_player.combat.parts.part_destroyed.connect(_on_player_part_destroyed)
	_weapon.ammo_depleted.connect(_notify_battle.bind(&"D3"))
	_turret_root.watchtower.target_locked.connect(_notify_battle.bind(&"D1"))
	_boss_hint.add_theme_stylebox_override("panel", _part_replay.get_theme_stylebox("panel"))
	_prepare_spawning()
	GameAudio.play_music(&"bgm_battle")
	_boarding.starting.connect(_restore_battle_speed)
	_boarding.active_changed.connect(_on_boarding_active_changed)
	_boarding.finished.connect(_on_boarding_finished)
	_boarding.morale_changed.connect(_on_boarding_morale_changed)
	_banner.text = ""
	_worst_fort_tier = fort_tier()
	_turret_root.show_damage(_worst_fort_tier)
	build_turrets()
	_play_scene_fade_in()
	if fortress_hp <= 0.0:
		_start_gate_breach.call_deferred()
	elif story_enabled and show_opening_dialogue:
		_player.lock_controls()
		_player.combat.targetable = false
		_player.global_position = _gate_berth(_player.combat.size.x)
		_crosshair.hide()
		_intro_paused = true
		_open_dialogue()
		_dialogue.open_intro(CampaignStory.briefing(_battle_start.battle_id, _battle_start.upgrade_ranks,
			_battle_start.get("previous_fort_breach", false), defeats_left, _turrets_by_lane.has(water_gate_lane)))
		get_tree().paused = true
	else:
		_launch_player_from_gate()


func _save_opening_checkpoint() -> Error:
	if not campaign_autosave:
		return OK
	var checkpoint := _opening_checkpoint.duplicate()
	if checkpoint.has("battle_time_ms") and not _settled:
		checkpoint.battle_time_ms += roundi(_battle_seconds * 1000.0)
	var error := CampaignSave.write(checkpoint, replace_autosave_on_open)
	if error == OK:
		replace_autosave_on_open = false
	else:
		push_warning("战役自动存档失败（%d）" % error)
	return error


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and not _settled and _opening_checkpoint.has("battle_time_ms"):
		_save_opening_checkpoint()


func _exit_tree() -> void:
	_restore_battle_speed()
	if _intro_paused:
		get_tree().paused = false
	var audio := GameAudio.shared()
	if audio != null:
		audio.stop_battle_ambience(0.35)


func _fit_fortress() -> void:
	_turret_root.fit_to_lanes(_lanes)
	var edge := _turret_root.art_bounds().end
	var shore_x := _lanes.to_local(edge).x
	if not is_equal_approx(_lanes.sea_left, shore_x):
		_lanes.sea_left = shore_x
		_lanes.rebuild()
	var wall: CollisionShape2D = $Walls/WallLeft/CollisionShape2D
	var half_width := (wall.shape as RectangleShape2D).size.x * 0.5
	wall.global_position.x = edge.x - half_width
	_hud.fit_fort_clearance(edge.x)


func build_turrets() -> void:
	for turret in _turrets:
		_turret_root.remove_child(turret)
		turret.queue_free()
	_turrets.clear()
	_turrets_by_lane.clear()
	_turret_timers.resize(_lanes.lane_count)
	_turret_timers.fill(0.0)
	_next_turret_slot.resize(_lanes.lane_count)
	_next_turret_slot.fill(0)

	for lane in turret_lanes:
		if _turrets.size() >= MAX_TURRETS:
			break
		if lane < 0 or lane >= _lanes.lane_count:
			continue
		var lane_turrets: Array = _turrets_by_lane.get(lane, [])
		if lane_turrets.size() >= (1 if lane == water_gate_lane else 2):
			continue
		var turret: FortCannon = TURRET_SCENE.instantiate()
		turret.lane_index = lane
		turret.position = _turret_root.cannon_mount(lane, lane_turrets.size())
		_turret_root.add_child(turret)
		_turrets.append(turret)
		if lane_turrets.is_empty():
			_turret_timers[lane] = turret_fire_interval * _rng.randf_range(0.2, 1.0)
			_turrets_by_lane[lane] = lane_turrets
		lane_turrets.append(turret)
	_refresh_status()


func _process(_delta: float) -> void:
	if _slow_until_usec != 0 and Time.get_ticks_usec() >= _slow_until_usec:
		_restore_battle_speed()
	_crosshair.global_position = get_global_mouse_position()
	_crosshair.visible = not is_over and not _boarding.active and not _hud.pointer_on_hud()
	if not is_over and not _boarding.active and spawn_level.level_id == 7 and not _boss_entrance_started:
		for boss in _live_bosses():
			var foredeck := boss.combat.get_global_transform_with_canvas() * Vector2(-boss.combat.size.x * 0.25, 0.0)
			if get_viewport_rect().has_point(foredeck):
				_play_boss_entrance(boss)
				break


func _unhandled_key_input(event: InputEvent) -> void:
	if is_over or _victory_pending or not debug_instant_win or not OS.is_debug_build():
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_KP_MULTIPLY:
		get_viewport().set_input_as_handled()
		_spawner.resolve_unspawned()
		_finish(true)


func _physics_process(delta: float) -> void:
	if is_over:
		return
	if difficulty == ManagementRules.INFERNO_DIFFICULTY and not _boss_entrance_in_progress:
		_battle_seconds += 1.0 / Engine.physics_ticks_per_second

	_advance_morale(delta)
	_begin_retreat_if_needed()
	var morale := enemy_morale
	_hud.set_enemy_morale(morale, boss_morale_floor())
	var ship_morale := 0.0 if _retreat_started else morale
	var view_right := get_viewport_rect().end.x
	for child in _enemies.get_children():
		var ship := child as EnemyShip
		if ship != null:
			ship.step(delta, _player.combat, _turret_root.target_x(ship.lane_index), fortress_hp > 0.0, ship_morale)
			_check_enemy_appearance(ship, view_right)

	_update_turrets(delta)
	_update_field_repair(delta)
	_check_boarding(delta)
	_update_spawn(delta)
	_check_for_victory()
	if not is_over:
		_hud.advance_battle_notices(delta, fortress_hp)


func _prepare_spawning() -> void:
	var levels := spawn_levels if not spawn_levels.is_empty() else EnemySpawner.LEVELS
	var level_index := clampi(_battle_start.battle_id - 1, 0, levels.size() - 1)
	spawn_level = levels[level_index]
	_refresh_weather()
	_spawner = EnemySpawner.new()
	_spawner.name = "EnemySpawner"
	add_child(_spawner)
	_spawner.batch_announced.connect(_on_spawn_batch_announced)
	_spawner.begin(spawn_level, _battle_start.difficulty, spawn_seed, spawn_interval_range, spawn_sound_path)


func _refresh_weather() -> void:
	_weather.apply(spawn_level, weather_visuals_enabled, clouds_enabled)
	var rain_active := spawn_level.weather == "storm" and rain_enabled
	_rain.configure(_lanes, rain_active)
	var audio := GameAudio.shared()
	if audio != null:
		audio.configure_battle_ambience(spawn_level, rain_active)


func _on_spawn_batch_announced(formation: EnemySpawnLevel.Formation, _arrivals: Array[EnemySpawner.Arrival]) -> void:
	match formation:
		EnemySpawnLevel.Formation.SNAKE:
			_notify_battle(&"I1")
		EnemySpawnLevel.Formation.BUTTERFLY:
			_notify_battle(&"I2")


## 其他流程可暂停刷怪。正式接舷自动保留批次和海螺的剩余时间。
func set_boarding_active(active: bool) -> void:
	_boarding_spawn_suspended = active


func _update_spawn(delta: float) -> void:
	if is_over:
		return
	var counts := PackedInt32Array()
	counts.resize(_lanes.lane_count)
	for ship in _live_enemies():
		counts[ship.lane_index] += 1
	var suspended := _boarding.active or _boarding_spawn_suspended or get_tree().paused
	for arrival in _spawner.advance(delta, counts, suspended):
		var x := maxf(spawn_x, get_viewport_rect().end.x + 50.0) + arrival.offset_x
		var gap := arrival.config.min_gap if arrival.keep_entry_spacing else EnemyShip.MIN_FRIENDLY_GAP
		x = _enemy_entry_x(arrival.lane, x, gap)
		arrival.ship = spawn_enemy(arrival.lane, arrival.config, x, arrival.leads_snake)
		if arrival.ship != null and arrival.predecessor != null and is_instance_valid(arrival.predecessor.ship):
			arrival.ship.formation_predecessor = arrival.predecessor.ship


func _live_enemies() -> Array[EnemyShip]:
	var live: Array[EnemyShip] = []
	for child in _enemies.get_children():
		var ship := child as EnemyShip
		if ship != null and ship.combat.targetable and not ship.is_queued_for_deletion():
			live.append(ship)
	return live


func _live_bosses() -> Array[EnemyShip]:
	return _live_enemies().filter(func(ship: EnemyShip) -> bool: return ship.config.enemy_type == EnemyShipConfig.Type.BOSS)


func boss_morale_floor() -> float:
	if _spawner != null and (_spawner.has_pending_boss() or not _live_bosses().is_empty()):
		return BOSS_MORALE_FLOOR
	return 0.0


func _enemy_entry_x(lane: int, x: float, gap: float) -> float:
	for ship in _live_enemies():
		if ship.lane_index == lane:
			x = maxf(x, ship.global_position.x + gap)
	return x


func spawn_enemy(
	lane: int = -1, config: EnemyShipConfig = null, entry_x: float = NAN, leads_snake: bool = false
) -> EnemyShip:
	var index := _rng.randi_range(0, _lanes.lane_count - 1) if lane == -1 else lane
	if is_over or index != _lanes.clamp_lane_index(index):
		return null

	var ship: EnemyShip = ENEMY_SCENE.instantiate()
	ship.config = config if config != null else enemy_config
	var power_variance := absf(ship.config.boarding_power_variance)
	ship.boarding_power = maxf(0.0, ship.config.boarding_power + _rng.randf_range(-power_variance, power_variance)) \
		* float(ManagementRules.ENEMY_BOARDING_MULTIPLIERS[_battle_start.difficulty])
	ship.hull_hp_multiplier = float(_battle_start.get("enemy_hull_multiplier", 1.0))
	ship.lanes = _lanes
	ship.speed_cap = _player.move_speed
	ship.formation_leader = leads_snake
	ship.lane_index = index
	var x := _enemy_entry_x(index, spawn_x, ship.config.min_gap) if is_nan(entry_x) else entry_x
	ship.position = _enemies.to_local(Vector2(x, _lanes.lane_bottom_y(index)))
	ship.sunk.connect(_on_enemy_sunk)
	ship.retreated.connect(_on_enemy_retreated)
	ship.fired.connect(_on_enemy_fired.bind(ship))
	ship.fortress_position_reached.connect(_notify_battle.bind(&"D4"))
	_enemies.add_child(ship)
	if not _enemy_arrival_announced:
		_enemy_arrival_announced = true
		_notify_battle(&"A1")
	if ship.config.enemy_type == EnemyShipConfig.Type.BOSS:
		var barrage := ship.get_node("BossBarrage") as BossBarrage
		barrage.waiting_for_entrance = spawn_level.level_id == 7 and not _boss_entrance_started
		ship.barrage_fired.connect(_on_boss_barrage.bind(barrage))
		ship.barrage_warning_shown.connect(_show_boss_hint.bind("telegraph"))
		ship.barrage_warning_shown.connect(_notify_battle.bind(&"E2-1"))
		ship.barrage_interrupted.connect(_show_boss_hint.bind("interrupted"))
		ship.barrage_interrupted.connect(_notify_battle.bind(&"E3"))
	ship.combat.struck.connect(_on_enemy_struck)
	ship.combat.parts.part_changed.connect(_on_enemy_part_changed)
	ship.combat.parts.part_destroyed.connect(_on_enemy_part_destroyed)
	_part_replay.watch(ship)
	return ship


func _check_enemy_appearance(ship: EnemyShip, view_right: float) -> void:
	var type := ship.config.enemy_type
	var new_type := not _visible_enemy_types.has(type)
	var ship_id := ship.get_instance_id()
	var new_boss := type == EnemyShipConfig.Type.BOSS and not _visible_bosses.has(ship_id)
	if not (new_type or new_boss) or not ship.combat.targetable \
		or ship.get_global_transform_with_canvas().origin.x > view_right:
		return
	if new_boss:
		_visible_bosses[ship_id] = true
		_notify_battle(&"E1")
	if new_type:
		_visible_enemy_types[type] = true
		_notify_battle(&"F1")


func _on_enemy_sunk(ship: EnemyShip) -> void:
	if is_over:
		return
	kills += 1
	enemies_defeated += 1
	GameAudio.play(&"enemy_ship_sink", 1 if ship.config.enemy_type == EnemyShipConfig.Type.HEAVY else 0)
	var remainder := _rng.randf_range(0.4, 0.6) / maxf(1.0, enemy_total)
	_morale_drops.append(Vector2(remainder, MORALE_DROP_TIME))
	_begin_retreat_if_needed()
	if not _retreat_started:
		GameAudio.play(&"enemy_morale_drop")
	_refresh_status()
	enemy_sunk.emit(ship)
	_check_for_victory()
	if not _victory_pending:
		_notify_battle(&"B3")


func _on_enemy_retreated(ship: EnemyShip) -> void:
	if is_over:
		return
	enemies_defeated += 1
	GameAudio.play(&"enemy_retreat_exit")
	_refresh_status()
	enemy_retreated.emit(ship)
	_check_for_victory()


func _on_enemy_part_changed(_part: ShipParts.Part, _hp: float, condition: ShipParts.Condition) -> void:
	if condition == ShipParts.Condition.DESTROYED:
		_parts_destroyed += 1


func _on_enemy_part_destroyed(part: ShipParts.Part) -> void:
	if ShipParts.is_sail(part):
		_notify_battle(&"B1")
	elif part == ShipParts.Part.CANNON:
		_notify_battle(&"B2")


func _on_player_part_destroyed(part: ShipParts.Part) -> void:
	if ShipParts.is_sail(part):
		_notify_battle(&"C1")
	elif part == ShipParts.Part.CANNON:
		_notify_battle(&"C2")


func _check_for_victory() -> void:
	if not is_over and not _victory_pending and not _boarding.active and _spawner.is_exhausted() and _live_enemies().is_empty():
		# 同一物理帧的击沉、溃退全部记账后再停战。
		_victory_pending = true
		_finish.call_deferred(true)


func _on_enemy_fired(origin: Vector2, velocity: Vector2, lane: int, damage: float, ship: EnemyShip) -> void:
	if ship.action == EnemyShip.Action.ATTACK_FORTRESS:
		_notify_fort_attack()
	if ship.config.attack_style == Projectile.Visual.ARROW:
		GameAudio.play(&"enemy_arrow_fire")
	else:
		GameAudio.play(&"enemy_matchlock_fire")
	launch_projectile(origin, velocity, lane, ShipCombat.Team.ENEMY, damage, ShipParts.Ammo.SOLID,
		ship.config.projectile_gravity, ship.config.attack_style)


func _on_boss_barrage(
	origin: Vector2, landings: Array[BossBarrage.Landing], lane: int, visual: Projectile.Visual, barrage: BossBarrage
) -> void:
	if barrage.targets_fortress:
		_notify_fort_attack()
	GameAudio.play(&"enemy_arrow_fire" if visual == Projectile.Visual.ARROW else &"enemy_matchlock_fire")
	for landing in landings:
		var heading := Projectile.velocity_for_time(origin, landing.point, BossBarrage.FLIGHT_TIME, BossBarrage.GRAVITY)
		var shell := launch_projectile(origin, heading, lane, ShipCombat.Team.ENEMY, landing.damage,
			ShipParts.Ammo.SOLID, BossBarrage.GRAVITY, visual)
		shell.land_at(landing.point, BossBarrage.FLIGHT_TIME)
		shell.barrage_landed.connect(_on_boss_impact)


func _on_boss_impact(lane: int, point: Vector2, damage: float) -> void:
	var landing := _lanes.to_local(point)
	_lanes.splash_at(lane, landing.x, false, false, BARRAGE_SPLASH_STRENGTH, landing.y - _lanes.lane_bottom_y(lane))
	_show_boss_hint("impact")
	var hull := _player.combat.hitbox(ShipParts.Part.HULL).grow(BARRAGE_SHIP_REACH)
	if _player.combat.occupies_lane(lane) and hull.has_point(point):
		_player.combat.receive_hit(ShipParts.Part.HULL, ShipParts.Ammo.SOLID, damage)
	elif landing.x <= _lanes.sea_left + BARRAGE_WALL_REACH:
		_on_fortress_hit(damage)


func _on_fortress_hit(damage: float) -> void:
	if is_over or _victory_pending or damage <= 0.0:
		return
	if _fort_reduction.x > 0 and _fort_reduction_cap > 0.0:
		damage -= minf(float(_rng.randi_range(_fort_reduction.x, _fort_reduction.y)),
			damage * _fort_reduction_cap)
	var previous_hp := fortress_hp
	fortress_hp = maxf(0.0, fortress_hp - damage)
	if fortress_hp < previous_hp:
		GameAudio.play(&"fort_hit", 2 if damage >= 8.0 else _rng.randi_range(0, 1))
	if fortress_hp <= 0.0:
		_freeze_combat()
	var tier := fort_tier()
	_turret_root.show_damage(tier)
	var last_tier := _worst_fort_tier
	_worst_fort_tier = maxi(tier, _worst_fort_tier)
	if tier > last_tier and tier in [1, 2]:
		GameAudio.play(&"fort_damage_tier", tier - 1)
	for crossed in range(last_tier + 1, tier + 1):
		lamp_value = maxi(0, lamp_value - FORT_LIGHT_LOSS[crossed - 1])
	_refresh_status()
	for crossed in range(last_tier + 1, tier + 1):
		on_fort_damaged_tier.emit(crossed)
	if fortress_hp <= 0.0:
		_start_gate_breach()
	else:
		if previous_hp > 50.0 and fortress_hp <= 50.0:
			_notify_fort_damage(&"A4")
		if previous_hp > 120.0 and fortress_hp <= 120.0:
			_notify_fort_damage(&"A3")


func fort_tier() -> int:
	if fortress_hp <= 0.0:
		return 3
	var ratio := fortress_hp / maxf(fortress_hp_cap, 1.0)
	if ratio <= 0.25:
		return 2
	return 1 if ratio <= 0.6 else 0


func _notify_battle(topic: StringName) -> void:
	if not is_over:
		_hud.notify_battle(topic)


func _notify_fort_attack() -> void:
	if not _fort_attack_announced:
		_fort_attack_announced = true
		_notify_battle(&"A2")


func _notify_fort_damage(topic: StringName) -> void:
	if not management_session.has_shown_fort_notice(topic) and _hud.notify_battle(topic):
		management_session.record_fort_notice(topic)


func _play_boss_entrance(boss: EnemyShip) -> void:
	_boss_entrance_started = true
	_part_replay.show_boss_arrival(boss)
	_slow_battle(BOSS_ENTRY_BEAT, 0.08)
	_boss_entrance_in_progress = true
	GameAudio.play_music(&"bgm_boss", 0.3)
	_show_boss_hint("arrival")


func _on_enemy_struck(_part: ShipParts.Part, _point: Vector2, _hp_loss: float) -> void:
	if not is_over and not _boarding.active and _slow_until_usec == 0:
		_slow_battle(HIT_STOP_SECONDS, 0.18)


func _slow_battle(duration: float, factor: float) -> void:
	_restore_battle_speed()
	_normal_time_scale = Engine.time_scale
	Engine.time_scale *= factor
	_slow_until_usec = Time.get_ticks_usec() + roundi(duration * 1000000.0)


func _restore_battle_speed() -> void:
	if _slow_until_usec == 0:
		return
	_slow_until_usec = 0
	Engine.time_scale = _normal_time_scale
	if _boss_entrance_in_progress:
		_boss_entrance_in_progress = false
		for boss in _live_bosses():
			var barrage := boss.get_node("BossBarrage") as BossBarrage
			if barrage.waiting_for_entrance:
				barrage.release_entrance()


func _show_boss_hint(event: String) -> void:
	if not story_enabled or is_over or spawn_level.level_id != 7 or _shown_boss_hints.has(event):
		return
	_shown_boss_hints[event] = true
	if _boss_hint_tween != null:
		_boss_hint_tween.kill()
	_boss_hint_text.text = "叶阿六 · %s" % CampaignStory.BOSS_LINES[event]
	_boss_hint.show()
	_boss_hint_tween = create_tween().set_ignore_time_scale(true)
	_boss_hint_tween.tween_interval(2.0)
	_boss_hint_tween.tween_callback(_boss_hint.hide)


func _gate_entrance() -> Vector2:
	return _turret_root.gate_entrance()


func _gate_berth(ship_width: float) -> Vector2:
	return _gate_entrance() - Vector2(ship_width * 0.5 + 58.0, 0.0)


func _gate_passage() -> Vector2:
	return Vector2(_turret_root.art_bounds().end.x, _gate_entrance().y)


func _gate_approach(ship_width: float) -> Vector2:
	return _lanes.to_global(Vector2(_lanes.sea_left + ship_width * 0.5 + 26.0, _lanes.lane_bottom_y(water_gate_lane)))


var _gate_anim_tween: Tween


func _launch_player_from_gate() -> void:
	var width := _player.combat.size.x
	_animate_gate_for_launch(gate_launch_time)
	await _player.sail_from_gate(water_gate_lane, _gate_berth(width), _gate_passage(),
		_gate_approach(width), gate_launch_time)


func _animate_gate_for_launch(duration: float) -> void:
	if _gate_anim_tween != null:
		_gate_anim_tween.kill()
	if _turret_root == null:
		return
	if duration <= 0.0:
		if _turret_root.damage_tier < 3:
			_turret_root.set_gate_open(0.0)
		return
	# 开闸放船驶出，待船尾完全离开门洞后再缓缓落闸
	_turret_root.open_water_gate(duration * 0.22)
	_gate_anim_tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_gate_anim_tween.tween_interval(duration * 0.64)
	_gate_anim_tween.tween_callback(_turret_root.close_water_gate.bind(duration * 0.24))


func _animate_gate_for_return(duration: float) -> void:
	if _gate_anim_tween != null:
		_gate_anim_tween.kill()
	if _turret_root == null or duration <= 0.0:
		return
	# 主角船转向进入水门航道前提前拉起水闸，完全入堡后再落闸关闭
	_gate_anim_tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_gate_anim_tween.tween_interval(duration * 0.36)
	_gate_anim_tween.tween_callback(_turret_root.open_water_gate.bind(duration * 0.24))
	_gate_anim_tween.tween_interval(duration * 0.64)
	_gate_anim_tween.tween_callback(_turret_root.close_water_gate.bind(0.32))


func _on_player_sunk(player: PlayerShip) -> void:
	_notify_battle(&"I3")
	print("[水门] 沉没 %d ms 位置 %s" % [Time.get_ticks_msec(), player.global_position])
	GameAudio.play(&"player_ship_sink")
	lamp_value = maxi(0, lamp_value - player_sunk_light_loss)
	_refresh_status()
	await get_tree().create_timer(player_respawn_delay, false, false, true).timeout
	if _boarding.active:
		await _boarding.active_changed
	if not is_over and player.combat.parts.is_sunk():
		await _launch_player_from_gate()
		if player.combat.targetable:
			_notify_battle(&"D6")
			print("[水门] 复活 %d ms 位置 %s" % [Time.get_ticks_msec(), player.global_position])


func _start_gate_breach() -> void:
	if _breach_started:
		return
	_breach_started = true
	_notify_fort_damage(&"A5")
	_hud.stop_battle_notices()
	GameAudio.play(&"fort_breach")
	GameAudio.duck_music(-12.0, 2.8)
	_part_replay.set_suspended(true)
	if not is_over:
		_freeze_combat()
	var entrance := _gate_entrance()
	var closest: EnemyShip
	var closest_distance := INF
	for child in _enemies.get_children():
		var ship := child as EnemyShip
		if ship == null or not ship.combat.targetable:
			continue
		var distance := ship.global_position.distance_squared_to(entrance)
		if distance < closest_distance:
			closest = ship
			closest_distance = distance
	if closest == null:
		_finish(false)
		return
	var width := closest.combat.size.x
	var sail := closest.sail_into_gate(water_gate_lane, _gate_approach(width), _gate_passage(),
		_gate_berth(width), gate_breach_time)
	sail.finished.connect(_finish.bind(false))
	await get_tree().create_timer(gate_breach_time + 0.25, false, true).timeout
	_finish(false)


func _update_turrets(delta: float) -> void:
	var defense_limit := _lanes.sea_left + turret_fire_range
	var bastion_edge := _turret_root.art_bounds().end.x
	for lane in _turrets_by_lane:
		_turret_timers[lane] = maxf(0.0, _turret_timers[lane] - delta)
		if _turret_timers[lane] > 0.0:
			continue
		var target := _frontmost_enemy_in_lane(lane, defense_limit)
		if target == null:
			continue
		var lane_turrets: Array = _turrets_by_lane[lane]
		var turret: FortCannon = lane_turrets[_next_turret_slot[lane]]
		var origin := turret.muzzle_position()
		var heading := origin.direction_to(target.combat.aim_point())
		var spread := turret_weave_spread_deg * target.weave_strength
		if spread > 0.0:
			heading = heading.rotated(deg_to_rad(_rng.randf_range(-spread, spread)))
		var shell := launch_projectile(origin, heading * turret_shell_speed,
			lane, ShipCombat.Team.ALLY, turret_damage, ShipParts.Ammo.SOLID, 0.0)
		GameAudio.play(&"fort_cannon_fire")
		if heading.x > 0.0 and origin.x < bastion_edge:
			shell.draw_over_fortress(bastion_edge, _turret_root.z_index)
		_turret_timers[lane] = turret_fire_interval
		_next_turret_slot[lane] = (_next_turret_slot[lane] + 1) % lane_turrets.size()


func _frontmost_enemy_in_lane(lane: int, max_x: float) -> EnemyShip:
	var best: EnemyShip = null
	for child in _enemies.get_children():
		var ship := child as EnemyShip
		if ship == null or not ship.combat.targetable or ship.lane_index != lane:
			continue
		if ship.global_position.x > max_x:
			continue
		if best == null or ship.global_position.x < best.global_position.x:
			best = ship
	return best


func _check_boarding(_delta: float) -> void:
	var lane_settled := _player_lane_settled
	_player_lane_settled = false
	if _boarding.active or not _boarding.enabled:
		return
	if not _player.combat.targetable or _player.is_switching() or _player.controls_locked:
		return
	var player_hull := _player.combat.hitbox(ShipParts.Part.HULL)
	var candidate: EnemyShip
	var nearest := INF
	var close_to_contact := false
	for child in _enemies.get_children():
		var ship := child as EnemyShip
		if ship == null or not _boarding.can_engage(ship):
			continue
		var gap := _boarding_gap(ship, player_hull)
		close_to_contact = close_to_contact or gap <= boarding_distance + BOARDING_NOTICE_DISTANCE
		if gap > boarding_distance + 0.001:
			continue
		var center_distance := ship.combat.aim_point().distance_squared_to(player_hull.get_center())
		if center_distance < nearest:
			nearest = center_distance
			candidate = ship
	if close_to_contact:
		_notify_battle(&"boarding_approach")
	if candidate != null:
		var direction := signf(candidate.global_position.x - _player.global_position.x)
		var closing_speed := maxf(0.0, (_player.velocity.x - candidate.horizontal_speed) * direction)
		if not _boarding.try_engage(candidate, closing_speed, lane_settled):
			return
		boarding_contact_started.emit(candidate)
		boarding_nearby.emit(candidate.config.display_name)


func _boarding_gap(ship: EnemyShip, player_hull: Rect2) -> float:
	if not ship.combat.targetable or ship.combat.previous_lane >= 0 or ship.lane_index != _player.lane_index:
		return INF
	var enemy_hull := ship.combat.hitbox(ShipParts.Part.HULL)
	if enemy_hull.end.y <= player_hull.position.y or player_hull.end.y <= enemy_hull.position.y:
		return INF
	return maxf(enemy_hull.position.x - player_hull.end.x, player_hull.position.x - enemy_hull.end.x)


func _on_boarding_finished(result: int) -> void:
	if result == BoardingFight.Result.WIN:
		_boarding_wins += 1
	boarding_finished.emit(result)
	_check_for_victory()


func _on_boarding_active_changed(active: bool) -> void:
	_lanes.sea.set_boarding(active)
	_turret_root.watchtower.set_frozen(active)
	_hud.set_boarding(active)
	_part_replay.set_suspended(active or _breach_started)


func _on_boarding_morale_changed(points: float) -> void:
	morale_bias += points / 100.0
	_begin_retreat_if_needed()
	if points < 0.0 and not _retreat_started:
		GameAudio.play(&"enemy_morale_drop")
	_hud.set_enemy_morale(enemy_morale, boss_morale_floor())


func _begin_retreat_if_needed() -> void:
	if is_over or _retreat_started or enemy_morale >= EnemyShip.RETREAT_MORALE_THRESHOLD:
		return
	_retreat_started = true
	GameAudio.play(&"enemy_retreat_start")
	if not _live_enemies().is_empty():
		_notify_battle(&"D2-2")
	var resolved := _spawner.resolve_unspawned()
	_hud.dismiss_battle_notice(&"I1")
	_hud.dismiss_battle_notice(&"I2")
	if resolved > 0:
		enemies_defeated += resolved
		_refresh_status()


func _advance_morale(delta: float) -> void:
	if _morale_drops.is_empty():
		return
	for i in range(_morale_drops.size() - 1, -1, -1):
		_morale_drops[i].y -= delta
		if _morale_drops[i].y <= 0.0:
			_morale_drops.remove_at(i)


func _update_field_repair(delta: float) -> void:
	if _field_repair_interval <= 0.0 or _field_repair_rate <= 0.0 or is_over or get_tree().paused:
		return
	if _player == null or _player.combat == null or _player.combat.parts == null:
		return
	var parts := _player.combat.parts
	if parts.is_sunk() or not _player.combat.targetable:
		return
	_field_repair_timer += delta
	while _field_repair_timer >= _field_repair_interval:
		_field_repair_timer -= _field_repair_interval
		_apply_field_repair_tick(parts)


func _apply_field_repair_tick(parts: ShipParts) -> void:
	for part: ShipParts.Part in ShipParts.STANDARD_PARTS:
		var maximum := parts.max_hp(part)
		var current := parts.hp(part)
		if current >= maximum - ManagementRules.COST_EPS:
			_field_repair_carry[part] = 0.0
			continue
		var carry := float(_field_repair_carry.get(part, 0.0))
		var res := ManagementRules.accumulate_field_repair(current, maximum, maximum * _field_repair_rate, carry)
		_field_repair_carry[part] = float(res.carry)
		var gain := float(res.gain)
		if gain > 0.0:
			parts.repair_toward(part, gain, maximum)


func _on_player_shot(origin: Vector2, velocity: Vector2, lane: int, ammo_type: ShipParts.Ammo) -> void:
	match ammo_type:
		ShipParts.Ammo.SOLID:
			GameAudio.play(&"player_cannon_fire_solid")
		ShipParts.Ammo.ANTI_SAIL:
			GameAudio.play(&"player_cannon_fire_anti_sail")
		ShipParts.Ammo.EXPLOSIVE:
			GameAudio.play(&"player_cannon_fire_explosive")
	launch_projectile(origin, velocity, lane, ShipCombat.Team.ALLY,
		_config.shell_damage[ammo_type] * _player_damage_multiplier,
		ammo_type, NAN, Projectile.Visual.CANNONBALL, true)


func launch_projectile(
	origin: Vector2, velocity: Vector2, lane: int, team: ShipCombat.Team,
	damage: float, ammo_type: ShipParts.Ammo = ShipParts.Ammo.SOLID, gravity: float = NAN,
	visual: Projectile.Visual = Projectile.Visual.CANNONBALL, from_player: bool = false
) -> Projectile:
	var ball: Projectile = PROJECTILE_SCENE.instantiate()
	ball.position = _projectiles.to_local(origin)
	ball.arc_gravity = _config.gravity if is_nan(gravity) else gravity
	ball.velocity = velocity
	ball.lane_index = lane
	ball.team = team
	ball.damage = damage
	ball.ammo = ammo_type
	ball.visual = visual
	ball.from_player = from_player
	ball.cannon_penetrable = team == ShipCombat.Team.ALLY and difficulty in ["easy", "normal"]
	ball.lanes = _lanes
	if from_player:
		ball.missed_water.connect(_notify_battle.bind(&"D5-1"))
	if team == ShipCombat.Team.ALLY and is_nan(gravity):
		ball.drag_k = _config.drag_k
		ball.pierce_left = _config.pierce_count[ammo_type]
		ball.pierce_damage_falloff = _config.pierce_damage_falloff
		if ammo_type == ShipParts.Ammo.EXPLOSIVE:
			ball.explode_radius = _config.explode_radius
			ball.explode_push_distance = _config.explode_push_distance
			if _config.explode_self_damage:
				ball.explosion_owner = _player.combat
	if team == ShipCombat.Team.ENEMY:
		ball.fortress_bounds = _turret_root.art_bounds()
		ball.fortress_sections = _turret_root.hit_sections
		ball.fortress_hit.connect(_on_fortress_hit)
	_projectiles.add_child(ball)
	return ball


func _freeze_combat() -> void:
	is_over = true
	_restore_battle_speed()
	_boss_hint.hide()
	_boarding.cancel()
	_player.lock_controls()
	_crosshair.hide()
	_hud.finish()
	_weapon.set_process(false)
	_weapon.set_physics_process(false)
	_weapon.set_process_input(false)
	_weapon.set_process_unhandled_input(false)
	for ship in _live_enemies():
		ship.cancel_barrage()
	for child in _projectiles.get_children():
		if child is Projectile:
			child.set_physics_process(false)
			child.queue_free()


func _finish(won: bool) -> void:
	if _settled:
		return
	_settled = true
	_end_intro_pause()
	if won:
		_notify_battle(&"A6")
	_hud.stop_battle_notices()
	if not is_over:
		_freeze_combat()
	var result := _build_result(won)
	if not management_session.enter_rest(result):
		push_error("经营会话拒绝战果，无法继续结算")
		return
	if not won:
		_banner.text = ""
		if campaign_autosave:
			_opening_checkpoint = management_session.battle_checkpoint()
			_save_opening_checkpoint()
		_open_dialogue()
		_dialogue.open_breach(defeats_left, _battle_start.battle_id == ManagementRules.CAMPAIGN_BATTLES)
		on_battle_finished.emit(false, true)
		return
	if campaign_autosave and _opening_checkpoint.has("battle_time_ms"):
		# Leaving port before settlement resumes this opening and replays the fight.
		_opening_checkpoint.battle_time_ms += result.battle_time_ms
		_save_opening_checkpoint()
	on_battle_finished.emit(true, false)
	_complete_battle(true)


func _continue_after_breach() -> void:
	if not management_session.continue_after_defeat():
		return
	defeats_left = management_session.get_state().defeats_left
	_dialogue.hide()
	_complete_battle(true, true)


func _abandon_after_breach() -> void:
	if management_session.abandon_after_defeat():
		_complete_battle(false)


func _complete_battle(won: bool, held_by_militia: bool = false) -> void:
	var reached_ending := management_session.is_finished()
	_banner.text = "" if reached_ending else "守住了！"
	_banner.add_theme_color_override("font_color", Color(0.85, 0.78, 0.45) if won else Color(0.72, 0.3, 0.28))
	_refresh_status()
	GameAudio.duck_music(-11.0, 2.6)
	if reached_ending:
		GameAudio.play(&"ui_ending")
		if campaign_autosave:
			var result := management_session.inferno_result()
			if not result.is_empty() and CampaignSave.record_inferno_best(result) != OK:
				push_warning("无法保存炼狱最好成绩")
		if story_enabled or not won:
			var ending := CampaignStory.ending(management_session.get_ending())
			_ending_title = ending.title
			var report := management_session.get_battle_report()
			var report_page := "战报\n沉敌数 %d　破坏部位数 %d　接舷胜场 %d" % [
				report.enemies_sunk, report.parts_destroyed, report.boarding_wins]
			var pages: PackedStringArray = ending.pages if story_enabled else PackedStringArray()
			pages.append(report_page)
			_open_dialogue()
			_dialogue.open_ending(ending.title, pages, not won)
		else:
			_on_ending_finished()
		ending_reached.emit()
		return
	GameAudio.play(&"ui_battle_win")
	if not held_by_militia and not _player.combat.parts.is_sunk():
		var width := _player.combat.size.x
		var return_time := minf(end_delay, gate_launch_time)
		_player.sail_back_to_gate(water_gate_lane, _gate_approach(width), _gate_passage(),
			_gate_berth(width), return_time)
		_animate_gate_for_return(return_time)
	refresh_after_end(not held_by_militia)


func _open_dialogue() -> void:
	if _dialogue != null:
		return
	_dialogue = CampaignDialogue.new()
	_dialogue.name = "CampaignDialogue"
	_dialogue.intro_finished.connect(_on_briefing_finished)
	_dialogue.ending_finished.connect(_on_ending_finished)
	_dialogue.continue_after_breach_requested.connect(_continue_after_breach)
	_dialogue.retry_requested.connect(_replay_battle)
	_dialogue.abandon_requested.connect(_abandon_after_breach)
	_dialogue.main_menu_requested.connect(_leave_after_ending.bind("res://Scenes/main_menu.tscn"))
	_dialogue.codex_requested.connect(_leave_after_ending.bind("res://Scenes/codex.tscn"))
	add_child(_dialogue)


func _end_intro_pause() -> void:
	if _intro_paused:
		_intro_paused = false
		_dialogue.hide()
		get_tree().paused = false


func _on_briefing_finished() -> void:
	_end_intro_pause()
	if not is_over:
		_launch_player_from_gate()


func _on_ending_finished() -> void:
	if campaign_autosave:
		var error := CampaignSave.clear()
		if error != OK:
			push_warning("无法清除已结束的战役存档（%d）" % error)
	if story_enabled and management_session.get_ending() != "breach":
		_open_credits()


func _open_credits() -> void:
	if _credits == null:
		_credits = CreditsRoll.new()
		_credits.name = "CreditsRoll"
		_credits.main_menu_requested.connect(_leave_after_ending.bind("res://Scenes/main_menu.tscn"))
		_credits.codex_requested.connect(_leave_after_ending.bind("res://Scenes/codex.tscn"))
		add_child(_credits)
	_credits.start_roll(_ending_title)


func _leave_after_ending(scene_path: String) -> void:
	var tree := get_tree()
	if tree == null:
		return
	tree.paused = false
	GameAudio.stop_music(0.35)
	tree.change_scene_to_file(scene_path)


func _replay_battle() -> void:
	if not management_session.can_retry_defeat():
		return
	var packed := load(scene_file_path) as PackedScene
	if packed == null:
		return
	var session := management_session
	var next := packed.instantiate()
	next.story_enabled = story_enabled
	next.campaign_autosave = campaign_autosave
	next.management_session = session
	if get_tree().change_scene_to_node(next) != OK:
		next.free()
		push_error("无法重新进入战斗场景")
		return
	session.retry_defeat()


func active_management_view() -> Control:
	return _management_view


func _play_scene_fade_in() -> void:
	var veil_layer := CanvasLayer.new()
	veil_layer.name = "SceneFadeIn"
	veil_layer.layer = 45
	veil_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(veil_layer)
	var veil := ColorRect.new()
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.color = Color(0.04, 0.07, 0.10, 0.65)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil_layer.add_child(veil)
	var tween := veil.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.tween_property(veil, "color:a", 0.0, 0.28)
	tween.tween_callback(veil_layer.queue_free)


func refresh_after_end(won: bool) -> void:
	await get_tree().create_timer(end_delay).timeout
	if not is_inside_tree():
		return
	if won and _part_replay.is_playing():
		await _part_replay.queue_drained
		if not is_inside_tree():
			return
	var packed := load(management_scene) as PackedScene
	if packed == null:
		push_error("无法加载经营场景：%s" % management_scene)
		return
	if _management_overlay != null and is_instance_valid(_management_overlay):
		return
	_banner.hide()
	var hud_fade := create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	for child in _hud.get_children():
		if child is CanvasItem and child.visible:
			hud_fade.tween_property(child, "modulate:a", 0.0, 0.22)
	hud_fade.chain().tween_callback(_hud.hide)
	_management_overlay = CanvasLayer.new()
	_management_overlay.name = "ManagementOverlay"
	_management_overlay.layer = 25
	add_child(_management_overlay)
	var rest := packed.instantiate() as Control
	if rest.has_method("set_overlay_mode"):
		rest.set_overlay_mode(true)
	_management_overlay.add_child(rest)
	_management_view = rest
	if rest.has_method("bind_session"):
		rest.bind_session(management_session, load(scene_file_path) as PackedScene, campaign_autosave)
	if rest.has_method("play_enter_transition"):
		rest.play_enter_transition()


func _apply_battle_start() -> void:
	if management_session == null:
		var resolved := _resolve_difficulty()
		var resolved_cost := _resolve_inferno_multiplier(resolved, "inferno_cost_multiplier", cost_multiplier, _cost_multiplier_overridden)
		var resolved_hull := _resolve_inferno_multiplier(resolved, "inferno_enemy_hull_multiplier", enemy_hull_multiplier, _hull_multiplier_overridden)
		management_session = ManagementSession.new(resolved, 1, _ammo_snapshot(), resolved_cost, resolved_hull)
	story_enabled = story_enabled and management_session.story_enabled
	management_session.story_enabled = story_enabled
	_battle_start = management_session.retry_battle()
	difficulty = _battle_start.difficulty
	cost_multiplier = float(_battle_start.get("cost_multiplier", 1.0))
	enemy_hull_multiplier = float(_battle_start.get("enemy_hull_multiplier", 1.0))
	lamp_value = _battle_start.light
	defeats_left = _battle_start.defeats_left
	var fort_level: int = _battle_start.fort_level
	var fort_hp_scale := float(max_fortress_hp) / ManagementRules.fort_cap(1)
	fortress_hp_cap = fort_hp_scale * ManagementRules.fort_cap(fort_level)
	fortress_hp = fort_hp_scale * _battle_start.fort_hp
	var upgrades := ManagementUpgrades.battle_effects(_battle_start.get("upgrade_ranks", {}))
	_fort_reduction = ManagementUpgrades.fort_reduction_range(fort_level - 1)
	_fort_reduction_cap = ManagementUpgrades.fort_reduction_cap(fort_level - 1)
	if upgrades.get("outer_cannons", 0) > 0:
		for lane in [0, _lanes.lane_count - 1]:
			if lane != water_gate_lane and turret_lanes.count(lane) < 2:
				turret_lanes.append(lane)
	if upgrades.get("water_gate_cannon", 0) > 0 and not turret_lanes.has(water_gate_lane):
		turret_lanes.append(water_gate_lane)
	turret_damage *= 1.0 + upgrades.get("fort_damage_pct", 0) / 100.0
	turret_fire_range *= 1.0 + upgrades.get("fort_range_pct", 0) / 100.0
	turret_fire_interval *= 1.0 - upgrades.get("slot_cooldown_pct", 0) / 100.0
	_player.move_speed += upgrades.get("ship_speed", 0)
	_player.lane_switch_time -= upgrades.get("lane_switch_ms", 0) / 1000.0
	_player_damage_multiplier = 1.0 + upgrades.get("player_damage_pct", 0) / 100.0
	var field_repair_rank: int = upgrades.get("field_repair_rank", 0)
	_field_repair_interval = ManagementUpgrades.field_repair_interval(field_repair_rank)
	_field_repair_rate = ManagementUpgrades.field_repair_rate(field_repair_rank)
	_field_repair_timer = 0.0
	_field_repair_carry.clear()
	_boarding.configure(func(): return lamp_value, func(): return enemy_morale, upgrades.get("boarding_power", 0))
	var tower := _turret_root.watchtower
	tower.damage_multiplier += upgrades.get("watchtower_damage_pct", 0) / 100.0
	tower.track(_enemies, _turret_root.target_x, 1 + upgrades.get("watchtower_targets", 0))
	for index in range(AMMO_KEYS.size()):
		_weapon.ammo[index] = _battle_start.ammo[AMMO_KEYS[index]]
	var parts := _player.combat.parts
	var caps := ManagementRules.ship_caps(_battle_start.ship_level)
	var durability_bonus: float = upgrades.get("ship_hp", 0)
	for part: ShipParts.Part in PART_KEYS:
		var key: String = PART_KEYS[part]
		var maximum := parts.max_hp(part) + durability_bonus
		var remaining := float(_battle_start.ship_hp[key]) / float(caps[key])
		parts.set_hp(part, maximum * remaining, maximum)


func _resolve_difficulty() -> String:
	if _difficulty_overridden:
		return difficulty
	var cfg := ConfigFile.new()
	if cfg.load("user://settings.cfg") == OK:
		var saved := str(cfg.get_value("game", "difficulty", difficulty))
		if ManagementRules.DIFFICULTIES.has(saved):
			return saved
	return difficulty


func _resolve_inferno_multiplier(resolved_difficulty: String, cfg_key: String, current: float, overridden: bool) -> float:
	if resolved_difficulty != ManagementRules.INFERNO_DIFFICULTY:
		return 1.0
	if overridden:
		return ManagementRules.resolve_inferno_multiplier(resolved_difficulty, current)
	var cfg := ConfigFile.new()
	var value := ManagementRules.INFERNO_DEFAULT_MULTIPLIER
	if cfg.load("user://settings.cfg") == OK:
		value = float(cfg.get_value("game", cfg_key, value))
	return ManagementRules.resolve_inferno_multiplier(resolved_difficulty, value)


func _ammo_snapshot() -> Dictionary:
	var snapshot := {}
	for index in range(AMMO_KEYS.size()):
		snapshot[AMMO_KEYS[index]] = _weapon.ammo[index]
	return snapshot


func _build_result(won: bool) -> Dictionary:
	var caps := ManagementRules.ship_caps(_battle_start.ship_level)
	var parts := _player.combat.parts
	var ship_hp := {}
	for part: ShipParts.Part in PART_KEYS:
		var key: String = PART_KEYS[part]
		ship_hp[key] = roundi(float(caps[key]) * parts.hp(part) / maxf(parts.max_hp(part), 1.0))
	var fort_cap := ManagementRules.fort_cap(_battle_start.fort_level)
	return {
		"battle_id": _battle_start.battle_id, "won": won,
		"light": lamp_value, "defeats_left": defeats_left, "ammo": _ammo_snapshot(),
		"fort_hp": roundi(fort_cap * fortress_hp / maxf(fortress_hp_cap, 1.0)), "ship_hp": ship_hp,
		"battle_time_ms": roundi(_battle_seconds * 1000.0),
		"battle_report": {"enemies_sunk": kills, "parts_destroyed": _parts_destroyed, "boarding_wins": _boarding_wins},
	}


func _refresh_status() -> void:
	_hud.set_battle_status(spawn_level.display_name, enemies_defeated, enemy_total, kills, lamp_value,
		_battle_start.fort_level, fortress_hp / maxf(fortress_hp_cap, 1.0))
	_hud.set_enemy_morale(enemy_morale, boss_morale_floor())
