extends Node

## ⚠️ 临时测试工具（战斗数据记录器）——不是游戏功能
##
## 用途：天羽跑关卡时自动记录每场战斗的数据，供数值调参复盘。
## **合并前请删除**，删除方法见 `程序agent反馈/测试/测试记录三.md` 第 7 节：
##   1. 删本文件
##   2. 删 `project.godot` 里 `[autoload]` 的 `Telemetry=` 那一行
## 不删也不影响游戏（只读数据、只写本地文件），但它属于测试脚手架，不该进正式版。
##
## 输出：`user://battle_log.jsonl`（每场一行 JSON，UTF-8）
## 手动查看：Godot 编辑器 → 打开数据目录（user:// 的实际路径在控制台日志里会打印）

const LOG_PATH := "user://battle_log.jsonl"
const AMMO_KEYS := ["round", "chain", "grape"]


var _battle: Node = null
var _started_ms := 0
var _elapsed := 0.0
var _start := {}
var _written := false
var _done_scene: Node = null


func _process(delta: float) -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	# 用属性探测，不依赖具体方法名：战斗场景根节点一定有 is_over / fortress_hp。
	if not ("is_over" in scene) or not ("fortress_hp" in scene):
		return
	if scene == _done_scene:
		return
	if _battle != scene:
		_begin(scene)
	if _battle == null:
		return
	_elapsed += delta
	if bool(_battle.get("is_over")) and not _written:
		_finish()


func _begin(scene: Node) -> void:
	_battle = scene
	_started_ms = Time.get_ticks_msec()
	_elapsed = 0.0
	_written = false
	_start = {
		"level": _level_id(scene),
		"ammo": _ammo(scene),
		"fort": _fort(scene),
		"lamp": int(scene.get("lamp_value") or 0),
		"kills": int(scene.get("kills") or 0),
	}
	print("[记录] 开始记录 第 %d 关" % int(_start["level"]))


func _finish() -> void:
	_written = true
	var scene := _battle
	var start_ammo: Dictionary = _start.get("ammo", {})
	var end_ammo := _ammo(scene)
	var used := {}
	for key in AMMO_KEYS:
		used[key] = int(start_ammo.get(key, 0)) - int(end_ammo.get(key, 0))

	var entry := {
		"time": Time.get_datetime_string_from_system(),
		"level": int(_start.get("level", 0)),
		"date": _date_name(scene),
		"difficulty": _difficulty(scene),
		"won": bool(scene.get("is_over")) and float(scene.get("fortress_hp") or 0.0) > 0.0,
		"by_fort_breach": float(scene.get("fortress_hp") or 0.0) <= 0.0,
		"seconds_wall": snappedf(float(Time.get_ticks_msec() - _started_ms) / 1000.0, 0.1),
		"seconds_engine": snappedf(_elapsed, 0.1),
		"kills": int(scene.get("kills") or 0),
		"enemies_defeated": int(scene.get("enemies_defeated") or 0),
		"enemy_total": int(scene.get("enemy_total") or 0),
		"fort_start": snappedf(float(_start.get("fort", 0.0)), 0.1),
		"fort_end": snappedf(_fort(scene), 0.1),
		"fort_cap": snappedf(float(scene.get("fortress_hp_cap") or 0.0), 0.1),
		"lamp_start": int(_start.get("lamp", 0)),
		"lamp_end": int(scene.get("lamp_value") or 0),
		"defeats_left": int(scene.get("defeats_left") or 0),
		"ammo_start": start_ammo,
		"ammo_end": end_ammo,
		"ammo_used": used,
	}
	_append(entry)
	print("[记录] 第 %d 关 完成 · %s · 用时 %.1fs · 击沉 %d/%d · 堡 %.0f/%.0f · 实心弹 -%d" % [
		entry.level, "胜" if entry.won else "负", entry.seconds_wall,
		entry.kills, entry.enemy_total, entry.fort_end, entry.fort_cap, int(used.get("round", 0))])
	_done_scene = scene
	_battle = null


func _append(entry: Dictionary) -> void:
	var f := FileAccess.open(LOG_PATH, FileAccess.READ_WRITE)
	if f == null:
		f = FileAccess.open(LOG_PATH, FileAccess.WRITE)
	if f == null:
		push_warning("[记录] 打不开日志文件")
		return
	f.seek_end()
	f.store_line(JSON.stringify(entry))
	f.close()
	print("[记录] 已写入 ", ProjectSettings.globalize_path(LOG_PATH))


func _ammo(scene: Node) -> Dictionary:
	# 弹药在 battle_manager._weapon.ammo（Array，按 AMMO_KEYS 顺序：round / chain / grape）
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


func _fort(scene: Node) -> float:
	return float(scene.get("fortress_hp") or 0.0)


func _level_id(scene: Node) -> int:
	var level = scene.get("spawn_level")
	if level != null:
		return int(level.get("level_id"))
	var session = scene.get("management_session")
	if session != null:
		var state = session.get("_state")
		if state != null:
			return int(state.get("battle_id") or 0)
	return 0


func _date_name(scene: Node) -> String:
	var level = scene.get("spawn_level")
	if level != null:
		return str(level.get("display_name"))
	return ""


func _difficulty(scene: Node) -> String:
	var session = scene.get("management_session")
	if session != null:
		var state = session.get("_state")
		if state != null:
			return str(state.get("difficulty", ""))
	var start: Dictionary = scene.get("_battle_start") or {}
	return str(start.get("difficulty", ""))
