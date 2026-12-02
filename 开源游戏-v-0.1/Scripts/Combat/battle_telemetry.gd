extends Node

## ⚠️ 临时测试工具（战斗 + 经营数据记录器）——不是游戏功能
##
## 用途：天羽跑关卡时自动记录每场战斗、每个经营动作，供数值调参复盘。
## **合并前请删除**，删除方法见 `程序agent反馈/测试/测试记录三.md` 第 7 节：
##   1. 删本文件
##   2. 删 `project.godot` 里 `[autoload]` 的 `Telemetry=` 那一行
## 不删也不影响游戏（只读数据、只写本地文件），但它属于测试脚手架，不该进正式版。
##
## 输出：`user://battle_log.jsonl`（每行一条 JSON，UTF-8，追加写）
##   行内 `kind` 区分：`battle`（一局战斗）/ `manage`（一次经营动作或一轮进出）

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
	if not ("is_over" in scene) or not ("fortress_hp" in scene):
		return
	if scene == _battle_done_scene:
		return
	if _battle != scene:
		_battle = scene
		_battle_t0 = Time.get_ticks_msec()
		_battle_engine = 0.0
		_battle_written = false
		_battle_start = {
			"fort": _fort(scene), "cap": float(scene.get("fortress_hp_cap") or 0.0),
			"lamp": int(scene.get("lamp_value") or 0),
			"ammo": _ammo(scene), "parts": _parts(scene),
			"level": _level_id(scene), "date": _date_name(scene),
			"difficulty": _difficulty(scene),
		}
		print("[记录] 开始记录战斗：第 %d 关" % int(_battle_start["level"]))
		_hook_battle(scene)
	if _battle == null:
		return

	_battle_engine += delta
	if bool(_battle.get("is_over")) and not _battle_written:
		_battle_written = true
		_write_battle(_battle)
		_battle_done_scene = _battle


func _write_battle(scene: Node) -> void:
	var start: Dictionary = _battle_start
	var ammo_start: Dictionary = start.get("ammo", {})
	var ammo_end := _ammo(scene)
	var used := {}
	for key in AMMO_KEYS:
		used[key] = int(ammo_start.get(key, 0)) - int(ammo_end.get(key, 0))

	var parts_start: Dictionary = start.get("parts", {})
	var parts_end := _parts(scene)
	var lost := {}
	for key in PART_KEYS:
		lost[key] = int(parts_start.get(key, 0)) - int(parts_end.get(key, 0))

	var fort_end := _fort(scene)
	var won := bool(scene.get("is_over")) and fort_end > 0.0
	_append({
		"kind": "battle",
		"time": Time.get_datetime_string_from_system(),
		"level": int(start.get("level", 0)),
		"date": start.get("date", ""),
		"difficulty": start.get("difficulty", ""),
		"won": won,
		"by_fort_breach": fort_end <= 0.0,
		"seconds_wall": snappedf(float(Time.get_ticks_msec() - _battle_t0) / 1000.0, 0.1),
		"seconds_engine": snappedf(_battle_engine, 0.1),
		"kills": int(scene.get("kills") or 0),
		"enemies_defeated": int(scene.get("enemies_defeated") or 0),
		"enemy_total": int(scene.get("enemy_total") or 0),
		"fort_start": snappedf(float(start.get("fort", 0.0)), 0.1),
		"fort_end": snappedf(fort_end, 0.1),
		"fort_cap": snappedf(float(start.get("cap", 0.0)), 0.1),
		"lamp_start": int(start.get("lamp", 0)),
		"lamp_end": int(scene.get("lamp_value") or 0),
		"defeats_left": int(scene.get("defeats_left") or 0),
		"ammo_start": ammo_start, "ammo_end": ammo_end, "ammo_used": used,
		"parts_start": parts_start, "parts_end": parts_end, "parts_lost": lost,
	})
	print("[记录] 战斗完成：第 %d 关 · 引擎 %.1fs · %s · 实心 -%d" % [
		int(start.get("level", 0)), _battle_engine,
		"胜" if won else "败", int(used.get("round", 0))])


# ---------------------------------------------------------------- 经营


func _poll_management() -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var session = scene.get("_session")
	if session == null or not (session is Object):
		return
	if session == _manage_session and scene == _manage_scene:
		return
	_manage_scene = scene
	_manage_session = session
	_manage_state0 = _state_of(session)
	_manage_day = int(_manage_state0.get("day", 0))
	var cb := Callable(self, "_on_settled")
	if not session.is_connected("settled", cb):
		session.connect("settled", cb)
	print("[记录] 接入经营会话（第 %d 天）" % _manage_day)
	_append({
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
	})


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
	var level = scene.get("level")
	if level != null and "display_name" in level:
		var name := str(level.get("display_name"))
		if name.length() >= 2:
			var digits := ""
			for i in range(name.length()):
				var ch := name.substr(i, 1)
				if ch >= "0" and ch <= "9":
					digits += ch
			if digits != "":
				return int(digits)
	var state := _state_of(_manage_session)
	if not state.is_empty():
		return int(state.get("battle_id", 0))
	return 0


func _date_name(scene: Node) -> String:
	var level = scene.get("level")
	if level != null and "display_name" in level:
		return str(level.get("display_name"))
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
	_append({"kind": "kill", "t": snappedf(_battle_engine, 0.1), "enemy": _enemy_id(ship), "how": "sunk", "level": int(_battle_start.get("level", 0))})


func _on_enemy_retreated(ship: Node) -> void:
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
