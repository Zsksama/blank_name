extends Button
## 【临时测试工具 · 合并前删除】
## 删除方法：删掉本文件 + main_menu.tscn 里的 ExportLog 节点（共两处，无其他依赖）。
## 作用：把 user://battle_log.jsonl 复制到桌面，供测试者回传。

const LOG_PATH := "user://battle_log.jsonl"


func _ready() -> void:
	pressed.connect(_on_pressed)
	_refresh_state()


func _refresh_state() -> void:
	if not FileAccess.file_exists(LOG_PATH):
		text = "暂无测试日志"
		disabled = true


func _on_pressed() -> void:
	if not FileAccess.file_exists(LOG_PATH):
		text = "暂无测试日志"
		disabled = true
		return
	var desktop := OS.get_system_dir(OS.SYSTEM_DIR_DESKTOP)
	if desktop.is_empty():
		desktop = OS.get_user_data_dir()
	var stamp := Time.get_datetime_string_from_system().replace(":", "").replace("-", "").replace("T", "_")
	var dst := desktop.path_join("潮落灯明_测试日志_%s.jsonl" % stamp)
	var src := FileAccess.open(LOG_PATH, FileAccess.READ)
	if src == null:
		text = "读取失败"
		return
	var content := src.get_as_text()
	src.close()
	var out := FileAccess.open(dst, FileAccess.WRITE)
	if out == null:
		text = "写入失败"
		return
	out.store_string(content)
	out.close()
	text = "已存到桌面"
	OS.shell_open(desktop)
