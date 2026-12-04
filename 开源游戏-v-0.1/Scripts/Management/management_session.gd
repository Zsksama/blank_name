extends RefCounted
## BattleResult and BattleStart retain the fields documented in development.md.

signal changed
signal settled(entry: Dictionary)

const Rules := preload("res://Scripts/Management/management_rules.gd")
const Upgrades := preload("res://Scripts/Management/management_upgrades.gd")
const LEGACY_FORT_HP_SCALE := 2
const LEGACY_RIGGING_CAP_EXTRA := 20
const REPORT_FIELDS := ["enemies_sunk", "parts_destroyed", "boarding_wins"]

var story_enabled := true
var _state: Dictionary
var _stage := Rules.Stage.BATTLE
var _selection := ""
var _stage_had_activity := false
var _forge_batch: Array[String] = []
var _forge_batches_used := 0
var _battle_start: Dictionary
var _pending_defeat: Dictionary
var _battle_time_ms := 0
var _auto_fort_repair := 0
var _ledger: Array[Dictionary] = []
var _fort_breached_this_battle := false
var _fort_notices: Dictionary[StringName, bool] = {}


func _init(
	difficulty: String = "normal", first_battle_id: int = 1, opening_ammo: Dictionary = {},
	cost_multiplier: float = 1.0, enemy_hull_multiplier: float = 1.0
) -> void:
	first_battle_id = maxi(1, first_battle_id)
	if not Rules.DIFFICULTIES.has(difficulty):
		difficulty = "normal"
	var settings: Dictionary = Rules.DIFFICULTIES[difficulty]
	var resolved_cost := Rules.resolve_inferno_multiplier(difficulty, cost_multiplier)
	var resolved_hull := Rules.resolve_inferno_multiplier(difficulty, enemy_hull_multiplier)
	_state = Rules.INITIAL_STOCK.duplicate(true)
	for kind in _state.ammo:
		if opening_ammo.has(kind):
			_state.ammo[kind] = maxi(0, int(opening_ammo[kind]))
	_state.merge({
		"battle_id": first_battle_id - 1, "day": 0, "difficulty": difficulty,
		"cost_multiplier": resolved_cost, "enemy_hull_multiplier": resolved_hull,
		"cost_debt": Rules.empty_cost_debt(), "repair_frac": Rules.empty_repair_frac(),
		"light": settings.light, "defeats_left": settings.defeats_left,
		"ship_level": 1, "ship_hp": Rules.ship_caps(1),
		"fort_level": 1, "fort_hp": Rules.fort_cap(1),
		"upgrade_ranks": {},
	})
	_battle_start = _make_battle_start(first_battle_id)


func is_resting() -> bool:
	return _stage < Rules.Stage.BATTLE


func is_finished() -> bool:
	return _stage == Rules.Stage.FINISHED


func get_ending() -> String:
	if not is_finished():
		return ""
	if not _ledger.back().won:
		return "breach"
	return "vigil" if Rules.light_tier(_state.light).id == "bright" else "dim"


func get_stage() -> Rules.Stage:
	return _stage


func get_state() -> Dictionary:
	return _state.duplicate(true)


func get_selection() -> String:
	return _selection


func get_ledger() -> Array[Dictionary]:
	return _ledger.duplicate(true)


func get_battle_report() -> Dictionary:
	var totals := {"enemies_sunk": 0, "parts_destroyed": 0, "boarding_wins": 0}
	for entry in _ledger:
		var report: Dictionary = entry.battle_report
		for field in REPORT_FIELDS:
			totals[field] += report.get(field, 0)
	return totals


func has_shown_fort_notice(topic: StringName) -> bool:
	return _fort_notices.has(topic)


func record_fort_notice(topic: StringName) -> void:
	_fort_notices[topic] = true


func select(event: String, choice: String) -> bool:
	if _stage != Rules.Stage.REGULAR or event != "regular":
		return false
	if Rules.option(event, choice).is_empty():
		return false
	if _selection != choice:
		_selection = choice
		changed.emit()
	return true


