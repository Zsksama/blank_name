class_name ShipParts
extends RefCounted

signal part_changed(part: Part, hp: float, condition: Condition)
signal part_destroyed(part: Part)
signal parts_destroyed_by_player(parts: Array[Part])

## CANNON 保留为现有资源与脚本中的技术字段，显示名为「火器与弓手」。
enum Part { SAIL, HULL, CANNON, RUDDER, RAM, SECOND_SAIL }
enum Condition { NORMAL, DAMAGED, DESTROYED }
enum Ammo { SOLID, ANTI_SAIL, EXPLOSIVE }

const PART_NAMES := ["帆", "舰体", "火器与弓手", "舵", "撞角", "后帆"]
const STANDARD_PARTS := [Part.SAIL, Part.HULL, Part.CANNON, Part.RUDDER, Part.RAM]
const DAMAGE_THRESHOLD := 0.75
const DESTROYED_THRESHOLD := 0.10
const SPEED_MULTIPLIERS := [1.0, 0.85, 0.65]
const LANE_SWITCH_MULTIPLIERS := [1.0, 1.4, INF]
const RAM_DAMAGE_MULTIPLIERS := [1.0, 0.5, 0.0]

var rng := RandomNumberGenerator.new()

var _profile: ShipDamageProfile
var _max_hp: PackedFloat64Array
var _hp: PackedFloat64Array


func _init(profile: ShipDamageProfile) -> void:
	_profile = profile
	_max_hp = profile.max_hp.duplicate()
	_hp = _max_hp.duplicate()


func hp(part: Part) -> float:
	return _hp[part]


func has_part(part: Part) -> bool:
	return part >= 0 and part < _hp.size()


static func is_sail(part: Part) -> bool:
	return part == Part.SAIL or part == Part.SECOND_SAIL


func max_hp(part: Part) -> float:
	return _max_hp[part]


func set_hp(part: Part, amount: float, maximum: float = -1.0) -> void:
	var old_condition := condition(part)
	if maximum >= 0.0:
		_max_hp[part] = maximum
	var bounded := clampf(amount, 0.0, max_hp(part))
	var changed := bounded != _hp[part]
	_hp[part] = bounded
	var new_condition := condition(part)
	var just_destroyed := new_condition == Condition.DESTROYED and old_condition != Condition.DESTROYED
	if changed or new_condition != old_condition:
		part_changed.emit(part, bounded, new_condition)
	if just_destroyed:
		part_destroyed.emit(part)


func repair_toward(part: Part, amount: float, cap: float) -> void:
	if amount <= 0.0 or _hp[part] >= cap:
		return
	set_hp(part, minf(cap, _hp[part] + amount))


func condition(part: Part) -> Condition:
	return _condition_at(part, _hp[part])


func _condition_at(part: Part, amount: float) -> Condition:
	var ratio := amount / maxf(_max_hp[part], 0.001)
	if ratio <= DESTROYED_THRESHOLD:
		return Condition.DESTROYED
	if ratio <= DAMAGE_THRESHOLD:
		return Condition.DAMAGED
	return Condition.NORMAL


func is_sunk() -> bool:
	return _hp[Part.HULL] <= 0.0


func speed_multiplier() -> float:
	var primary: float = SPEED_MULTIPLIERS[condition(Part.SAIL)]
	if not has_part(Part.SECOND_SAIL):
		return primary
	return (primary + SPEED_MULTIPLIERS[condition(Part.SECOND_SAIL)]) * 0.5


func can_fire() -> bool:
	return condition(Part.CANNON) != Condition.DESTROYED


func reload_multiplier() -> float:
	return 1.0 if condition(Part.CANNON) == Condition.NORMAL else 1.3


func advance_reload(remaining: float, delta: float) -> float:
	return maxf(0.0, remaining - delta / reload_multiplier())


func lane_switch_multiplier() -> float:
	return LANE_SWITCH_MULTIPLIERS[condition(Part.RUDDER)]


func ram_damage_multiplier() -> float:
	return RAM_DAMAGE_MULTIPLIERS[condition(Part.RAM)]


func apply_hit(part: Part, ammo: Ammo, damage: float, from_player := false) -> bool:
	if is_sunk() or damage <= 0.0:
		return false

	var previous_hp := _hp.duplicate()
	match part:
		Part.SAIL, Part.SECOND_SAIL:
			_damage(part, damage * _profile.sail_multipliers[ammo])
		Part.HULL:
			var impact := damage * _profile.hull_multipliers[ammo]
			_damage(part, impact)
			_conduct_damage(impact, _profile.hull_conduction_chance, _profile.hull_conduction_scale)
		Part.CANNON:
			var impact := damage * _profile.cannon_multipliers[ammo]
			_damage(part, impact)
			_damage(Part.HULL, impact * _profile.cannon_hull_damage_scale)
			_conduct_damage(impact, _profile.cannon_conduction_chance, _profile.cannon_conduction_scale)
		_:
			return false

	var changed := false
	var destroyed: Array[Part] = []
	for index in range(_hp.size()):
		if _hp[index] != previous_hp[index]:
			changed = true
			var changed_part := index as Part
			var new_condition := condition(changed_part)
			var just_destroyed := new_condition == Condition.DESTROYED \
				and _condition_at(changed_part, previous_hp[index]) != Condition.DESTROYED
			if from_player and just_destroyed:
				destroyed.append(changed_part)
			part_changed.emit(changed_part, _hp[index], new_condition)
			if just_destroyed:
				part_destroyed.emit(changed_part)
	if not destroyed.is_empty():
		parts_destroyed_by_player.emit(destroyed)
	return changed


func _damage(part: Part, damage: float) -> void:
	_hp[part] = maxf(0.0, _hp[part] - maxf(0.0, damage))


func _conduct_damage(impact: float, chance: Vector2, scale: Vector2) -> void:
	if rng.randf() < chance.x:
		_damage(Part.RUDDER, impact * scale.x)
	if rng.randf() < chance.y:
		_damage(Part.RAM, impact * scale.y)
