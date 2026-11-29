extends RefCounted
## BattleResult and BattleStart retain the fields documented in development.md.

signal changed
signal settled(entry: Dictionary)

const Rules := preload("res://Scripts/Management/management_rules.gd")

var _state: Dictionary
var _stage := Rules.Stage.BATTLE
var _selection := ""
var _stage_had_activity := false
var _forge_batch: Array[String] = []
## 本轮已经完成的铸造次数，用于成本翻倍；每轮（每次 enter_rest）重置。
var _forge_crafts := 0
var _battle_start: Dictionary
var _auto_fort_repair := 0
var _ledger: Array[Dictionary] = []


func _init(difficulty: String = "normal", first_battle_id: int = 1, opening_ammo: Dictionary = {}) -> void:
	first_battle_id = maxi(1, first_battle_id)
	if not Rules.DIFFICULTIES.has(difficulty):
		difficulty = "normal"
	var settings: Dictionary = Rules.DIFFICULTIES[difficulty]
	_state = Rules.INITIAL_STOCK.duplicate(true)
	for kind in _state.ammo:
		if opening_ammo.has(kind):
			_state.ammo[kind] = maxi(0, int(opening_ammo[kind]))
	_state.merge({
		"battle_id": first_battle_id - 1, "day": 0, "difficulty": difficulty,
		"light": settings.light, "defeats_left": settings.defeats_left,
		"ship_level": 1, "ship_hp": Rules.ship_caps(1),
		"fort_level": 1, "fort_hp": Rules.fort_cap(1),
	})
	_battle_start = _make_battle_start(first_battle_id)


func is_resting() -> bool:
	return _battle_start.is_empty()


func get_stage() -> Rules.Stage:
	return _stage


func get_state() -> Dictionary:
	return _state.duplicate(true)


func get_selection() -> String:
	return _selection


func get_ledger() -> Array[Dictionary]:
	return _ledger.duplicate(true)


func select(event: String, choice: String) -> bool:
	if _stage not in [Rules.Stage.REGULAR, Rules.Stage.UPGRADE] or Rules.STAGE_IDS[_stage] != event:
		return false
	if not Rules.option_available(event, choice, _state):
		return false
	if _selection != choice:
		_selection = choice
		changed.emit()
	return true


func can_advance() -> bool:
	match _stage:
		Rules.Stage.STORY, Rules.Stage.REPAIR:
			return true
		Rules.Stage.REGULAR:
			return not _selection.is_empty()
		Rules.Stage.FORGE:
			return not is_forging()
		Rules.Stage.UPGRADE:
			return Rules.option_available("upgrade", _selection, _state)
	return false


func advance_stage() -> bool:
	if not can_advance():
		return false

	var before := _state.duplicate(true)
	var title := ""
	var details := {}
	match _stage:
		Rules.Stage.STORY:
			var card := Rules.season_for(_state.battle_id)
			title = card.title
			Rules.add_resources(_state, card.reward)
		Rules.Stage.REGULAR:
			var option := Rules.option("regular", _selection)
			title = option.title
			var bonus_delta := Rules.apply_regular(_state, option)
			if not bonus_delta.is_empty():
				details.bonus_delta = bonus_delta
		Rules.Stage.REPAIR:
			if not _stage_had_activity:
				title = "暂缓修理"
		Rules.Stage.FORGE:
			if not _stage_had_activity:
				title = "暂缓铸造"
		Rules.Stage.UPGRADE:
			var option := Rules.option("upgrade", _selection)
			title = option.title
			Rules.apply_upgrade(_state, option)

	var stage := _stage
	_stage = (_stage + 1) as Rules.Stage
	if _stage != Rules.Stage.COMPLETE:
		_selection = "skip" if _stage == Rules.Stage.UPGRADE else ""
	_stage_had_activity = false
	_publish(stage, title, before, details)
	return true


func repair(target: String) -> bool:
	if _stage != Rules.Stage.REPAIR or _state.materials < Rules.REPAIR_COST:
		return false
	var delta := Rules.repair_delta(_state, target)
	if delta.is_empty():
		return false

	var before := _state.duplicate(true)
	_state.materials -= Rules.REPAIR_COST
	_state.fort_hp += delta.get("fort_hp", 0)
	for part in delta.get("ship_hp", {}):
		_state.ship_hp[part] += delta.ship_hp[part]
	_stage_had_activity = true
	_publish(_stage, "修理战船" if target == "ship" else "修理碉堡", before)
	return true


## 本次铸造要花的材料：每种基础成本 × 2^本轮已铸造次数。
func forge_cost(kinds: Array[String]) -> int:
	return kinds.size() * Rules.FORGE_COST * int(pow(Rules.FORGE_COST_GROWTH, _forge_crafts))


func forge_crafts() -> int:
	return _forge_crafts


