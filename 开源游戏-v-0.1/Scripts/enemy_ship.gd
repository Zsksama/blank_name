class_name EnemyShip
extends Area2D

signal sunk(ship: EnemyShip)
signal retreated(ship: EnemyShip)
signal fired(origin: Vector2, velocity: Vector2, lane: int, damage: float)
signal fortress_position_reached
signal barrage_fired(origin: Vector2, landings: Array[BossBarrage.Landing], lane: int, visual: Projectile.Visual)
signal barrage_warning_shown
signal barrage_interrupted

enum Action { SINK, FLEE, ATTACK_PLAYER, ATTACK_FORTRESS, ADVANCE, HOLD, ENTER_GATE }
enum Target { NONE, PLAYER, FORTRESS }

const RETREAT_SPEED_MULTIPLIER := 3.0
const RETREAT_SPEED_BY_TYPE := {
	EnemyShipConfig.Type.FAST: 1.0,
	EnemyShipConfig.Type.NORMAL: 1.15,
	EnemyShipConfig.Type.HEAVY: 1.15,
	EnemyShipConfig.Type.FIREPOWER_1: 1.15,
	EnemyShipConfig.Type.FIREPOWER_2: 1.15,
}
const RETREAT_MORALE_THRESHOLD := 0.10
const DAMAGED_RETREAT_SINK_TIME := 6.0
const MIN_FRIENDLY_GAP := 90.0
const STOP_OFFSET := 60.0
const PATROL_RADIUS := 50.0
const PATROL_PAUSE := 0.18
const VOLLEY_SPREAD := 0.032


class CentipedeFlag extends Node2D:
	var _clock := 0.0

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		_clock = fposmod(_clock + delta * 5.2, TAU * 4.0)
		queue_redraw()

	func _draw() -> void:
		draw_line(Vector2(0, 9), Vector2(0, -14), Color(0.25, 0.16, 0.11), 2.0)
		var top_pts := PackedVector2Array()
		var bot_pts := PackedVector2Array()
		for i in range(7):
			var u := float(i) / 6.0
			var x := lerpf(0.0, 32.0, u)
			var wave := sin(_clock - u * 4.0) * 2.0 * u
			top_pts.append(Vector2(x, lerpf(-14.0, -11.0, u) + wave))
			bot_pts.append(Vector2(lerpf(0.0, 27.0, u), -6.0 + wave))
		var poly := PackedVector2Array()
		poly.append_array(top_pts)
		bot_pts.reverse()
		poly.append_array(bot_pts)
		draw_colored_polygon(poly, Color(0.74, 0.20, 0.12))
		for x in range(4, 29, 5):
			var u := float(x) / 32.0
			var wave := sin(_clock - u * 4.0) * 2.0 * u
			var leg_sway := sin(_clock * 1.1 - u * 4.5) * 1.3
			draw_line(Vector2(x, -7.0 + wave), Vector2(x + 3.0 + leg_sway, -1.0 + wave), Color(0.84, 0.32, 0.16), 2.0)


@export var config: EnemyShipConfig

var lanes: Lanes
var speed_cap := INF
var formation_leader := false
var formation_predecessor: EnemyShip
var lane_index := 0:
	set(value):
		lane_index = value
		if combat != null:
			combat.lane_index = value
			if lanes != null:
				_align_to_lane()
var action := Action.HOLD
var morale := INF
var retreat_threshold := -INF
var lane_change_fail_reason := ""
var boarding_power := 0.0
var hull_hp_multiplier := 1.0
var boarding_locked := false
var horizontal_speed := 0.0
var weave_strength := 0.0

var _reload := 0.0
var _target_delay := 0.0
var _target := Target.NONE
var _cruise_speed := 0.0
var _sway_phase := 0.0
var _stop_offset := 0.0
var _patrolling := false
var _patrol_direction := 1.0
var _patrol_leg_left := 0.0
var _patrol_goal_x := 0.0
var _patrol_speed := 0.0
var _flag: CentipedeFlag
var _destroyed_sails := 0
var _reached_fortress_position := false
var _barrage: BossBarrage

@onready var combat: ShipCombat = $Combat


