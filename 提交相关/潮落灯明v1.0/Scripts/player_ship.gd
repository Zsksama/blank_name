class_name PlayerShip
extends CharacterBody2D

const Oars := preload("res://Scripts/Combat/player_oars.gd")
const ShipWake := preload("res://Scripts/Combat/ship_wake.gd")
const SAIL_ART := preload("res://Assets/Art/Characters/player_ship_sails.png")
const SAIL_FRAME_SIZE := Vector2(64.0, 64.0)
const SAIL_IDLE_FPS := 2.8
const SAIL_MOVE_FPS := 6.2

static var _sail_grid: Array = []

signal sunk(ship: PlayerShip)
signal lane_change_finished

@export_group("航行")
@export var move_speed: float = 25.0
@export var lanes_path: NodePath = ^"../Lanes"
@export var lane_switch_time: float = 0.8

@export_group("船体")
@export_range(0.1, 2.0, 0.01) var ship_scale: float = 0.25
@export var art_keel_y: float = 90.0
@export var waterline_submerge: float = 1.0
@export var damage_profile: ShipDamageProfile
@export var torn_ship_texture: Texture2D
@export var ruined_ship_texture: Texture2D
@export var hull_burn_texture: Texture2D

@export_group("自动维修")
@export var repair_base_rate: float = 0.5
@export var repair_discount_broken: float = 1.0
@export var repair_discount_destroyed: float = 0.2
@export var max_repair_ratio: float = 0.6

@export_group("后坐力")
@export var recoil_impulse: float = 10.0
@export var recoil_sink: float = 5.0
@export var recoil_pitch: float = 4.0
@export var recoil_recover_time: float = 1.0
@export_range(1.0, 4.0, 0.1) var recoil_recover_power: float = 2.0
@export var recoil_max: float = 2.0

var lane_index: int:
	get:
		return combat.lane_index
var lane_change_fail_reason := ""
var lane_offset_y := 0.0
var controls_locked := false
var _lanes: Lanes
var _switch_remaining := 0.0
var _switch_duration := 0.0
var _switch_from := 0.0
var _recoil := 0.0
var _recoil_start := 0.0
var _recoil_elapsed := 0.0
var _gate_tween: Tween
var _gate_rowing_direction := 1.0
var _sink_tween: Tween
var _boarding_release_frame := -2
var _intact_ship_texture: Texture2D
var _base_ship_material: Material
var _wake := ShipWake.new()
var _sail_condition: int = ShipParts.Condition.NORMAL
var _uses_sail_grid := false
var _wind_phase := 0.0
var _wind_rate := SAIL_IDLE_FPS
var _wind_frame := 0
var _part_break_audio_enabled := false
var _part_conditions: Array[int] = []

@onready var combat: ShipCombat = $Combat
@onready var _weapon: PlayerWeapon = $Combat/Weapon
@onready var _oars: Oars = $Combat/Visual/Sprite2D/Oars


func _ready() -> void:
	var sprite := combat.visual_sprite()
	_intact_ship_texture = sprite.texture
	_base_ship_material = sprite.material
	var ship_size := _intact_ship_texture.get_size() * ship_scale
	combat.configure(damage_profile, ship_size, 1.0)
	combat.configure_damage_art(null, null, hull_burn_texture, Rect2())
	combat.parts.part_changed.connect(_update_sail_art)
	combat.parts.part_changed.connect(_on_part_changed_audio)
	combat.sunk.connect(_on_sunk)
	_sync_part_conditions()

	combat.position.y = waterline_submerge - art_keel_y * ship_scale
	var collider := $CollisionShape2D as CollisionShape2D
	var shape := RectangleShape2D.new()
	shape.size = ship_size
	collider.shape = shape
	collider.position.y = combat.position.y
	_weapon.configure_turrets(combat.get_node("Hitboxes/hit_cannon") as CollisionShape2D)
	_lanes = get_node_or_null(lanes_path) as Lanes
	var water_y := art_keel_y - waterline_submerge / ship_scale
	_wake.configure(_lanes, Vector2(-27.0, water_y - 6.0), Vector2(27.0, water_y))
	sprite.add_child(_wake)
	_update_sail_art(ShipParts.Part.SAIL, combat.parts.hp(ShipParts.Part.SAIL),
		combat.parts.condition(ShipParts.Part.SAIL))
	if _lanes != null:
		combat.lane_index = maxi(_lanes.lane_index_at_bottom_y(global_position.y), 0)
		_lanes.register_ship(combat)
		_apply_lane_pose()


