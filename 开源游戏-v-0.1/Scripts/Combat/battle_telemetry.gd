extends Node

## 临时测试工具（战斗 + 经营数据记录器）——不是游戏功能。
## 用途：跑关时自动记录每场战斗、每个经营动作，供数值调参复盘。
## **合并前请删除**：1. 删本文件 2. 删 project.godot 里 [autoload] 的 Telemetry= 那一行。
## 输出：user://battle_log.jsonl（每行一条 JSON，UTF-8，追加写）。

const BUILD_TAG := "1204a"
const LOG_PATH := "user://battle_log.jsonl"
const AMMO_KEYS := ["round", "chain", "grape"]
const PART_KEYS := ["rigging", "hull", "guns", "rudder", "ram"]  # 顺序必须与 ShipParts.Part 枚举一致：SAIL, HULL, CANNON, RUDDER, RAM

var _battle: Node = null
var _battle_start := {}
var _battle_t0 := 0
var _battle_engine := 0.0
var _battle_written := false
var _battle_done_scene: Node = null

var _manage_scene: Node = null
var _manage_session: Object = null
var _manage_state0 := {}
var _pre_fort := -1.0
var _pre_light := -1
var _pre_ammo: Dictionary = {}
var _pre_parts: Dictionary = {}
var _last_fort := -1.0
var _last_lamp := -1
var _last_total := 0
var _last_parts: Dictionary = {}
var _last_ammo: Dictionary = {}
var _hooked := false
var _battle_kills := 0
var _last_cap := 0.0
var _last_level := 0
var _last_date := ""
var _manage_day := 0


func _ready() -> void:
	# 战斗入场演出与接舷会把 SceneTree 暂停，自动加载要始终运行才能记到整场。
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(delta: float) -> void:
	_poll_battle(delta)
	_poll_management()


# ---------------------------------------------------------------- 战斗


func _poll_battle(delta: float) -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var over_v: Variant = scene.get("is_over")
	var hp_v: Variant = scene.get("fortress_hp")
	if over_v == null or hp_v == null:
		return
	if scene == _battle_done_scene:
		return
	if _battle != scene:
		_battle = scene
		_battle_t0 = Time.get_ticks_msec()
		_battle_engine = 0.0
		_battle_written = false
		_battle_start = {}
		_hooked = false
	_battle_engine += delta

	# 每帧都读一遍（不依赖开局时序），存成 _last_*，结算时直接用
	var lv: Variant = scene.get("spawn_level")
	if lv != null:
		_last_level = int(lv.get("level_id"))
		_last_date = str(lv.get("display_name"))
	var cap_v: Variant = scene.get("fortress_hp_cap")
	if cap_v != null:
		_last_cap = float(cap_v)
	var lamp_v: Variant = scene.get("lamp_value")
	if lamp_v != null:
		_last_lamp = int(lamp_v)
	var total_v: Variant = scene.get("enemy_total")
	if total_v != null:
		_last_total = int(total_v)
	if not _hooked and _last_cap >= 10.0 and float(hp_v) > 1.0:
		_hooked = true
		_hook_battle(scene)
		print("[telemetry] hooked: level=%d fort=%.0f/%.0f" % [_last_level, float(hp_v), _last_cap])
	if not bool(over_v):
		_last_fort = float(hp_v)
		var p_now: Dictionary = _parts(scene)
		if not p_now.is_empty():
			_last_parts = p_now
		var a_now: Dictionary = _ammo(scene)
		if not a_now.is_empty():
			_last_ammo = a_now
	if bool(over_v) and not _battle_written:
		_battle_written = true
		_write_battle(_battle)
		_battle_done_scene = _battle