func can_advance() -> bool:
	match _stage:
		Rules.Stage.STORY, Rules.Stage.REPAIR, Rules.Stage.UPGRADE:
			return true
		Rules.Stage.REGULAR:
			return not _selection.is_empty()
		Rules.Stage.FORGE:
			return not is_forging()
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
			title = card.title if story_enabled else "时令补给"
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
			if not _stage_had_activity:
				title = "暂缓升级"

	var stage := _stage
	_stage = (_stage + 1) as Rules.Stage
	_stage_had_activity = false
	_publish(stage, title, before, details)
	return true


func purchase_upgrade(branch: String, rank: int) -> bool:
	if _stage != Rules.Stage.UPGRADE or Upgrades.status(_state, branch, rank) != Upgrades.Status.AVAILABLE:
		return false
	var before := _state.duplicate(true)
	Rules.apply_upgrade(_state, branch, rank, Upgrades.tier(branch, rank))
	_stage_had_activity = true
	var title := "%s · 第 %d 档" % [Upgrades.BRANCHES[branch].title, rank]
	_publish(_stage, title, before)
	return true


func repair(target: String) -> bool:
	var cost := Rules.exact_repair_cost(_state)
	if _stage != Rules.Stage.REPAIR or not Rules.can_afford(_state, "materials", cost):
		return false
	if not Rules.can_repair(_state, target):
		return false

	var before := _state.duplicate(true)
	Rules.charge_cost(_state, "materials", cost)
	Rules.apply_repair(_state, target)
	_stage_had_activity = true
	_publish(_stage, "修理战船" if target == "ship" else "修理碉堡", before)
	return true


func is_forging() -> bool:
	return not _forge_batch.is_empty()


func forge_attempts_left() -> int:
	return Rules.forge_limit(_state) - _forge_batches_used


func begin_forge(kinds: Array[String]) -> bool:
	if _stage != Rules.Stage.FORGE or is_forging() or forge_attempts_left() <= 0 or kinds.is_empty():
		return false
	if not Rules.can_afford(_state, "materials", Rules.exact_forge_batch_cost(_state, kinds.size())):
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
	Rules.charge_cost(_state, "materials", Rules.exact_forge_batch_cost(_state, _forge_batch.size()))
	for kind in _forge_batch:
		_state.ammo[kind] += Rules.forge_yield(_state, kind, bonus)
	_forge_batch.clear()
	_forge_batches_used += 1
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
	_fort_breached_this_battle = false
	_stage = Rules.Stage.BATTLE
	var snapshot := _battle_start.duplicate(true)
	changed.emit()
	return snapshot


## On a new session, returns the opening battle. During rest there is no retry point.
func retry_battle() -> Dictionary:
	return _battle_start.duplicate(true) if _stage == Rules.Stage.BATTLE else {}


func can_retry_defeat() -> bool:
	return _stage == Rules.Stage.DEFEAT


## The result is still pending, so the opening stock and reserves are intact.
func retry_defeat() -> Dictionary:
	if not can_retry_defeat():
		return {}
	_pending_defeat = {}
	_stage = Rules.Stage.BATTLE
	changed.emit()
	return retry_battle()


func can_continue_defeat() -> bool:
	return _stage == Rules.Stage.DEFEAT and _state.defeats_left > 0


func continue_after_defeat() -> bool:
	if not can_continue_defeat():
		return false
	_pending_defeat.defeats_left = _state.defeats_left - 1
	_settle_battle(_pending_defeat, true)
	return true


func abandon_after_defeat() -> bool:
	if _stage != Rules.Stage.DEFEAT:
		return false
	_pending_defeat.defeats_left = _state.defeats_left
	_settle_battle(_pending_defeat)
	return true


func inferno_result() -> Dictionary:
	if not is_finished() or _state.difficulty != Rules.INFERNO_DIFFICULTY or _battle_time_ms < 0:
		return {}
	return {"battle_id": _state.battle_id, "battle_time_ms": _battle_time_ms, "light": _state.light}