func enable_part_break_audio() -> void:
	_sync_part_conditions()
	_part_break_audio_enabled = true


func _sync_part_conditions() -> void:
	_part_conditions.clear()
	for part in ShipParts.STANDARD_PARTS:
		_part_conditions.append(combat.parts.condition(part))


func _on_part_changed_audio(part: ShipParts.Part, _hp: float, condition: ShipParts.Condition) -> void:
	if part < 0 or part >= _part_conditions.size():
		return
	var previous := _part_conditions[part]
	_part_conditions[part] = condition
	if not _part_break_audio_enabled or not combat.targetable:
		return
	if previous != ShipParts.Condition.DESTROYED and condition == ShipParts.Condition.DESTROYED:
		var variant := 0 if part == ShipParts.Part.SAIL else (2 if part in [ShipParts.Part.CANNON, ShipParts.Part.RAM] else 1)
		GameAudio.play(&"player_part_destroyed", variant)


func _update_sail_art(part: ShipParts.Part, _hp: float, condition: ShipParts.Condition) -> void:
	if part != ShipParts.Part.SAIL:
		return
	_sail_condition = condition
	var texture := _intact_ship_texture
	if condition == ShipParts.Condition.DAMAGED and torn_ship_texture != null:
		texture = torn_ship_texture
	elif condition == ShipParts.Condition.DESTROYED and ruined_ship_texture != null:
		texture = ruined_ship_texture
	var sprite := combat.visual_sprite()
	sprite.material = _base_ship_material
	var frame := texture as AtlasTexture
	if frame != null and frame.atlas == SAIL_ART and frame.region.size == SAIL_FRAME_SIZE:
		_uses_sail_grid = true
		var grid := _get_sail_grid()
		var rows: Array = grid[clampi(condition, 0, grid.size() - 1)]
		sprite.texture = rows[_wind_frame % rows.size()]
	else:
		_uses_sail_grid = false
		sprite.texture = texture


static func _get_sail_grid() -> Array:
	if not _sail_grid.is_empty():
		return _sail_grid
	var cols := maxi(1, int(SAIL_ART.get_width() / SAIL_FRAME_SIZE.x))
	var rows := maxi(1, int(SAIL_ART.get_height() / SAIL_FRAME_SIZE.y))
	for col in range(cols):
		var col_frames: Array[AtlasTexture] = []
		for row in range(rows):
			var atlas := AtlasTexture.new()
			atlas.atlas = SAIL_ART
			atlas.region = Rect2(Vector2(col * SAIL_FRAME_SIZE.x, row * SAIL_FRAME_SIZE.y), SAIL_FRAME_SIZE)
			atlas.filter_clip = true
			col_frames.append(atlas)
		_sail_grid.append(col_frames)
	return _sail_grid