func _write_battle(scene: Node) -> void:
	var fort_end: float = _last_fort
	var fort_start: float = _pre_fort if _pre_fort >= 0.0 else fort_end
	var lamp_start: int = _pre_light if _pre_light >= 0 else _last_lamp
	var ammo_end: Dictionary = _last_ammo
	if ammo_end.is_empty():
		ammo_end = _ammo(scene)
	var ammo_start: Dictionary = _pre_ammo if not _pre_ammo.is_empty() else ammo_end.duplicate()
	var used := {}
	for key in AMMO_KEYS:
		used[key] = int(ammo_start.get(key, 0)) - int(ammo_end.get(key, 0))

	var parts_end: Dictionary = _last_parts
	if parts_end.is_empty():
		parts_end = _parts(scene)
	var parts_start: Dictionary = _pre_parts if not _pre_parts.is_empty() else parts_end.duplicate()
	var lost := {}
	for key in PART_KEYS:
		lost[key] = int(parts_start.get(key, 0)) - int(parts_end.get(key, 0))

	var won := fort_end > 0.0
	_append({
		"kind": "battle",
		"build": BUILD_TAG,
		"time": Time.get_datetime_string_from_system(),
		"level": _last_level,
		"date": _last_date,
		"difficulty": _difficulty(scene),
		"won": won,
		"by_fort_breach": fort_end <= 0.0,
		"seconds_wall": snappedf(float(Time.get_ticks_msec() - _battle_t0) / 1000.0, 0.1),
		"seconds_engine": snappedf(_battle_engine, 0.1),
		"kills": _battle_kills,
		"enemies_defeated": _battle_kills,
		"enemy_total": _last_total,
		"fort_start": snappedf(fort_start, 0.1),
		"fort_end": snappedf(fort_end, 0.1),
		"fort_cap": snappedf(_last_cap, 0.1),
		"lamp_start": lamp_start,
		"lamp_end": _last_lamp,
		"defeats_left": int(scene.get("defeats_left") or 0),
		"ammo_start": ammo_start, "ammo_end": ammo_end, "ammo_used": used,
		"parts_start": parts_start, "parts_end": parts_end, "parts_lost": lost,
	})
	print("[telemetry] battle done: level=%d fort=%.0f/%.0f total=%d round_used=%d" % [
		_last_level, fort_end, _last_cap, _last_total, int(used.get("round", 0))])
	_pre_fort = -1.0
	_pre_light = -1
	_pre_ammo = {}
	_pre_parts = {}


# ---------------------------------------------------------------- 经营



func _on_battle_finished(won: bool, by_fort_breach: bool) -> void:
	# 信号在结算瞬间发出，此时所有属性都是终值，最可靠
	var scene := get_tree().current_scene
	if scene == null:
		return
	var hp_v: Variant = scene.get("fortress_hp")
	var cap_v: Variant = scene.get("fortress_hp_cap")
	var lamp_v: Variant = scene.get("lamp_value")
	var total_v: Variant = scene.get("enemy_total")
	var lv: Variant = scene.get("spawn_level")
	if hp_v == null or cap_v == null:
		return
	_last_fort = float(hp_v)
	_last_cap = float(cap_v)
	if lamp_v != null:
		_last_lamp = int(lamp_v)
	if total_v != null:
		_last_total = int(total_v)
	if lv != null:
		_last_level = int(lv.get("level_id"))
		_last_date = str(lv.get("display_name"))
	var p_now: Dictionary = _parts(scene)
	if not p_now.is_empty():
		_last_parts = p_now
	var a_now: Dictionary = _ammo(scene)
	if not a_now.is_empty():
		_last_ammo = a_now
	if _battle_written:
		return
	_battle_written = true
	_write_battle(scene)
	_battle_done_scene = scene

