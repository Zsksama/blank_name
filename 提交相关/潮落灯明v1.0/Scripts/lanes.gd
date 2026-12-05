class_name Lanes
extends Node2D

signal water_impact(lane: int, point: Vector2)

@export_range(1, 12, 1) var lane_count: int = 5
@export var sea_left: float = 60.0
@export var sea_right: float = 1280.0
@export var sea_top: float = 144.0
@export var sea_bottom: float = 720.0
@export var water_color := Color(0.10, 0.54, 0.73)
@export_range(0.0, 1.0, 0.01) var water_alpha: float = 0.85:
	set(value):
		water_alpha = clampf(value, 0.0, 1.0)
		if sea != null:
			sea.set_water_alpha(water_alpha)

const FIRST_LANE_Z := 10
const LANE_Z_STEP := 4

class Blast extends Node2D:
	var radius: float

	func _draw() -> void:
		draw_circle(Vector2.ZERO, radius, Color(0.98, 0.48, 0.18, 0.25))
		draw_arc(Vector2.ZERO, radius, 0.0, TAU, 40, Color(1.0, 0.79, 0.4, 0.85), 3.0, true)


class WreckDebris extends Node2D:
	const LIFETIME := 2.5
	const PIECE_TEXTURES: Array[Texture2D] = [
		preload("res://Assets/Art/Effects/wreck_planks.png"),
		preload("res://Assets/Art/Effects/wreck_sail.png"),
		preload("res://Assets/Art/Effects/wreck_hull_piece.png"),
	]

	var lanes: Lanes
	var lane: int
	var _age := 0.0
	var _pieces: Array[Dictionary] = []

	func _ready() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var rng := RandomNumberGenerator.new()
		rng.seed = int(absf(position.x) * 37.0) + lane * 131 + 17
		var order := [0, 1, 2]
		if rng.randf() < 0.5:
			order = [2, 1, 0]
		var base_offsets := [-24.0, 0.0, 25.0]
		for i in range(3):
			_pieces.append({
				"tex": PIECE_TEXTURES[order[i]],
				"dx": base_offsets[i] + rng.randf_range(-4.0, 4.0),
				"vx": (i - 1) * rng.randf_range(4.5, 8.5),
				"push_vx": 0.0,
				"phase": rng.randf_range(0.0, TAU),
				"flip": rng.randf() < 0.5,
				"scale": rng.randf_range(0.84, 1.02),
				"sink_bias": rng.randf_range(-1.5, 2.5),
				"y_offset": 0.0,
				"tilt": 0.0,
			})

	func _process(delta: float) -> void:
		_age += delta
		if _age >= LIFETIME:
			queue_free()
			return
		var fade := smoothstep(0.55, LIFETIME, _age)
		position.x += delta * 5.5
		var base_y := lanes.sea.surface_y(lane, position.x) - 3.0 + fade * 6.0
		position.y = base_y
		for piece in _pieces:
			piece.push_vx = move_toward(piece.push_vx, 0.0, delta * 36.0)
			piece.dx += (piece.vx * (1.0 - fade * 0.65) + piece.push_vx) * delta
			var world_x := position.x + float(piece.dx)
			# Passing ships gently nudge floating wreckage aside without being blocked.
			for ship in lanes._ships:
				if not is_instance_valid(ship) or not ship.targetable or ship.lane_index != lane:
					continue
				var ship_x := lanes.to_local(ship.global_position).x
				var dist := world_x - ship_x
				var reach := ship.navigation_width * 0.52 + 12.0
				if absf(dist) < reach:
					var push_dir := -1.0 if dist < 0.0 else 1.0
					piece.push_vx = clampf(piece.push_vx + push_dir * 42.0 * delta, -42.0, 42.0)
			var y_here := lanes.sea.surface_y(lane, world_x)
			var y_left := lanes.sea.surface_y(lane, world_x - 14.0)
			var y_right := lanes.sea.surface_y(lane, world_x + 14.0)
			var bob := sin(_age * 3.1 + float(piece.phase)) * 1.4
			piece.y_offset = (y_here - base_y) + bob + fade * (4.0 + float(piece.sink_bias))
			piece.tilt = clampf(atan2(y_right - y_left, 28.0) + sin(_age * 2.4 + float(piece.phase)) * 0.09, -0.35, 0.35)
		modulate.a = 1.0 - fade
		material = lanes.water_effect_material
		queue_redraw()

	func _draw() -> void:
		var fade := smoothstep(0.55, LIFETIME, _age)
		for piece in _pieces:
			var tex: Texture2D = piece.tex
			if tex == null:
				continue
			var sz := tex.get_size() * float(piece.scale)
			var center := Vector2(float(piece.dx), float(piece.y_offset))
			# Subtle foaming water ripple at the submerged rim
			var foam_w := sz.x * 0.54
			var foam_a := (1.0 - fade) * 0.34
			draw_line(center + Vector2(-foam_w, 2.5), center + Vector2(foam_w, 2.5), Color(0.84, 0.96, 1.0, foam_a), 2.0, true)
			var sx := -1.0 if piece.flip else 1.0
			draw_set_transform(center, float(piece.tilt), Vector2(sx, 1.0))
			draw_texture_rect(tex, Rect2(-sz.x * 0.5, -sz.y * 0.72, sz.x, sz.y), false)
		draw_set_transform(Vector2.ZERO)


var water_effect_material: ShaderMaterial
var _ships: Array[ShipCombat] = []
@onready var sea: SeaSurface = get_node_or_null("SeaSurface")


func _ready() -> void:
	add_to_group("battle_lanes")
	rebuild()


func rebuild() -> void:
	if sea == null:
		sea = SeaSurface.new()
		sea.name = "SeaSurface"
		add_child(sea)
	sea.rebuild(self)