func is_forging() -> bool:
	return not _forge_batch.is_empty()


func begin_forge(kinds: Array[String]) -> bool:
	if _stage != Rules.Stage.FORGE or is_forging() or kinds.is_empty():
		return false
	if _state.materials < forge_cost(kinds):
		return false
	var seen := {}
	for kind in kinds:
		if not Rules.FORGE_BASE_AMMO.has(kind) or seen.has(kind):
			return false
		seen[kind] = true
	_forge_batch = kinds.duplicate()
	changed.emit()
	return true


func finish_forge(position: float) -> bool:
	if not is_forging() or not is_finite(position) or position < 0.0 or position > 1.0:
		return false

	var before := _state.duplicate(true)
	var bonus := Rules.forge_bonus_percent(position)
	_state.materials -= forge_cost(_forge_batch)
	for kind in _forge_batch:
		var base: int = Rules.FORGE_BASE_AMMO[kind]
		_state.ammo[kind] += floori(base * (1.0 + bonus / 100.0))
	_forge_batch.clear()
	_forge_crafts += 1
	_stage_had_activity = true
	_publish(_stage, "铸造弹药", before, {"bonus_percent": bonus})
	return true


## Locks the settled shipment for the next battle and for retries.
func start_battle() -> Dictionary:
	if _stage != Rules.Stage.COMPLETE:
		return {}

	var battle_id: int = _state.battle_id + 1
	_auto_fort_repair = Rules.auto_fort_repair(_state, battle_id)
	_state.fort_hp += _auto_fort_repair
	_battle_start = _make_battle_start(battle_id)
	_stage = Rules.Stage.BATTLE
	var snapshot := _battle_start.duplicate(true)
	changed.emit()
	return snapshot


## On a new session, returns the opening battle. During rest there is no retry point.
func retry_battle() -> Dictionary:
	return _battle_start.duplicate(true)


## Accepts the confirmed result of the outstanding battle exactly once.
func enter_rest(result: Dictionary) -> bool:
	if not _is_valid_result(result):
		return false

	var before := _state.duplicate(true)
	for key in ["light", "defeats_left", "fort_hp"]:
		_state[key] = result[key]
	for group in ["ammo", "ship_hp"]:
		for key in _state[group]:
			_state[group][key] = result[group][key]
	_state.battle_id = result.battle_id
	_state.day += 1
	_forge_crafts = 0
	_ledger.append({
		"battle_id": result.battle_id, "day": _state.day, "won": result.won,
		"battle_delta": Rules.changes_between(before, _state), "auto_fort_repair": _auto_fort_repair,
		"items": [],
	})
	_auto_fort_repair = 0
	_battle_start.clear()
	_stage = Rules.Stage.STORY
	_selection = ""
	changed.emit()
	return true


func _publish(stage: Rules.Stage, title: String, before: Dictionary, details: Dictionary = {}) -> void:
	var entry := {}
	if not title.is_empty():
		entry = {"stage": Rules.STAGE_IDS[stage], "title": title, "delta": Rules.changes_between(before, _state)}
		entry.merge(details)
		_ledger.back().items.append(entry)
	changed.emit()
	if not entry.is_empty():
		settled.emit(entry.duplicate(true))


func _make_battle_start(battle_id: int) -> Dictionary:
	return {
		"battle_id": battle_id, "difficulty": _state.difficulty, "light": _state.light,
		"ammo": _state.ammo.duplicate(), "ship_level": _state.ship_level, "ship_hp": _state.ship_hp.duplicate(),
		"fort_level": _state.fort_level, "fort_hp": _state.fort_hp, "defeats_left": _state.defeats_left,
	}


func _is_valid_result(result: Dictionary) -> bool:
	if is_resting() or typeof(result.get("battle_id")) != TYPE_INT:
		return false
	if result.battle_id != _battle_start.battle_id or typeof(result.get("won")) != TYPE_BOOL:
		return false
	if not _valid_amount(result.get("light"), 100) or not _valid_amount(result.get("defeats_left")):
		return false
	if not _valid_amount(result.get("fort_hp"), Rules.fort_cap(_battle_start.fort_level)):
		return false
	if typeof(result.get("ammo")) != TYPE_DICTIONARY or typeof(result.get("ship_hp")) != TYPE_DICTIONARY:
		return false
	for kind in Rules.AMMO_NAMES:
		if not _valid_amount(result.ammo.get(kind)):
			return false
	var caps := Rules.ship_caps(_battle_start.ship_level)
	for part in caps:
		if not _valid_amount(result.ship_hp.get(part), caps[part]):
			return false
	return true


func _valid_amount(value: Variant, maximum: int = 9223372036854775807) -> bool:
	return typeof(value) == TYPE_INT and value >= 0 and value <= maximum
