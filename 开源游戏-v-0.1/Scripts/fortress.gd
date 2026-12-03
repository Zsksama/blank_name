class_name Fortress
extends Node2D

const GATE_MASK_SHADER := preload("res://Scripts/fort_gate_mask.gdshader")
const GATE_CUTOUT := preload("res://Assets/Art/Environment/fort_gate_cutout.png")

@export var damage_textures: Array[AtlasTexture]

var damage_tier := 0
var gate_open_amount := 0.0
var hit_sections: Array[Rect2] = []
var _lane_fronts := PackedFloat32Array()
var _lanes: Lanes
var _gate_mask_material: ShaderMaterial
var _gate_tween: Tween

@onready var watchtower: Watchtower = $Watchtower
@onready var _visual: FortWall = $FortVisual
@onready var _surf: Node2D = get_node_or_null("FortSurf")
@onready var _gate: Node2D = get_node_or_null("FortGate")


func _ready() -> void:
	_ensure_gate_mask_material()


func _ensure_gate_mask_material() -> void:
	if _visual == null or _gate_mask_material != null:
		return
	_gate_mask_material = ShaderMaterial.new()
	_gate_mask_material.shader = GATE_MASK_SHADER
	_gate_mask_material.set_shader_parameter(&"gate_cutout", GATE_CUTOUT)
	_gate_mask_material.set_shader_parameter(&"gate_open", 1.0 if (damage_tier >= 3 or gate_open_amount > 0.001) else 0.0)
	_visual.material = _gate_mask_material


func fit_to_lanes(lanes: Lanes) -> void:
	_lanes = lanes
	_visual.fit_height(lanes.sea_bottom)
	_ensure_gate_mask_material()
	if _surf != null:
		_surf.configure(self, lanes)
	if _gate != null:
		_gate.configure(self, lanes)


func set_weather_tint(tint: Color) -> void:
	_visual.self_modulate = tint
	if _surf != null:
		_surf.set_weather(tint)
	if _gate != null:
		_gate.set_weather_tint(tint)


func set_weather_surf(tint: Color, wave_amplitude: float, wave_speed: float) -> void:
	_visual.self_modulate = tint
	if _surf != null:
		_surf.set_weather(tint, wave_amplitude, wave_speed)
	if _gate != null:
		_gate.set_weather_tint(tint)


func set_gate_open(amount: float) -> void:
	gate_open_amount = 1.0 if damage_tier >= 3 else clampf(amount, 0.0, 1.0)
	_ensure_gate_mask_material()
	if _gate_mask_material != null:
		var cut_active := 1.0 if (damage_tier >= 3 or gate_open_amount > 0.001) else 0.0
		_gate_mask_material.set_shader_parameter(&"gate_open", cut_active)
	if _gate != null:
		_gate.set_open_amount(gate_open_amount)


func open_water_gate(duration: float = 0.28) -> void:
	if _gate_tween != null:
		_gate_tween.kill()
	if duration <= 0.0 or damage_tier >= 3:
		set_gate_open(1.0)
		return
	_gate_tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_gate_tween.tween_method(set_gate_open, gate_open_amount, 1.0, duration).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)


func close_water_gate(duration: float = 0.36) -> void:
	if damage_tier >= 3:
		set_gate_open(1.0)
		return
	if _gate_tween != null:
		_gate_tween.kill()
	if duration <= 0.0:
		set_gate_open(0.0)
		return
	_gate_tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_gate_tween.tween_method(set_gate_open, gate_open_amount, 0.0, duration).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)


func art_bounds() -> Rect2:
	return _visual.global_transform * _visual.art_rect()


func gate_entrance() -> Vector2:
	return _visual.to_global(_visual.art_point(FortWall.GATE_SILL))


func target_x(lane: int) -> float:
	return _lane_fronts[lane]


func cannon_mount(lane: int, slot: int) -> Vector2:
	var points := FortWall.CANNON_POINTS
	var index := floori((lane + 0.5) * points.size() / _lanes.lane_count)
	var muzzle: Vector2 = points[index] + Vector2(-2.0, -7.0) * slot
	return _visual.transform * _visual.art_point(muzzle)


func show_damage(tier: int) -> void:
	if damage_tier == tier and not hit_sections.is_empty():
		return
	damage_tier = tier
	_visual.texture = damage_textures[tier]
	if _gate != null:
		_gate.set_damage_tier(tier)
	if tier >= 3:
		if _gate_tween != null:
			_gate_tween.kill()
		set_gate_open(1.0)
	else:
		set_gate_open(gate_open_amount)
	hit_sections.assign(_visual.hit_sections())
	_lane_fronts.resize(_lanes.lane_count)
	var outer_edge := art_bounds().end.x
	for lane in range(_lanes.lane_count):
		var y := _lanes.to_global(Vector2(0.0, _lanes.lane_center_y(lane))).y
		_lane_fronts[lane] = outer_edge
		for section in hit_sections:
			if section.position.y <= y and y < section.end.y:
				_lane_fronts[lane] = section.end.x
				break