## Captures the next playable battle opening, including the completed port ledger.
func battle_checkpoint() -> Dictionary:
	var state := _state.duplicate(true)
	var ledger := get_ledger()
	var repair := _auto_fort_repair
	var previous_breach: bool = _battle_start.get("previous_fort_breach", false)
	var breached := _fort_breached_this_battle
	match _stage:
		Rules.Stage.COMPLETE:
			repair = Rules.auto_fort_repair(state, state.battle_id + 1)
			state.fort_hp += repair
			previous_breach = breached
			breached = false
		Rules.Stage.BATTLE, Rules.Stage.DEFEAT:
			pass
		_:
			return {}

	var notices: Array[String] = []
	for topic in _fort_notices:
		notices.append(String(topic))
	var checkpoint := {
		"state": state, "ledger": ledger, "auto_fort_repair": repair,
		"story_enabled": story_enabled, "previous_fort_breach": previous_breach,
		"fort_breached_this_battle": breached, "fort_notices": notices,
	}
	if _state.difficulty == Rules.INFERNO_DIFFICULTY and _battle_time_ms >= 0:
		checkpoint.battle_time_ms = _battle_time_ms
	return checkpoint


## Rebuilds the opening without applying repairs or paying port income again.
func restore_battle_checkpoint(checkpoint: Dictionary) -> void:
	_state = checkpoint.state
	_state["cost_multiplier"] = Rules.resolve_inferno_multiplier(_state.difficulty, float(_state.get("cost_multiplier", 1.0)))
	_state["enemy_hull_multiplier"] = Rules.resolve_inferno_multiplier(_state.difficulty, float(_state.get("enemy_hull_multiplier", 1.0)))
	if not _state.has("cost_debt") or _state.cost_debt is not Dictionary:
		_state["cost_debt"] = Rules.empty_cost_debt()
	if not _state.has("repair_frac") or _state.repair_frac is not Dictionary:
		_state["repair_frac"] = Rules.empty_repair_frac()
	# Legacy saves past the first battle lack a complete run time.
	_battle_time_ms = checkpoint.get("battle_time_ms", 0 if _state.day == 0 else -1)
	_ledger.assign(checkpoint.ledger)
	story_enabled = checkpoint.story_enabled
	_auto_fort_repair = checkpoint.auto_fort_repair
	_fort_breached_this_battle = checkpoint.fort_breached_this_battle
	for topic in checkpoint.fort_notices:
		_fort_notices[StringName(topic)] = true
	_battle_start = _make_battle_start(_state.battle_id + 1)
	_battle_start.previous_fort_breach = checkpoint.previous_fort_breach


## Accepts each attempt once. A breach waits for the player's choice before settlement.
func enter_rest(result: Dictionary) -> bool:
	if not _is_valid_result(result):
		return false
	if _state.difficulty == Rules.INFERNO_DIFFICULTY and _battle_time_ms >= 0:
		_battle_time_ms += result.get("battle_time_ms", 0)
	if not result.won:
		_fort_breached_this_battle = true
		_pending_defeat = result.duplicate(true)
		_stage = Rules.Stage.DEFEAT
		changed.emit()
		return true
	_settle_battle(result)
	return true


func _settle_battle(result: Dictionary, held_by_militia: bool = false) -> void:
	_pending_defeat = {}
	var before := _state.duplicate(true)
	_fort_breached_this_battle = _fort_breached_this_battle or result.defeats_left < _battle_start.defeats_left
	var won: bool = result.won or held_by_militia
	_apply_battle_result(result)
	_state.battle_id = result.battle_id
	_state.day += 1
	_ledger.append({
		"battle_id": result.battle_id, "day": _state.day, "won": won,
		"battle_delta": Rules.changes_between(before, _state), "auto_fort_repair": _auto_fort_repair,
		"battle_report": result.get("battle_report", {}).duplicate(), "items": [],
	})
	_auto_fort_repair = 0
	_battle_start = {}
	if not won or result.battle_id >= Rules.CAMPAIGN_BATTLES:
		_stage = Rules.Stage.FINISHED
		changed.emit()
		return
	_stage = Rules.Stage.STORY
	_selection = ""
	_forge_batches_used = 0
	var before_income := _state.duplicate(true)
	Rules.add_resources(_state, Rules.port_income(_state))
	_publish(_stage, "入港补给", before_income)