func splash_at(lane: int, x: float, boarding_impact := false, from_player := false,
	strength := 1.0, surface_offset := 0.0) -> void:
	if x < sea_left or x > sea_right or lane < 0 or lane >= lane_count:
		return
	if not boarding_impact:
		water_impact.emit(lane, to_global(Vector2(x, lane_bottom_y(lane) + surface_offset)))
		if from_player:
			GameAudio.play(&"player_shell_splash")
	sea.impact(lane, x, boarding_impact, strength, surface_offset)


func blast_at(lane: int, point: Vector2, radius: float) -> void:
	var blast := Blast.new()
	blast.radius = radius
	blast.position = to_local(point)
	blast.z_index = content_z(lane)
	blast.scale = Vector2.ONE * 0.15
	add_child(blast)
	var tween := blast.create_tween().set_parallel()
	tween.tween_property(blast, "scale", Vector2.ONE, 0.28)
	tween.tween_property(blast, "modulate:a", 0.0, 0.28).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.chain().tween_callback(blast.queue_free)


func content_z(index: int) -> int:
	return FIRST_LANE_Z + clamp_lane_index(index) * LANE_Z_STEP + 1


func lane_height() -> float:
	return (sea_bottom - sea_top) / float(maxi(lane_count, 1))


func lane_center_y(index: int) -> float:
	return sea_top + lane_height() * (float(index) + 0.5)


func lane_index_at_y(y: float) -> int:
	if y < sea_top or y > sea_bottom:
		return -1
	return clamp_lane_index(floori((y - sea_top) / lane_height()))


## 船底与本道下一条海平面相贴。
func lane_bottom_y(index: int) -> float:
	return sea_top + lane_height() * (float(clamp_lane_index(index)) + 1.0)


func lane_index_at_bottom_y(y: float) -> int:
	if y < sea_top or y > sea_bottom:
		return -1
	return clamp_lane_index(ceili((y - sea_top) / lane_height() - 0.00001) - 1)


func clamp_lane_index(index: int) -> int:
	return clampi(index, 0, maxi(lane_count, 1) - 1)



func register_ship(ship: ShipCombat) -> void:
	_ships.append(ship)
	ship.tree_exiting.connect(func(): _ships.erase(ship), CONNECT_ONE_SHOT)
	sea.register_ship(ship)
	if ship.team == ShipCombat.Team.ENEMY:
		ship.sunk.connect(_show_wreck.bind(ship), CONNECT_ONE_SHOT)
	ship.struck.connect(func(part: ShipParts.Part, point: Vector2, hp_loss: float):
		sea.ship_hit(ship.lane_index, point, part)
		if hp_loss >= 0.05:
			var text := "-%d" % roundi(hp_loss) if is_equal_approx(hp_loss, roundf(hp_loss)) else "-%.1f" % hp_loss
			var tint := Color("#ff948c") if ship.team == ShipCombat.Team.ALLY else Color("#ffe5aa")
			DamageFloat.caption(self, point + Vector2.UP * 20.0, text, tint, 16)
	)


func _show_wreck(ship: ShipCombat) -> void:
	var debris := WreckDebris.new()
	debris.name = "WreckDebris"
	debris.lanes = self
	debris.lane = ship.lane_index
	var x := to_local(ship.aim_point()).x
	debris.position = Vector2(x, sea.surface_y(debris.lane, x) - 3.0)
	debris.z_index = content_z(debris.lane) - 1
	debris.material = water_effect_material
	add_child(debris)


func targets_in_lane(index: int, team: ShipCombat.Team) -> Array[ShipCombat]:
	var targets: Array[ShipCombat] = []
	for ship in _ships:
		if ship.targetable and ship.lane_index == index and ship.team != team:
			targets.append(ship)
	return targets


func has_space(
	index: int, x: float, width: float, min_gap: float,
	ignore: ShipCombat = null, margin: float = 0.0
) -> bool:
	if index != clamp_lane_index(index):
		return false
	for other in _ships:
		if other == ignore or not other.occupies_lane(index):
			continue
		var separation := _ship_spacing(width, min_gap, other)
		if absf(other.global_position.x - x) < maxf(separation, margin):
			return false
	return true


func _ship_spacing(width: float, min_gap: float, other: ShipCombat) -> float:
	return maxf((width + other.navigation_width) * 0.5, maxf(min_gap, other.min_gap))


func friendly_neighbors(ship: ShipCombat) -> Array[ShipCombat]:
	var ahead: ShipCombat
	var behind: ShipCombat
	var x := ship.global_position.x
	for other in _ships:
		if other == ship or other.team != ship.team or not other.occupies_lane(ship.lane_index):
			continue
		var other_x := other.global_position.x
		if other_x < x or (other_x == x and other.get_instance_id() < ship.get_instance_id()):
			if ahead == null or other_x > ahead.global_position.x:
				ahead = other
		elif behind == null or other_x < behind.global_position.x:
			behind = other
	return [ahead, behind]


func friendly_ahead(ship: ShipCombat) -> Array[ShipCombat]:
	var ahead: Array[ShipCombat] = []
	var x := ship.global_position.x
	for other in _ships:
		if other == ship or other.team != ship.team or not other.occupies_lane(ship.lane_index):
			continue
		var other_x := other.global_position.x
		if other_x < x or (other_x == x and other.get_instance_id() < ship.get_instance_id()):
			ahead.append(other)
	ahead.sort_custom(func(a: ShipCombat, b: ShipCombat) -> bool:
		if a.global_position.x != b.global_position.x:
			return a.global_position.x > b.global_position.x
		return a.get_instance_id() > b.get_instance_id())
	return ahead