func _ready() -> void:
	_cruise_speed = clampf(config.speed + randf_range(0.0, config.speed_variance), 0.0,
		maxf(0.0, minf(speed_cap, EnemyShipConfig.MAX_SPEED)))
	_sway_phase = randf_range(0.0, TAU)
	_stop_offset = randf_range(-STOP_OFFSET, STOP_OFFSET)
	_patrol_direction = -1.0 if randf() < 0.5 else 1.0
	combat.sprite_faces_left = config.sprite_faces_left
	combat.muzzle_offset = config.muzzle_offset
	var profile := config.build_damage_profile()
	if not is_equal_approx(hull_hp_multiplier, 1.0):
		profile = profile.duplicate() as ShipDamageProfile
		var scaled_hp := profile.max_hp.duplicate()
		scaled_hp[ShipParts.Part.HULL] *= maxf(0.1, hull_hp_multiplier)
		profile.max_hp = scaled_hp
	combat.configure(profile, config.size, -1.0, config.sprite, config.tint)
	combat.team = ShipCombat.Team.ENEMY
	combat.position.y = 1.0 - config.size.y * config.art_keel_ratio
	combat.lane_index = lane_index
	combat.navigation_width = config.navigation_width
	combat.min_gap = config.min_gap
	combat.sunk.connect(_on_sunk)
	combat.blast_pushed.connect(_on_blast_pushed)
	$Combat/Visual/Sprite2D/EnemyShipArt.configure(self)
	combat.parts.part_changed.connect(_on_part_changed)
	if config.enemy_type == EnemyShipConfig.Type.BOSS and lanes != null:
		_barrage = BossBarrage.new()
		_barrage.name = "BossBarrage"
		_barrage.configure(combat, lanes, config.attack_range)
		_barrage.fired.connect(barrage_fired.emit)
		_barrage.warning_shown.connect(barrage_warning_shown.emit)
		_barrage.interrupted.connect(barrage_interrupted.emit)
		add_child(_barrage)
	if formation_leader:
		_flag = CentipedeFlag.new()
		_flag.name = "CentipedeFlag"
		_flag.position = Vector2(-8.0, -config.size.y * 0.44)
		combat.get_node("Visual").add_child(_flag)
	if lanes != null:
		horizontal_speed = -_speed()
		_align_to_lane()
		lanes.register_ship(combat)


func set_morale(value: float, threshold: float) -> void:
	morale = value
	retreat_threshold = threshold


func step(delta: float, player: ShipCombat, fortress_front: float, fortress_alive: bool, battle_morale: float = INF) -> void:
	horizontal_speed = 0.0
	weave_strength = 0.0
	if not combat.targetable:
		return
	if _barrage != null:
		_barrage.advance_cooldown(delta)
	if boarding_locked:
		return
	var can_retreat := _barrage == null
	if can_retreat and (action == Action.FLEE or battle_morale < RETREAT_MORALE_THRESHOLD or morale <= retreat_threshold):
		cancel_barrage()
		_flee(delta)
		return

	_reload = combat.parts.advance_reload(_reload, delta)
	_target_delay = maxf(0.0, _target_delay - delta)
	var x := global_position.x
	var patrol_range := config.attack_range
	if config.sway_advance > 0.0:
		patrol_range = minf(patrol_range, config.sway_fortress_range)
	var stop_x := fortress_front + clampf(config.stop_distance + _stop_offset, 0.0, patrol_range)
	var fortress_distance := absf(x - fortress_front)
	var allow_sway := fortress_distance <= config.sway_fortress_range
	var player_in_range := absf(player.global_position.x - x) <= config.attack_range

	if player.targetable and player.lane_index == lane_index and player_in_range:
		action = Action.ATTACK_PLAYER
		_select_target(Target.PLAYER)
		var player_stop_x := x
		var closing_for_boarding := config.approaches_for_boarding and player.previous_lane < 0 \
			and player.global_position.x < x
		if closing_for_boarding:
			var bow_offset := x - combat.hitbox(ShipParts.Part.HULL).position.x
			player_stop_x = player.hitbox(ShipParts.Part.HULL).end.x + bow_offset
		elif config.player_stop_distance > 0.0:
			player_stop_x = maxf(fortress_front + config.navigation_width * 0.5,
				player.global_position.x + config.player_stop_distance)
		var near_boarding_contact := closing_for_boarding and x - player.global_position.x <= config.navigation_width
		_navigate(delta, player_stop_x, allow_sway and not near_boarding_contact)
		if absf(player.global_position.x - global_position.x) <= config.attack_range:
			_aim_and_fire(player.aim_point())
	elif fortress_alive and fortress_distance <= config.attack_range:
		action = Action.ATTACK_FORTRESS
		_select_target(Target.FORTRESS)
		_navigate(delta, stop_x, allow_sway, Vector2(fortress_front, fortress_front + patrol_range))
		if absf(global_position.x - fortress_front) <= config.attack_range:
			_aim_and_fire(Vector2(fortress_front, lanes.lane_center_y(lane_index)))
		if not _reached_fortress_position and (global_position.x <= stop_x or is_equal_approx(global_position.x, stop_x)):
			_reached_fortress_position = true
			fortress_position_reached.emit()
	else:
		_select_target(Target.NONE)
		combat.face(-1.0)
		action = Action.ADVANCE if _navigate(delta, stop_x, allow_sway) else Action.HOLD
	if _barrage != null:
		_barrage.step(delta, player, fortress_front, fortress_alive)


