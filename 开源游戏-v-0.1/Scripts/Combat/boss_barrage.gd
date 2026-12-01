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


func configure(combat: ShipCombat, lanes: Lanes, attack_range: float) -> void:
	_combat = combat
	_lanes = lanes
	_range = attack_range
	top_level = true
	z_as_relative = false
	z_index = 45
	hide()


func advance_cooldown(delta: float) -> void:
	if _cooldown_left <= 0.0:
		return
	_cooldown_left = maxf(0.0, _cooldown_left - delta)
	if _cooldown_left <= COOLDOWN:
		hide()


func step(delta: float, player: ShipCombat, fortress_front: float, fortress_alive: bool) -> void:
	if _charge_left > 0.0:
		_charge_left = maxf(0.0, _charge_left - delta)
		if _charge_left <= WARNING_TIME and not visible:
			show()
			warning_shown.emit()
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
	if player.targetable and player.lane_index == _lane and absf(player_x - x) <= _range:
		target_x = player_x
	elif not fortress_alive or absf(fortress_front - x) > _range:
		return

	_visual = Projectile.Visual.ARROW if absf(target_x - x) <= ARROW_RANGE else Projectile.Visual.MATCHLOCK
	var local_x := _lanes.to_local(Vector2(target_x, 0.0)).x
	local_x = clampf(local_x, _lanes.sea_left + RADIUS.x, _lanes.sea_right - RADIUS.x)
	global_position = _lanes.to_global(Vector2(local_x, _lanes.lane_bottom_y(_lane) - RADIUS.y))
	_charge_left = CHARGE_TIME


func cancel() -> void:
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
	draw_colored_polygon(outline.slice(0, -1), Color(0.87, 0.08, 0.08, 0.27))
	draw_polyline(outline, Color(0.22, 0.02, 0.03, 0.85), 6.0, true)
	draw_polyline(outline, Color(1.0, 0.24, 0.20, 0.96), 3.0, true)