func _poll_management() -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var holder: Node = scene
	var session = scene.get("_session")
	if session == null or not (session is Object):
		# 新版经营是覆盖在战斗场景上的 CanvasLayer，不是独立场景
		var overlay := scene.get_node_or_null("ManagementOverlay")
		if overlay == null or overlay.get_child_count() == 0:
			return
		holder = overlay.get_child(0)
		session = holder.get("_session")
	if session == null or not (session is Object):
		return
	if session == _manage_session and holder == _manage_scene:
		return
	_manage_scene = holder
	_manage_session = session
	_manage_state0 = _state_of(session)
	_manage_day = int(_manage_state0.get("day", 0))
	var cb := Callable(self, "_on_settled")
	if not session.is_connected("settled", cb):
		session.connect("settled", cb)
	print("[记录] 接入经营会话（第 %d 天）" % _manage_day)
	var enter_row := {
		"kind": "manage",
		"event": "enter",
		"time": Time.get_datetime_string_from_system(),
		"day": _manage_day,
		"battle_id": int(_manage_state0.get("battle_id", 0)),
		"materials": int(_manage_state0.get("materials", 0)),
		"research": int(_manage_state0.get("research", 0)),
		"light": int(_manage_state0.get("light", 0)),
		"ammo": _manage_state0.get("ammo", {}),
		"fort_hp": snappedf(float(_manage_state0.get("fort_hp", 0.0)), 0.1),
		"ship_hp": _manage_state0.get("ship_hp", {}),
		"upgrade_ranks": _manage_state0.get("upgrade_ranks", {}),
	}
	_append(enter_row)
	_pre_fort = float(enter_row.get("fort_hp", -1.0))
	_pre_light = int(enter_row.get("light", -1))
	_pre_ammo = (enter_row.get("ammo", {}) as Dictionary).duplicate()
	_pre_parts = (enter_row.get("ship_hp", {}) as Dictionary).duplicate()


func _on_settled(entry: Dictionary) -> void:
	var state := _state_of(_manage_session)
	_append({
		"kind": "manage",
		"event": "action",
		"time": Time.get_datetime_string_from_system(),
		"day": int(state.get("day", 0)),
		"battle_id": int(state.get("battle_id", 0)),
		"stage": str(entry.get("stage", "")),
		"title": str(entry.get("title", "")),
		"delta": entry.get("delta", {}),
		"bonus_percent": entry.get("bonus_percent", null),
		"materials": int(state.get("materials", 0)),
		"research": int(state.get("research", 0)),
		"light": int(state.get("light", 0)),
		"ammo": state.get("ammo", {}),
		"fort_hp": snappedf(float(state.get("fort_hp", 0.0)), 0.1),
		"ship_hp": state.get("ship_hp", {}),
		"upgrade_ranks": state.get("upgrade_ranks", {}),
	})


func _state_of(session: Object) -> Dictionary:
	if session == null or not is_instance_valid(session):
		return {}
	return session.get_state()


# ---------------------------------------------------------------- 读值


func _level_id(scene: Node) -> int:
	var lv = scene.get("spawn_level")
	if lv == null:
		lv = scene.get("level")
	if lv != null and "level_id" in lv:
		return int(lv.get("level_id"))
	if lv != null and "display_name" in lv:
		var txt := str(lv.get("display_name"))
		var digits := ""
		for i in range(txt.length()):
			var ch := txt.substr(i, 1)
			if ch >= "0" and ch <= "9":
				digits += ch
		if digits != "":
			return int(digits)
	var state := _state_of(_manage_session)
	if not state.is_empty():
		return int(state.get("battle_id", 0))
	return 0

func _date_name(scene: Node) -> String:
	var lv = scene.get("spawn_level")
	if lv == null:
		lv = scene.get("level")
	if lv != null and "display_name" in lv:
		return str(lv.get("display_name"))
	return ""

func _difficulty(scene: Node) -> String:
	var session = scene.get("management_session")
	if session != null and session is Object:
		return str(_state_of(session).get("difficulty", ""))
	var state := _state_of(_manage_session)
	return str(state.get("difficulty", ""))


func _fort(scene: Node) -> float:
	return float(scene.get("fortress_hp") or 0.0)


func _ammo(scene: Node) -> Dictionary:
	var out := {}
	var weapon = scene.get("_weapon")
	if weapon == null:
		return out
	var ammo = weapon.get("ammo")
	if ammo == null:
		return out
	for i in range(AMMO_KEYS.size()):
		out[AMMO_KEYS[i]] = int(ammo[i]) if ammo.size() > i else 0
	return out