func finish_boarding(stun_seconds: float) -> void:
	if combat.targetable and stun_seconds > 0.0:
		await get_tree().create_timer(stun_seconds, false, false, true).timeout
	boarding_locked = false


## 本轮 E-01 的行为树不主动换道。后续船型可在自己的行为条件成立时调用。
func try_change_lane(index: int) -> bool:
	lane_change_fail_reason = ""
	if not config.can_change_lane or not combat.targetable or boarding_locked or lanes == null:
		lane_change_fail_reason = "未启用"
		return false
	if index != lanes.clamp_lane_index(index):
		lane_change_fail_reason = "无效航道"
		return false
	if index == lane_index:
		return true
	if not lanes.has_space(index, global_position.x, config.navigation_width, config.min_gap, combat, config.lane_change_margin):
		lane_change_fail_reason = "有人"
		return false
	if is_inf(combat.parts.lane_switch_multiplier()):
		lane_change_fail_reason = "舵已破坏"
		return false
	lane_index = index
	return true


## 后续船型可接入躲弹行为。
func _align_to_lane() -> void:
	global_position.y = lanes.lane_bottom_y(lane_index)
	z_index = lanes.content_z(lane_index)


func consider_dodge(_projectile: Projectile) -> void:
	pass


func _navigate(delta: float, stop_x: float, allow_sway: bool, patrol_bounds := Vector2(-INF, -INF)) -> bool:
	var speed := _speed()
	var distance := speed * delta
	var x := global_position.x
	var neighbors := lanes.friendly_neighbors(combat)
	var blocker: ShipCombat
	for candidate in lanes.friendly_ahead(combat):
		var leader := candidate.get_parent() as EnemyShip
		if _can_overtake(leader, speed, stop_x) or _is_clearing_ahead(leader, speed, x):
			continue
		blocker = candidate
		break
	var limits := Vector2(
		blocker.global_position.x + MIN_FRIENDLY_GAP if blocker != null else -INF,
		neighbors[1].global_position.x - MIN_FRIENDLY_GAP if neighbors[1] != null else INF)
	if blocker != null:
		var leader := blocker.get_parent() as EnemyShip
		var preferred_gap := maxf(config.min_gap, blocker.min_gap)
		var front_x := blocker.global_position.x
		# 长蛇在接敌前维持入场间距，前船交火后让后船压近。
		var in_formation := leader != null and leader == formation_predecessor \
			and _target == Target.NONE and leader._target == Target.NONE
		if leader != null and (leader.boarding_locked or in_formation):
			limits.x = maxf(limits.x, front_x + preferred_gap)
		elif preferred_gap > MIN_FRIENDLY_GAP:
			var room := clampf(inverse_lerp(MIN_FRIENDLY_GAP, preferred_gap, x - front_x), 0.0, 1.0)
			distance *= lerpf(0.35, 1.0, room)
	var remaining := maxf(0.0, x - maxf(stop_x, limits.x))
	var use_patrol := x <= minf(patrol_bounds.y, stop_x + PATROL_RADIUS) and (_patrolling or is_zero_approx(remaining))
	var motion: float
	if use_patrol:
		_patrolling = true
		motion = _patrol_motion(delta, stop_x, patrol_bounds)
	elif remaining > 0.0:
		motion = -minf(distance, remaining)
		if allow_sway and config.sway_advance > 0.0 and config.sway_advance_hz > 0.0:
			var reverse_speed := _advance_sway(config.sway_advance, config.sway_advance_hz, delta)
			var turn := pow(0.5 + 0.5 * sin(_sway_phase), 4.0)
			motion = maxf(-minf(remaining, distance), lerpf(-speed, reverse_speed, turn) * delta)
	motion = clampf(motion, minf(0.0, limits.x - x), maxf(0.0, limits.y - x))
	global_position.x += motion
	horizontal_speed = motion / maxf(delta, 0.000001)
	if use_patrol and config.sway_advance > 0.0:
		weave_strength = absf(horizontal_speed) / maxf(_cruise_speed, 0.001)
	return remaining > 0.0 and not is_zero_approx(motion)


