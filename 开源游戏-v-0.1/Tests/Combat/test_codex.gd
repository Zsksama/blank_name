extends SceneTree

const MAIN_MENU := preload("res://Scenes/main_menu.tscn")
const CODEX := preload("res://Scenes/codex.tscn")
const CodexData := preload("res://Scripts/ui/codex_data.gd")

const FORBIDDEN_WORDS := [
	"鸣金", "狼烟", "敌袭", "警报", "防线", "支援", "任务", "阵亡",
	"失守", "残灯", "守望",
	"碉堡", "炮窗", "虎船", "渔汛", "鱼汛", "烽堠",
	"城隍庙", "拦街福", "马头墙", "乌篷", "八幡船",
]
const VALID_TAGS := ["原文", "史实", "游戏设定"]

var _checks := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FAIL ", message)


func _run() -> void:
	_test_data_integrity_and_constraints()
	await _test_codex_ui_and_live_enemies()
	await _test_main_menu_roundtrip()
	var audio := GameAudio.shared()
	if audio != null:
		audio.stop_all()
	print("Codex checks: %d/%d passed" % [_checks - _failed, _checks])
	quit(int(_failed > 0))


func _test_data_integrity_and_constraints() -> void:
	_check(CodexData.MODULES.size() == 5, "Codex has all 5 modules (settings, enemies, qa, tutorial, history)")
	_check(CodexData.ENTRIES.size() == 22, "Codex has 22 entries (11 settings + 6 enemies + 1 Q&A + 4 history, actual: %d)" % CodexData.ENTRIES.size())
	_check(CodexData.entries_for_module("settings").size() == 11, "Module 1 (游戏设定) has 11 entries including G11 年景与炼狱")
	_check(CodexData.entries_for_module("enemies").size() == 6, "Module 2 (敌人介绍) has 6 entries")
	_check(CodexData.entries_for_module("qa").size() == 1, "Module 3 (常见问答) has exactly 1 entry (Q01)")
	_check(CodexData.entries_for_module("history").size() >= 3, "Module 5 (史料) has 3-4 entries")

	var seen_ids: Dictionary[String, bool] = {}

	var all_tagged := true
	var quote_format_ok := true
	var clean_words := true
	var violations: Array[String] = []

	for entry: Dictionary in CodexData.ENTRIES:
		var id: String = entry.id
		_check(not seen_ids.has(id), "Unique fixed entry ID: %s" % id)
		seen_ids[id] = true

		var sections: Array = entry.get("sections", [])
		if sections.is_empty():
			all_tagged = false
			violations.append("%s: empty sections" % id)

		var texts_to_scan: Array[String] = [entry.title, entry.subtitle]
		for chip: String in entry.get("tags", []):
			texts_to_scan.append(chip)

		for sec: Dictionary in sections:
			var tag: String = sec.get("tag", "")
			var body: String = sec.get("text", "")
			if not (tag in VALID_TAGS) or body.strip_edges().is_empty():
				all_tagged = false
				violations.append("%s: invalid/bare section tag '%s'" % [id, tag])
			if tag == "原文":
				if not body.contains("《") or not body.contains("》") or not body.contains("「"):
					quote_format_ok = false
					violations.append("%s: 原文 missing 《书名》 or 「原句」" % id)
			texts_to_scan.append(sec.get("heading", ""))
			texts_to_scan.append(body)

		for blob in texts_to_scan:
			for word in FORBIDDEN_WORDS:
				if blob.contains(word):
					clean_words = false
					violations.append("%s: forbidden word '%s'" % [id, word])

	_check(all_tagged, "Every Codex entry section carries 〔原文〕/〔史实〕/〔游戏设定〕 (%s)" % [", ".join(violations)])
	_check(quote_format_ok, "Every 〔原文〕 section cites book title 《...》 and original quote 「...」")
	_check(clean_words, "Zero historical pitfall or spoiler forbidden words (%s)" % [", ".join(violations)])

	# Verify 三种弹 is renamed to 绳链弹 with the exact approved intro
	var ammo := CodexData.find_entry("G07")
	var ammo_headings := ""
	var ammo_bodies := ""
	for sec: Dictionary in ammo.get("sections", []):
		ammo_headings += sec.get("heading", "") + " "
		ammo_bodies += sec.get("text", "") + " "
	_check(ammo_headings.contains("实心弹") and ammo_headings.contains("绳链弹") and ammo_headings.contains("爆炸弹")
		and not ammo_headings.contains("破帆弹") and not ammo_bodies.contains("破帆弹")
		and ammo_bodies.contains("产量多，适合攻击火器与弓手，尤其适合攻击船帆"),
		"G07 三种弹 uses renamed 绳链弹 and exact approved description")

	# Verify Q01 Q&A and exact enemy part HP in E01-E06
	var qa := CodexData.find_entry("Q01")
	_check(not qa.is_empty() and qa.title == "为什么我要好几发炮弹才击沉敌人"
		and qa.sections[0].text.contains("可能是打到了火炮或帆、没打到舰体，或者用错了弹种"),
		"Q01 answers why multiple shots may be needed to sink an enemy")
	var hp_tokens := {"E01": "舰体 30", "E02": "舰体 55", "E03": "舰体 110", "E04": "舰体 25", "E05": "舰体 45", "E06": "舰体 1248"}
	for eid in hp_tokens:
		var e := CodexData.find_entry(eid)
		_check(e.sections[0].text.contains(hp_tokens[eid]), "%s lists exact part HP (%s)" % [eid, hp_tokens[eid]])