## 玩家船五个部位的当前血量（掉血 = 起始 - 结束）。
func _parts(scene: Node) -> Dictionary:
	var out := {}
	var player = scene.get("_player")
	if player == null:
		return out
	var combat = player.get("combat")
	if combat == null:
		return out
	var parts = combat.get("parts")
	if parts == null:
		return out
	for i in range(PART_KEYS.size()):
		out[PART_KEYS[i]] = int(parts.hp(i))
	return out


# ---------------------------------------------------------------- 命中 / 击沉（事件行）


func _hook_battle(scene: Node) -> void:
	if scene.has_signal("enemy_sunk") and not scene.is_connected("enemy_sunk", _on_enemy_sunk):
		scene.connect("enemy_sunk", _on_enemy_sunk)
	if scene.has_signal("enemy_retreated") and not scene.is_connected("enemy_retreated", _on_enemy_retreated):
		scene.connect("enemy_retreated", _on_enemy_retreated)
	# 开战瞬间取真实起点（此时弹药/堡血/部位都已结算完，不会被经营里的铸造干扰）
	_pre_fort = float(scene.get("fortress_hp"))
	_pre_light = int(scene.get("lamp_value"))
	_pre_ammo = _ammo(scene)
	_pre_parts = _parts(scene)
	_battle_kills = 0
	if scene.has_signal("on_battle_finished") and not scene.is_connected("on_battle_finished", _on_battle_finished):
		scene.connect("on_battle_finished", _on_battle_finished)
	_hook_combat(scene.get("_player"), "player")
	var enemies := scene.get_node_or_null(^"Enemies")
	if enemies != null:
		if not enemies.child_entered_tree.is_connected(_on_enemy_added):
			enemies.child_entered_tree.connect(_on_enemy_added)
		for child in enemies.get_children():
			_hook_combat(child, _enemy_id(child))


func _on_enemy_added(node: Node) -> void:
	_hook_combat(node, _enemy_id(node))


func _hook_combat(ship: Node, tag: String) -> void:
	if ship == null or not is_instance_valid(ship):
		return
	var combat := ship.get_node_or_null(^"Combat")
	if combat == null or not combat.has_signal("struck"):
		return
	var cb := _on_struck.bind(tag)
	if not combat.struck.is_connected(cb):
		combat.struck.connect(cb)


func _on_struck(part: int, _point: Vector2, hp_loss: float, tag: String) -> void:
	if hp_loss <= 0.0:
		return
	_append({
		"kind": "hit",
		"t": snappedf(_battle_engine, 0.1),
		"target": tag,
		"part": PART_KEYS[clampi(int(part), 0, PART_KEYS.size() - 1)],
		"hp_loss": snappedf(hp_loss, 0.1),
		"level": int(_battle_start.get("level", 0)),
	})

func _on_enemy_sunk(ship: Node) -> void:
	_battle_kills += 1
	_append({"kind": "kill", "t": snappedf(_battle_engine, 0.1), "enemy": _enemy_id(ship), "how": "sunk", "level": int(_battle_start.get("level", 0))})


func _on_enemy_retreated(ship: Node) -> void:
	_battle_kills += 1
	_append({"kind": "kill", "t": snappedf(_battle_engine, 0.1), "enemy": _enemy_id(ship), "how": "retreated", "level": int(_battle_start.get("level", 0))})


func _enemy_id(ship: Node) -> String:
	if ship == null or not is_instance_valid(ship):
		return "?"
	var cfg = ship.get("config")
	if cfg != null and cfg.get("id") != null:
		var n := str(cfg.get("id"))
		if not n.is_empty():
			return n
	return str(ship.name)


func _append(entry: Dictionary) -> void:
	var line := JSON.stringify(entry)
	var file := FileAccess.open(LOG_PATH, FileAccess.READ_WRITE)
	if file == null:
		file = FileAccess.open(LOG_PATH, FileAccess.WRITE)
	if file == null:
		push_warning("[记录] 打不开 %s" % LOG_PATH)
		return
	file.seek_end()
	file.store_line(line)
	file.close()