func _can_overtake(leader: EnemyShip, speed: float, stop_x: float) -> bool:
	if leader == null or _patrolling or leader.boarding_locked:
		return false
	var in_formation := leader == formation_predecessor \
		and _target == Target.NONE and leader._target == Target.NONE
	if in_formation:
		return false
	var front_x := leader.global_position.x
	if speed > leader._speed() + 0.01 and stop_x < front_x:
		return true
	if leader._patrolling and config.attack_range < leader.config.attack_range \
		and stop_x <= front_x - MIN_FRIENDLY_GAP:
		return true
	return false


func _is_clearing_ahead(leader: EnemyShip, speed: float, x: float) -> bool:
	if leader == null or leader.boarding_locked or leader._patrolling:
		return false
	if leader == formation_predecessor and _target == Target.NONE and leader._target == Target.NONE:
		return false
	var front_x := leader.global_position.x
	if x - front_x >= MIN_FRIENDLY_GAP:
		return false
	return leader._speed() > speed + 0.01 and leader.horizontal_speed < -speed * 0.5


func _patrol_motion(delta: float, stop_x: float, bounds: Vector2) -> float:
	var x := global_position.x
	var lower := maxf(bounds.x, stop_x - PATROL_RADIUS)
	var upper := minf(bounds.y, stop_x + PATROL_RADIUS)
	if _patrol_leg_left <= 0.0:
		_patrol_direction *= -1.0
		_patrol_speed = minf(_cruise_speed, randf_range(10.0, 14.0))
		# 每段在 2–3.5 秒内走完并短停。受速度和海域限制时缩短距离。
		var min_time := clampf(30.0 / maxf(_patrol_speed, 0.001) + PATROL_PAUSE, 2.0, 3.5)
		_patrol_leg_left = randf_range(min_time, 3.5)
		var max_distance := minf(80.0, _patrol_speed * (_patrol_leg_left - PATROL_PAUSE))
		var distance := randf_range(minf(30.0, max_distance), max_distance)
		_patrol_goal_x = x + distance * _patrol_direction
	_patrol_leg_left -= delta
	return move_toward(x, clampf(_patrol_goal_x, lower, upper),
		_patrol_speed * combat.parts.speed_multiplier() * delta) - x


func _advance_sway(amplitude: float, hz: float, delta: float) -> float:
	var rate := TAU * hz * combat.parts.speed_multiplier()
	_sway_phase = fposmod(_sway_phase + rate * delta, TAU)
	var speed := minf(_speed(), amplitude * rate)
	weave_strength = speed / maxf(_cruise_speed, 0.001)
	return speed


