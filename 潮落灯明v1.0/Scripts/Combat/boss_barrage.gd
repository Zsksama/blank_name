class_name BossBarrage
extends Node2D

signal fired(origin: Vector2, landings: Array[Landing], lane: int, visual: Projectile.Visual)
signal warning_shown
signal interrupted

const CHARGE_TIME := 6.0
const WARNING_TIME := 2.5
const COOLDOWN := 14.0
const FLIGHT_TIME := 0.72
const GRAVITY := 720.0
const ARROW_RANGE := 200.0
const RADIUS := Vector2(46.0, 14.0)
const SHOT_COUNT := 5
const ENTRANCE_CHARGE_CUE := 1.3
const INITIAL_PULSE_PERIOD := 1.1
const FINAL_PULSE_PERIOD := 0.42

class Landing:
	var point: Vector2
	var damage: float

	func _init(surface_point: Vector2, hit_damage: float) -> void:
		point = surface_point
		damage = hit_damage

var _combat: ShipCombat
var _lanes: Lanes
var _range: float
var _charge_left := 0.0
var _cooldown_left := 0.0
var _lane := 0
var _visual := Projectile.Visual.MATCHLOCK
var waiting_for_entrance := false
var targets_fortress := false
var _entrance_cue_left := 0.0


func configure(combat: ShipCombat, lanes: Lanes, attack_range: float) -> void:
	_combat = combat
	_lanes = lanes
	_range = attack_range
	top_level = true
	z_as_relative = false
	z_index = 45
	hide()


func advance_cooldown(delta: float) -> void:
	_entrance_cue_left = maxf(0.0, _entrance_cue_left - delta)
	if _cooldown_left <= 0.0:
		return
	_cooldown_left = maxf(0.0, _cooldown_left - delta)
	if _cooldown_left <= COOLDOWN:
		hide()
	elif visible:
		queue_redraw()


func release_entrance() -> void:
	waiting_for_entrance = false
	_entrance_cue_left = ENTRANCE_CHARGE_CUE


func is_charge_visible() -> bool:
	return _entrance_cue_left > 0.0 or (visible and _charge_left > 0.0)


func step(delta: float, player: ShipCombat, fortress_front: float, fortress_alive: bool) -> void:
	if waiting_for_entrance:
		return
	if _charge_left > 0.0:
		_charge_left = maxf(0.0, _charge_left - delta)
		if _charge_left <= WARNING_TIME and not visible:
			show()
			warning_shown.emit()
		if visible:
			queue_redraw()
		if is_zero_approx(_charge_left):
			_charge_left = 0.0
			_launch()
		return
	if _cooldown_left > 0.0 or not _combat.parts.can_fire():
		return

	var x := _combat.global_position.x
	_lane = _combat.lane_index
	var target_x := fortress_front
	var player_x := player.aim_point().x
	var targets_player := player.targetable and player.lane_index == _lane and absf(player_x - x) <= _range
	if targets_player:
		target_x = player_x
	elif not fortress_alive or absf(fortress_front - x) > _range:
		return

	targets_fortress = not targets_player
	_visual = Projectile.Visual.ARROW if absf(target_x - x) <= ARROW_RANGE else Projectile.Visual.MATCHLOCK
	var local_x := _lanes.to_local(Vector2(target_x, 0.0)).x
	local_x = clampf(local_x, _lanes.sea_left + RADIUS.x, _lanes.sea_right - RADIUS.x)
	global_position = _lanes.to_global(Vector2(local_x, _lanes.lane_bottom_y(_lane) - RADIUS.y))
	_charge_left = CHARGE_TIME


func cancel() -> void:
	_entrance_cue_left = 0.0
	if _charge_left > 0.0:
		_cooldown_left = COOLDOWN
	_charge_left = 0.0
	hide()


func interrupt() -> void:
	var was_charging := _charge_left > 0.0
	cancel()
	if was_charging:
		interrupted.emit()


func _launch() -> void:
	var landings: Array[Landing] = []
	for index in range(SHOT_COUNT):
		var scatter := Vector2.RIGHT.rotated(randf_range(0.0, TAU)) * sqrt(randf())
		landings.append(Landing.new(global_position + scatter * RADIUS, float(randi_range(12, 18))))
	_cooldown_left = COOLDOWN + FLIGHT_TIME
	var direction := -1.0 if global_position.x < _combat.global_position.x else 1.0
	_combat.face(direction)
	var muzzle := _combat.muzzle_position(direction)
	if _visual != Projectile.Visual.ARROW:
		_combat.recoil(direction, muzzle)
	fired.emit(muzzle, landings, _lane, _visual)


func _draw() -> void:
	var outline := PackedVector2Array()
	for index in range(65):
		outline.append(Vector2.RIGHT.rotated(TAU * float(index) / 64.0) * RADIUS)
	var remaining := _charge_left if _charge_left > 0.0 else _cooldown_left - COOLDOWN - FLIGHT_TIME
	var pulse := 0.5 - 0.5 * cos(TAU * _pulse_phase(remaining))
	draw_colored_polygon(outline.slice(0, -1), Color(0.87, 0.08, 0.08, lerpf(0.15, 0.42, pulse)))
	draw_polyline(outline, Color(0.22, 0.02, 0.03, 0.85), 6.0, true)
	draw_polyline(outline, Color(1.0, 0.24, 0.20, lerpf(0.52, 1.0, pulse)), lerpf(2.0, 4.0, pulse), true)


func _pulse_phase(remaining: float) -> float:
	var duration := WARNING_TIME + FLIGHT_TIME
	var elapsed := clampf(WARNING_TIME - remaining, 0.0, duration)
	var rate_gain := (1.0 / FINAL_PULSE_PERIOD - 1.0 / INITIAL_PULSE_PERIOD) / duration
	return elapsed / INITIAL_PULSE_PERIOD + 0.5 * rate_gain * elapsed * elapsed
