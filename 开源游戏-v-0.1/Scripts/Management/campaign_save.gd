extends RefCounted

const Session := preload("res://Scripts/Management/management_session.gd")
const Rules := preload("res://Scripts/Management/management_rules.gd")
const Upgrades := preload("res://Scripts/Management/management_upgrades.gd")
const SAVE_PATH := "user://save_auto.json"
const BACKUP_PATH := SAVE_PATH + ".bak"
const INFERNO_BEST_PATH := "user://inferno_best.cfg"
const VERSION := 1
const MAX_FILE_BYTES := 256 * 1024
const MAX_AMOUNT := 2147483647
const FLOAT_KEYS := ["cost_multiplier", "enemy_hull_multiplier"]
const FLOAT_CONTAINERS := ["cost_debt", "repair_frac"]


static func load_session() -> Session:
	var checkpoint := _read_checkpoint(SAVE_PATH)
	if checkpoint.is_empty():
		checkpoint = _read_checkpoint(BACKUP_PATH)
	if checkpoint.is_empty():
		return null
	var session := Session.new()
	session.restore_battle_checkpoint(checkpoint)
	return session


static func write(checkpoint: Dictionary, replace_campaign: bool = false) -> Error:
	if not _valid_checkpoint(checkpoint):
		return ERR_INVALID_DATA

	var document := checkpoint.duplicate()
	document.version = VERSION
	var contents := JSON.stringify(document)
	var current := _read_checkpoint(SAVE_PATH)
	if current == document and not replace_campaign:
		return OK

	var temp_path := "%s.%d.tmp" % [SAVE_PATH, OS.get_process_id()]
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var stored := file.store_string(contents)
	file.flush()
	var error := file.get_error()
	file.close()
	if not stored or error != OK or _read_checkpoint(temp_path) != document:
		_remove_file(temp_path)
		return ERR_FILE_CANT_WRITE

	# Move the last valid file to recovery before installing the new one.
	# A process interrupted between the two renames can still load recovery.
	if not current.is_empty():
		error = _rename(SAVE_PATH, BACKUP_PATH)
	if error == OK:
		error = _rename(temp_path, SAVE_PATH)
	if error != OK:
		_remove_file(temp_path)
		return error
	if replace_campaign:
		var recovery_error := _remove_file(BACKUP_PATH)
		if recovery_error != OK:
			push_warning("无法移除上一轮战役的备份（%d）" % recovery_error)
	return OK


static func clear() -> Error:
	var error := _remove_file(BACKUP_PATH)
	if error != OK:
		return error
	return _remove_file(SAVE_PATH)


static func load_inferno_best() -> Dictionary:
	var file := ConfigFile.new()
	if file.load(INFERNO_BEST_PATH) != OK:
		return {}
	var result := {
		"battle_id": file.get_value("best", "battle_id", 0),
		"battle_time_ms": file.get_value("best", "battle_time_ms", -1),
		"light": file.get_value("best", "light", -1),
	}
	return result if _valid_inferno_result(result) else {}


static func record_inferno_best(result: Dictionary) -> Error:
	if not _valid_inferno_result(result):
		return ERR_INVALID_DATA
	var best := load_inferno_best()
	if not best.is_empty() and (result.battle_id < best.battle_id
		or (result.battle_id == best.battle_id and result.battle_time_ms >= best.battle_time_ms)):
		return OK
	var file := ConfigFile.new()
	for key in ["battle_id", "battle_time_ms", "light"]:
		file.set_value("best", key, result[key])
	var temp_path := "%s.%d.tmp" % [INFERNO_BEST_PATH, OS.get_process_id()]
	var error := file.save(temp_path)
	if error == OK:
		error = _rename(temp_path, INFERNO_BEST_PATH)
	if error != OK:
		_remove_file(temp_path)
	return error


static func _valid_inferno_result(result: Dictionary) -> bool:
	return _amount(result.get("battle_id"), Rules.CAMPAIGN_BATTLES) and result.battle_id > 0 \
		and _amount(result.get("battle_time_ms")) and _amount(result.get("light"), 100)


static func _read_checkpoint(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > MAX_FILE_BYTES:
		return {}
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK or json.data is not Dictionary:
		return {}
	var data: Dictionary = json.data
	_normalize_numbers(data)
	return data if is_same(data.get("version"), VERSION) and _valid_checkpoint(data) else {}


static func _rename(from: String, to: String) -> Error:
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(from), ProjectSettings.globalize_path(to))


static func _remove_file(path: String) -> Error:
	return DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) if FileAccess.file_exists(path) else OK


## JSON parses numbers as floats. Convert exact, in-range integers before validating.
static func _normalize_numbers(container: Variant, keep_floats: bool = false) -> void:
	var keys: Variant = container.keys() if container is Dictionary else range(container.size())
	for key in keys:
		var value: Variant = container[key]
		var nested_float: bool = keep_floats or (container is Dictionary and key in FLOAT_CONTAINERS)
		if value is Dictionary or value is Array:
			_normalize_numbers(value, nested_float)
		elif keep_floats or (container is Dictionary and key in FLOAT_KEYS):
			if value is int or value is float:
				container[key] = float(value)
		elif value is float and absf(value) <= MAX_AMOUNT and value == floorf(value):
			container[key] = int(value)