func _flee(delta: float) -> void:
	action = Action.FLEE
	combat.face(1.0)
	var screen_right := maxf(lanes.sea_right, get_viewport_rect().end.x)
	var half_width := config.navigation_width * 0.5
	var sail_damaged := combat.parts.speed_multiplier() < 1.0
	var type_scale: float = RETREAT_SPEED_BY_TYPE.get(config.enemy_type, 1.0)
	horizontal_speed = _speed() * RETREAT_SPEED_MULTIPLIER * type_scale
	if sail_damaged:
		var hull_hp := combat.parts.hp(ShipParts.Part.HULL)
		var drain_rate := combat.parts.max_hp(ShipParts.Part.HULL) / DAMAGED_RETREAT_SINK_TIME
		var time_to_sink := hull_hp / drain_rate
		var damage := hull_hp if delta > 0.0 and is_equal_approx(delta, time_to_sink) else drain_rate * delta
		combat.apply_raw_damage(ShipParts.Part.HULL, damage)
		if not combat.targetable:
			horizontal_speed = 0.0
			return
		# 接近右缘时放慢，给沉没演出留出画面空间。
		var visible_distance := maxf(0.0, screen_right - half_width - global_position.x)
		horizontal_speed = minf(horizontal_speed, visible_distance / time_to_sink)

	global_position.x += horizontal_speed * delta
	if not sail_damaged and global_position.x >= screen_right + half_width:
		combat.targetable = false
		retreated.emit(self)
		queue_free()


func _speed() -> float:
	return _cruise_speed * combat.parts.speed_multiplier()


func _select_target(next: Target) -> void:
	if next != _target:
		_target = next
		_patrolling = false
		_patrol_leg_left = 0.0
		_target_delay = config.target_switch_delay


func _on_blast_pushed(distance: float) -> void:
	if boarding_locked:
		return
	if action == Action.FLEE:
		global_position.x += distance
		return
	var half_width := config.navigation_width * 0.5
	global_position.x = clampf(global_position.x + distance, lanes.sea_left + half_width,
		lanes.sea_right - half_width)


func sail_into_gate(lane: int, approach: Vector2, passage: Vector2, berth: Vector2, duration: float) -> Tween:
	action = Action.ENTER_GATE
	combat.targetable = false
	combat.face(-1.0)
	z_index = lanes.content_z(maxi(lane_index, lane))
	var sail := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	sail.tween_property(self, "global_position", approach, duration * 0.65)
	sail.tween_property(self, "lane_index", lane, 0.0)
	sail.tween_property(self, "global_position", passage, duration * 0.15)
	sail.tween_property(self, "global_position", berth, duration * 0.20)
	sail.tween_callback(hide)
	return sail


func _aim_and_fire(point: Vector2) -> void:
	var heading := -1.0 if point.x < global_position.x else 1.0
	combat.face(heading)
	if _barrage != null or _target_delay > 0.0 or _reload > 0.0 or not combat.parts.can_fire():
		return
	var origin := combat.muzzle_position(heading)
	var launch_velocity := Projectile.velocity_for_speed(origin, point, config.projectile_speed, config.projectile_gravity)
	if launch_velocity.is_zero_approx():
		return
	_reload = config.attack_interval
	if config.attack_style != Projectile.Visual.ARROW:
		combat.recoil(heading, origin)
	var volley_center := float(config.volley_size - 1) * 0.5
	for index in range(config.volley_size):
		var velocity := launch_velocity.rotated((float(index) - volley_center) * VOLLEY_SPREAD)
		fired.emit(origin, velocity, lane_index, config.attack_damage)


func _on_part_changed(part: ShipParts.Part, hp: float, condition: ShipParts.Condition) -> void:
	if ShipParts.is_sail(part):
		var bit := 1 << part
		if condition == ShipParts.Condition.DESTROYED:
			if (_destroyed_sails & bit) == 0:
				GameAudio.play(&"enemy_sail_break")
			_destroyed_sails |= bit
		else:
			_destroyed_sails &= ~bit
	if part == ShipParts.Part.HULL and hp <= 0.0:
		combat.finish_if_sunk()
	elif part == ShipParts.Part.CANNON and condition == ShipParts.Condition.DESTROYED and _barrage != null:
		_barrage.interrupt()


func is_barrage_charging() -> bool:
	return _barrage != null and _barrage.is_charge_visible()


func cancel_barrage() -> void:
	if _barrage != null:
		_barrage.cancel()


func _on_sunk() -> void:
	action = Action.SINK
	cancel_barrage()
	if _flag != null:
		_flag.hide()
	combat.play_sinking().chain().tween_callback(queue_free)
	sunk.emit(self)