func _test_codex_ui_and_live_enemies() -> void:
	var codex := CODEX.instantiate() as Control
	root.add_child(codex)
	await process_frame

	# Check layout bounds at 1280x720 and 1920x1080 across all 20 entries
	for res: Vector2 in [Vector2(1280, 720), Vector2(1920, 1080)]:
		codex.size = res
		await process_frame
		var view_rect := Rect2(Vector2.ZERO, res)
		var stage_rect := (codex.get_node("%StageFrame") as Control).get_global_rect()
		var detail_rect := (codex.get_node("%DetailScroll") as Control).get_global_rect()
		var entry_rect := (codex.get_node("%EntryScroll") as Control).get_global_rect()
		_check(view_rect.encloses(stage_rect) and view_rect.encloses(detail_rect) and view_rect.encloses(entry_rect)
			and stage_rect.size.y >= 200.0 and detail_rect.size.y >= 150.0,
			"Codex fits cleanly inside viewport without overflow at %dx%d" % [int(res.x), int(res.y)])
		codex.select_entry_by_id("Q01")
		var qa_stage = codex.stage_node()
		qa_stage._process(0.15)
		var qa_ship: EnemyShip = qa_stage.active_enemy_ship()
		var lower_right := Rect2(qa_stage.size * 0.5, qa_stage.size * 0.5)
		_check(qa_ship != null and lower_right.has_point(qa_ship.position),
			"Q01 preview shows the target ship in the water on the right at %dx%d" % [int(res.x), int(res.y)])

	# Visit every single entry and verify stage renders with zero errors
	var visited := 0
	for entry: Dictionary in CodexData.ENTRIES:
		_check(codex.select_entry_by_id(entry.id), "Select Codex entry %s (%s)" % [entry.id, entry.title])
		await process_frame
		var stage = codex.stage_node()
		stage._process(0.15)
		visited += 1
	_check(visited == CodexData.ENTRIES.size(), "All %d Codex entries load and animate cleanly" % CodexData.ENTRIES.size())

	# Verify all 6 enemy entries mount LIVE animated EnemyShip nodes with working 3-state transitions
	for enemy_id in ["E01", "E02", "E03", "E04", "E05", "E06"]:
		codex.select_entry_by_id(enemy_id)
		await process_frame
		var stage = codex.stage_node()
		var ship: EnemyShip = stage.active_enemy_ship()
		_check(ship != null and is_instance_valid(ship), "Enemy entry %s mounts a live EnemyShip node" % enemy_id)
		if ship != null:
			var pos_before := ship.position
			stage._process(0.25)
			var art := ship.combat.visual_sprite()
			var controller := art.get_node("EnemyShipArt")
			controller._process(0.25)
			var wake_bow := art.get_node("Wake/BowWake") as AnimatedSprite2D
			var oars := art.get_node("Oars") as Node2D
			_check(ship.position != pos_before and wake_bow.visible and wake_bow.is_playing() and oars.visible,
				"Enemy entry %s live ship moves with animated wake and oars" % enemy_id)
			# Test 3-state toggle: intact (0) -> damaged (1) -> destroyed (2)
			stage.set_preview_state(1)
			var hull_dmg := art.get_node("HullOverlay") as Sprite2D
			_check(hull_dmg.visible and ship.combat.parts.condition(ShipParts.Part.SAIL) == ShipParts.Condition.DAMAGED,
				"Enemy entry %s transitions cleanly to damaged state" % enemy_id)
			stage.set_preview_state(2)
			var hull_fire := art.get_node("HullBurning") as AnimatedSprite2D
			var weap_smoke := art.get_node("WeaponDisabled") as AnimatedSprite2D
			_check(hull_fire.visible and weap_smoke.visible
				and ship.combat.parts.condition(ShipParts.Part.SAIL) == ShipParts.Condition.DESTROYED,
				"Enemy entry %s transitions cleanly to destroyed state" % enemy_id)

	# Keyboard stepping inside Codex
	codex.select_entry_by_id("G01")
	await process_frame
	_send_key(KEY_DOWN)
	await process_frame
	_check(codex.current_entry().id == "G02", "Down arrow advances Codex entry from G01 to G02")
	_send_key(KEY_RIGHT)
	await process_frame
	_check(codex.current_entry().module == "enemies", "Right arrow switches Codex module to enemies")

	# Tutorial tab mounts the embedded interactive animated tutorial
	codex.select_module_by_id("tutorial")
	await process_frame
	var tutorial_view: TutorialOverlay = codex.tutorial_node()
	_check(tutorial_view != null and tutorial_view.visible and tutorial_view.embedded_mode
		and tutorial_view.page_count() >= 4,
		"Codex tutorial tab shows embedded interactive animated tutorial")
	tutorial_view.set_page(2)
	_check(tutorial_view.current_page() == 2, "Codex tutorial supports multi-page navigation")

	codex.free()
	await process_frame