func _apply_battle_result(result: Dictionary) -> void:
	var legacy := _is_legacy_ship_hp(result.ship_hp)
	_state.light = result.light
	_state.defeats_left = result.defeats_left
	_state.fort_hp = result.fort_hp * (LEGACY_FORT_HP_SCALE if legacy else 1)
	for kind in _state.ammo:
		_state.ammo[kind] = result.ammo[kind]
	for part in _state.ship_hp:
		_state.ship_hp[part] = result.ship_hp.get(part, _battle_start.ship_hp[part])
	if legacy:
		var cap: int = Rules.ship_caps(_battle_start.ship_level).rigging
		_state.ship_hp.rigging = roundi(float(result.ship_hp.rigging) * cap / (cap + LEGACY_RIGGING_CAP_EXTRA))
	_state["repair_frac"] = Rules.empty_repair_frac()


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
		"battle_id": battle_id, "difficulty": _state.difficulty,
		"cost_multiplier": Rules.cost_multiplier(_state),
		"enemy_hull_multiplier": Rules.enemy_hull_multiplier(_state),
		"light": _state.light,
		"ammo": _state.ammo.duplicate(), "ship_level": _state.ship_level, "ship_hp": _state.ship_hp.duplicate(),
		"fort_level": _state.fort_level, "fort_hp": _state.fort_hp, "defeats_left": _state.defeats_left,
		"upgrade_ranks": _state.upgrade_ranks.duplicate(), "previous_fort_breach": _fort_breached_this_battle,
	}


func _is_valid_result(result: Dictionary) -> bool:
	if _stage != Rules.Stage.BATTLE or typeof(result.get("battle_id")) != TYPE_INT:
		return false
	if result.battle_id != _battle_start.battle_id or typeof(result.get("won")) != TYPE_BOOL:
		return false
	if not _valid_amount(result.get("light"), 100) or not _valid_amount(result.get("defeats_left")):
		return false
	if not _valid_amount(result.get("battle_time_ms", 0)):
		return false
	if typeof(result.get("ammo")) != TYPE_DICTIONARY or typeof(result.get("ship_hp")) != TYPE_DICTIONARY:
		return false
	for kind in Rules.AMMO_NAMES:
		if not _valid_amount(result.ammo.get(kind)):
			return false
	var legacy := _is_legacy_ship_hp(result.ship_hp)
	var fort_cap := Rules.fort_cap(_battle_start.fort_level)
	@warning_ignore("integer_division")
	var valid_fort_cap := fort_cap / LEGACY_FORT_HP_SCALE if legacy else fort_cap
	if not _valid_amount(result.get("fort_hp"), valid_fort_cap):
		return false
	var caps := Rules.ship_caps(_battle_start.ship_level)
	if legacy:
		caps.erase("rudder")
		caps.erase("ram")
		caps.rigging += LEGACY_RIGGING_CAP_EXTRA
	for part in caps:
		if not _valid_amount(result.ship_hp.get(part), caps[part]):
			return false
	var report: Variant = result.get("battle_report", {})
	if typeof(report) != TYPE_DICTIONARY:
		return false
	for field in REPORT_FIELDS:
		if not _valid_amount(report.get(field, 0)):
			return false
	return true


func _is_legacy_ship_hp(ship_hp: Dictionary) -> bool:
	return not ship_hp.has("rudder") and not ship_hp.has("ram")


func _valid_amount(value: Variant, maximum: int = 9223372036854775807) -> bool:
	return typeof(value) == TYPE_INT and value >= 0 and value <= maximum