static func _valid_checkpoint(checkpoint: Dictionary) -> bool:
	var state: Variant = checkpoint.get("state")
	var ledger: Variant = checkpoint.get("ledger")
	var notices: Variant = checkpoint.get("fort_notices")
	if state is not Dictionary or ledger is not Array or notices is not Array:
		return false
	if not _valid_state(state) or ledger.size() != state.day:
		return false
	if not _amount(checkpoint.get("auto_fort_repair"), state.fort_hp):
		return false
	if not _amount(checkpoint.get("battle_time_ms", 0)):
		return false
	for flag in ["story_enabled", "previous_fort_breach", "fort_breached_this_battle"]:
		if checkpoint.get(flag) is not bool:
			return false
	for topic in notices:
		if topic is not String or topic.is_empty():
			return false
	for index in ledger.size():
		var battle_id: int = state.battle_id - state.day + index + 1
		if not _valid_ledger_entry(ledger[index], battle_id, index + 1):
			return false
	return true


static func _valid_state(state: Dictionary) -> bool:
	var difficulty: Variant = state.get("difficulty")
	if not Rules.DIFFICULTIES.has(difficulty):
		return false
	for key in FLOAT_KEYS:
		if state.has(key):
			if not _valid_multiplier(state[key], str(difficulty)):
				return false
		elif str(difficulty) == Rules.INFERNO_DIFFICULTY:
			return false
	if not _amount(state.get("battle_id"), Rules.CAMPAIGN_BATTLES - 1) \
		or not _amount(state.get("day"), state.battle_id):
		return false
	if not _amount(state.get("light"), 100) or not _amount(state.get("defeats_left")):
		return false
	for key in Rules.BALANCES:
		if not _amount(state.get(key)):
			return false
	if state.has("cost_debt"):
		var debt: Variant = state.get("cost_debt")
		if debt is not Dictionary:
			return false
		for key in debt:
			if key not in Rules.BALANCES or not _valid_fraction(debt[key]):
				return false
	if state.has("repair_frac"):
		var frac: Variant = state.get("repair_frac")
		if frac is not Dictionary:
			return false
		if frac.has("fort") and not _valid_fraction(frac.fort):
			return false
		if frac.has("ship"):
			var ship_frac: Variant = frac.ship
			if ship_frac is not Dictionary:
				return false
			for part in ship_frac:
				if not Rules.PART_NAMES.has(part) or not _valid_fraction(ship_frac[part]):
					return false
	var ranks: Variant = state.get("upgrade_ranks")
	if ranks is not Dictionary:
		return false
	for branch in ranks:
		if not Upgrades.BRANCHES.has(branch) or not _amount(ranks[branch], Upgrades.BRANCHES[branch].tiers.size()):
			return false
	var ship_level: int = 1 + ranks.get("B1", 0)
	var fort_level: int = 1 + ranks.get("A1", 0)
	if not is_same(state.get("ship_level"), ship_level) or not is_same(state.get("fort_level"), fort_level):
		return false
	if not _amount(state.get("fort_hp"), Rules.fort_cap(fort_level)):
		return false
	var caps := Rules.ship_caps(ship_level)
	var ammo: Variant = state.get("ammo")
	var ship_hp: Variant = state.get("ship_hp")
	if ammo is not Dictionary or ammo.size() != Rules.AMMO_NAMES.size() \
		or ship_hp is not Dictionary or ship_hp.size() != caps.size():
		return false
	for kind in Rules.AMMO_NAMES:
		if not _amount(ammo.get(kind)):
			return false
	for part in caps:
		if not _amount(ship_hp.get(part), caps[part]):
			return false
	return true


static func _valid_ledger_entry(entry: Variant, battle_id: int, day: int) -> bool:
	if entry is not Dictionary or entry.get("won") is not bool or not entry.won:
		return false
	if not is_same(entry.get("battle_id"), battle_id) or not is_same(entry.get("day"), day):
		return false
	if not _amount(entry.get("auto_fort_repair")) or not _valid_delta(entry.get("battle_delta")):
		return false
	var report: Variant = entry.get("battle_report")
	var items: Variant = entry.get("items")
	if report is not Dictionary or items is not Array:
		return false
	for key in Session.REPORT_FIELDS:
		if not _amount(report.get(key, 0)):
			return false
	for item in items:
		if item is not Dictionary or item.get("title") is not String or not item.get("stage") in Rules.STAGE_IDS:
			return false
		if not _valid_delta(item.get("delta")):
			return false
		if item.has("bonus_delta") and not _valid_delta(item.bonus_delta):
			return false
		if item.has("bonus_percent") and not _amount(item.bonus_percent, Rules.FORGE_GREEN_BONUS):
			return false
	return true


static func _valid_delta(delta: Variant) -> bool:
	if delta is not Dictionary:
		return false
	for key in delta:
		var value: Variant = delta[key]
		match key:
			"ammo", "ship_hp":
				var fields := Rules.AMMO_NAMES if key == "ammo" else Rules.PART_NAMES
				if value is not Dictionary:
					return false
				for field in value:
					if not fields.has(field) or value[field] is not int:
						return false
			_:
				if key not in Rules.CHANGING_SCALARS or value is not int:
					return false
	return true


static func _valid_multiplier(value: Variant, difficulty: String) -> bool:
	if value is not float and value is not int:
		return false
	var number := float(value)
	if not is_finite(number):
		return false
	if difficulty != Rules.INFERNO_DIFFICULTY:
		return is_equal_approx(number, 1.0)
	var tenths := roundf(number * 10.0)
	return is_equal_approx(number * 10.0, tenths) \
		and number >= Rules.INFERNO_MIN_MULTIPLIER - 0.001 \
		and number <= Rules.INFERNO_MAX_MULTIPLIER + 0.001


static func _valid_fraction(value: Variant) -> bool:
	if value is not float and value is not int:
		return false
	var number := float(value)
	return is_finite(number) and number >= -0.0001 and number < 1.0


static func _amount(value: Variant, maximum: int = MAX_AMOUNT) -> bool:
	return value is int and value >= 0 and value <= maximum