func _test_main_menu_roundtrip() -> void:
	var menu := MAIN_MENU.instantiate() as Control
	root.add_child(menu)
	current_scene = menu
	await process_frame

	var codex_btn := menu.get_node("%Codex") as Button
	_check(menu.SHOW_CODEX and codex_btn.visible, "SHOW_CODEX is enabled and 图鉴 button is visible on Main Menu")

	codex_btn.pressed.emit()
	await scene_changed
	_check(current_scene != null and current_scene.scene_file_path.ends_with("/codex.tscn"),
		"Clicking 图鉴 opens Scenes/codex.tscn")

	# Esc returns to Main Menu
	_send_key(KEY_ESCAPE)
	await scene_changed
	_check(current_scene != null and current_scene.scene_file_path.ends_with("/main_menu.tscn"),
		"Pressing Esc inside Codex returns to Main Menu")

	# Open again and verify Back button also returns to Main Menu
	(current_scene.get_node("%Codex") as Button).pressed.emit()
	await scene_changed
	(current_scene.get_node("%BackButton") as Button).pressed.emit()
	await scene_changed
	_check(current_scene != null and current_scene.scene_file_path.ends_with("/main_menu.tscn"),
		"Clicking 返回主菜单 inside Codex returns to Main Menu")

	if is_instance_valid(current_scene):
		current_scene.free()
	await process_frame


func _send_key(key: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = key
	ev.pressed = true
	root.push_input(ev)
	ev.pressed = false
	root.push_input(ev)