func _process(delta: float) -> void:
	var direction := 0.0
	if _gate_tween != null and _gate_tween.is_running():
		direction = _gate_rowing_direction
	elif not controls_locked:
		direction = signf(velocity.x)
		if is_zero_approx(direction) and (is_switching() or not is_zero_approx(velocity.y)):
			direction = 1.0
	_oars.update_stroke(delta, direction)
	var underway := not is_zero_approx(direction)
	if underway:
		_wake.transform = Transform2D(Vector2(-direction, 0.0), Vector2.DOWN, Vector2.ZERO)
	var speed := maxf(absf(velocity.x), move_speed * 0.5) if underway else 0.0
	_wake.update_motion(delta, speed, move_speed, 0.4)
	if _uses_sail_grid:
		var grid := _get_sail_grid()
		var rows: Array = grid[clampi(_sail_condition, 0, grid.size() - 1)]
		if rows.size() > 1:
			var target_rate := SAIL_MOVE_FPS if underway else SAIL_IDLE_FPS
			_wind_rate = move_toward(_wind_rate, target_rate, delta * 12.0)
			_wind_phase = fposmod(_wind_phase + delta * _wind_rate, float(rows.size()))
			var next_frame := int(floor(_wind_phase)) % rows.size()
			if next_frame != _wind_frame:
				_wind_frame = next_frame
				combat.visual_sprite().texture = rows[_wind_frame]


func _physics_process(delta: float) -> void:
	if controls_locked:
		return
	_update_recoil(delta)
	_update_repair(delta)
	var speed := move_speed * combat.parts.speed_multiplier()
	if _lanes == null:
		velocity = Vector2(Input.get_axis("move_left", "move_right"), Input.get_axis("move_up", "move_down")) * speed
		move_and_slide()
		return

	if not is_switching():
		if action_just_pressed(&"move_up"):
			try_change_lane(lane_index - 1)
		elif action_just_pressed(&"move_down"):
			try_change_lane(lane_index + 1)

	velocity = Vector2.ZERO
	var finished_switch := false
	if is_switching():
		_switch_remaining = maxf(0.0, _switch_remaining - delta)
		if is_zero_approx(_switch_remaining):
			combat.previous_lane = -1
			finished_switch = true
	if not is_switching():
		velocity.x = Input.get_axis("move_left", "move_right") * speed
		move_and_slide()
	_apply_lane_pose()
	if finished_switch:
		lane_change_finished.emit()


func try_change_lane(index: int) -> bool:
	lane_change_fail_reason = ""
	if _lanes == null or controls_locked or not combat.targetable or is_switching():
		return false
	if index != _lanes.clamp_lane_index(index) or index == lane_index:
		return false
	var multiplier := combat.parts.lane_switch_multiplier()
	if is_inf(multiplier):
		lane_change_fail_reason = "舵已破坏"
		return false
	_switch_from = _lanes.lane_bottom_y(lane_index) - _lanes.lane_bottom_y(index)
	_switch_duration = maxf(lane_switch_time * multiplier, 0.01)
	_switch_remaining = _switch_duration
	combat.previous_lane = lane_index
	combat.lane_index = index
	_apply_lane_pose()
	return true


func is_switching() -> bool:
	return combat.previous_lane >= 0


func current_lane() -> int:
	return lane_index


func muzzle_position(_heading: float = 1.0) -> Vector2:
	return _weapon.muzzle_global()


func add_recoil(heading_x: float, amount: float = 1.0) -> void:
	var next := minf(recoil_max, _recoil + amount)
	move_and_collide(Vector2(-heading_x * recoil_impulse * (next - _recoil), 0.0))
	_recoil_start = next
	_recoil = next
	_recoil_elapsed = 0.0
	_apply_lane_pose()


func _update_recoil(delta: float) -> void:
	if _recoil <= 0.0:
		return
	_recoil_elapsed += delta
	var remaining := 1.0 - clampf(_recoil_elapsed / maxf(recoil_recover_time, 0.001), 0.0, 1.0)
	_recoil = _recoil_start * pow(remaining, recoil_recover_power)


func _apply_lane_pose() -> void:
	if _lanes == null:
		return
	var draw_lane := lane_index
	if is_switching():
		var progress := 1.0 - _switch_remaining / _switch_duration
		lane_offset_y = _switch_from * (1.0 - smoothstep(0.0, 1.0, progress))
		draw_lane = maxi(combat.previous_lane, lane_index)
		combat.rotation_degrees = 0.0
	else:
		lane_offset_y = recoil_sink * _recoil
		combat.rotation_degrees = -recoil_pitch * _recoil
	z_index = _lanes.content_z(draw_lane)
	global_position.y = _lanes.lane_bottom_y(lane_index) + lane_offset_y


func _update_repair(delta: float) -> void:
	for part in ShipParts.STANDARD_PARTS:
		var full := combat.parts.max_hp(part)
		var condition := combat.parts.condition(part)
		if condition == ShipParts.Condition.NORMAL:
			continue
		var discount := repair_discount_destroyed if condition == ShipParts.Condition.DESTROYED else repair_discount_broken
		combat.parts.repair_toward(part, full * repair_base_rate * discount * delta / 100.0, full * max_repair_ratio)


func _on_sunk() -> void:
	lock_controls()
	$CollisionShape2D.set_deferred("disabled", true)
	_weapon.hide()
	_sink_tween = combat.play_sinking()
	sunk.emit(self)


func lock_controls() -> void:
	controls_locked = true
	velocity = Vector2.ZERO
	if _gate_tween != null:
		_gate_tween.kill()
	_weapon.get_node("Preview").hide()


func unlock_after_boarding() -> void:
	controls_locked = false
	_boarding_release_frame = Engine.get_physics_frames()


func action_just_pressed(action: StringName) -> bool:
	# release 清掉按住状态，输入边沿还可能留在当前或下一物理帧。
	return Input.is_action_just_pressed(action) and (Engine.get_physics_frames() > _boarding_release_frame + 1
		or Input.is_action_pressed(action))


func sail_from_gate(lane: int, berth: Vector2, passage: Vector2, approach: Vector2, duration: float) -> void:
	lock_controls()
	combat.targetable = false
	$CollisionShape2D.set_deferred("disabled", true)
	if _sink_tween != null:
		_sink_tween.kill()
	if combat.parts.is_sunk():
		for part in ShipParts.STANDARD_PARTS:
			combat.parts.set_hp(part, combat.parts.max_hp(part))
		_sync_part_conditions()
		combat.reset_sinking_pose()
	GameAudio.play(&"player_gate_launch")
	_weapon.show()
	_set_gate_lane(lane)
	global_position = berth
	if duration > 0.0:
		_gate_rowing_direction = 1.0
		_gate_tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
		_gate_tween.tween_property(self, "global_position", passage, duration * 0.67)
		_gate_tween.tween_property(self, "global_position", approach, duration * 0.33)
		await _gate_tween.finished
	else:
		global_position = approach
	combat.targetable = true
	controls_locked = false
	$CollisionShape2D.set_deferred("disabled", false)


func sail_back_to_gate(lane: int, approach: Vector2, passage: Vector2, berth: Vector2, duration: float) -> void:
	combat.targetable = false
	if duration <= 0.0:
		return
	# Keep the nearer lane's draw order through the crossing, just like player lane changes.
	z_index = maxi(z_index, _lanes.content_z(lane))
	_gate_rowing_direction = -1.0
	_gate_tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	var lane_entry := Vector2(maxf(global_position.x, approach.x), approach.y)
	_gate_tween.tween_property(self, "global_position", lane_entry, duration * 0.35)
	_gate_tween.tween_callback(_set_gate_lane.bind(lane))
	_gate_tween.tween_property(self, "global_position", approach, duration * 0.28)
	_gate_tween.tween_property(self, "global_position", passage, duration * 0.17)
	_gate_tween.tween_property(self, "global_position", berth, duration * 0.20)


func _set_gate_lane(lane: int) -> void:
	combat.previous_lane = -1
	combat.lane_index = lane
	_switch_remaining = 0.0
	_recoil = 0.0
	_apply_lane_pose()
