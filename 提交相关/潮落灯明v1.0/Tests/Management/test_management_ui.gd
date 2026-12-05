extends SceneTree

const MANAGEMENT := "res://Scenes/Management/management.tscn"
const SESSION := "res://Scripts/Management/management_session.gd"
const Upgrades := preload("res://Scripts/Management/management_upgrades.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_upgrade_costs()
	root.size = Vector2i(1280, 720)
	var view := (load(MANAGEMENT) as PackedScene).instantiate() as Control
	var session = (load(SESSION) as Script).new()
	var departures: Array[Dictionary] = []
	view.battle_started.connect(func(snapshot: Dictionary) -> void: departures.append(snapshot))
	session.enter_rest({
		"battle_id": 1, "won": true, "light": 60, "defeats_left": 2,
		"ammo": {"round": 20, "chain": 30, "grape": 10},
		"ship_hp": {"hull": 76, "rigging": 42, "guns": 49, "rudder": 21, "ram": 35}, "fort_hp": 136,
	})
	view.bind_session(session)
	root.add_child(view)
	await process_frame
	await process_frame
	var story := _button(view, "ContinueStory")
	_check(story != null and story.is_visible_in_tree(), "Rest opens on a playable story card")
	if story != null:
		await _play_rest(view, session, departures, story)
	view.free()
	await _check_seasonal_cards()
	print("Management UI checks: %d/%d passed" % [_checks - _failures, _checks])
	quit(0 if _failures == 0 else 1)


func _check_upgrade_costs() -> void:
	var prices := {
		"A1": [2, 4, 4], "A2": [2, 3], "A3": [2, 2, 3], "A4": [2, 2, 3], "A5": [2, 2, 3],
		"B1": [1, 2, 2], "B2": [2, 2], "B3": [2, 2, 3], "B4": [3, 5], "B5": [2, 2, 2],
		"C1": [1, 2, 2], "C2": [2, 4, 9, 12, 15], "C3": [2, 2, 3], "C4": [1, 2],
	}
	var research_total := 0
	var material_total := 0
	for branch in prices:
		var costs := []
		for index in range(prices[branch].size()):
			var cost: int = Upgrades.tier(branch, index + 1).cost
			costs.append(cost)
			if Upgrades.currency(branch) == "research":
				research_total += cost
			else:
				material_total += cost
		_check(costs == prices[branch], "%s uses the approved costs for every rank" % branch)
	_check(research_total == 81 and material_total == 42 and Upgrades.currency("C2") == "materials",
		"The entire upgrade tree costs 81 research points with C2 artisans totaling 42 materials")


func _check_seasonal_cards() -> void:
	var scene := load(MANAGEMENT) as PackedScene
	var session_script := load(SESSION) as Script
	for battle_id in range(1, 7):
		var session = session_script.new("normal", battle_id)
		var result: Dictionary = session.retry_battle()
		result.won = true
		session.enter_rest(result)
		var view := scene.instantiate() as Control
		view.bind_session(session)
		root.add_child(view)
		await process_frame
		await process_frame
		var body := view.get_node("%Story") as Label
		var hint := view.get_node("%CompassHint") as RichTextLabel
		_check(body.text.count("\n") == 2 and body.get_line_count() == 3 and hint.text.contains("今日补给"),
			"Seasonal card %d renders as three lines with its reward shown separately" % battle_id)
		view.free()

	var quiet_session = session_script.new()
	quiet_session.story_enabled = false
	var result: Dictionary = quiet_session.retry_battle()
	result.won = true
	quiet_session.enter_rest(result)
	var quiet_view := scene.instantiate() as Control
	quiet_view.bind_session(quiet_session)
	root.add_child(quiet_view)
	await process_frame
	await process_frame
	var title := quiet_view.get_node("%EventTitle") as Label
	var reward := quiet_view.get_node("%Story") as Label
	_check(title.text == "时令补给" and reward.text == "今日免费获得  材料 +2",
		"Story-disabled management presents the seasonal reward without the story card")
	var materials: int = quiet_session.get_state().materials
	await _click(_button(quiet_view, "ContinueStory"))
	_check(quiet_session.get_stage() == 1 and quiet_session.get_state().materials == materials + 2,
		"Confirming the story-disabled stage grants the seasonal reward and advances")
	quiet_view.free()


func _play_rest(view: Control, session: RefCounted, departures: Array[Dictionary], story: Button) -> void:
	var start := _button(view, "StartBattle")
	var ledger := view.get_node("%LedgerBody") as RichTextLabel
	var compass := view.get_node("%Compass") as Control
	var supplies := view.get_node("%Supplies") as Control
	var mat_pad := supplies.find_child("MaterialsLeftPad", true, false) as Control
	_check(mat_pad != null and mat_pad.custom_minimum_size.x >= 10.0,
		"D3: Top-left material icon has extra left padding to stay clear of the frame border")
	var ammo_files := {"round": "solid.png", "chain": "anti_sail.png", "grape": "explosive.png"}
	for kind in ammo_files:
		var icon := supplies.find_child("Ammo_" + kind, true, false) as TextureRect
		_check(icon != null and icon.texture != null and icon.texture.resource_path.get_file() == ammo_files[kind],
			"Management supplies show the matching art next to %s stock" % kind)
	_check(start.text == "下一阶段" and compass.is_visible_in_tree(), "The persistent UI is present on story")
	var harbor := view.get_node("%Harbor") as TextureRect
	_check(harbor != null and harbor.visible and harbor.texture != null
		and harbor.texture.resource_path.ends_with("stage_story.png"),
		"Story stage displays its dedicated redrawn illustration")
	var story_text := view.get_node("%Story") as Label
	var paragraphs := story_text.text.split("\n")
	_check(story_text.horizontal_alignment == HORIZONTAL_ALIGNMENT_LEFT
		and paragraphs.size() == 3 and paragraphs[0].begins_with("　　")
		and paragraphs[1].begins_with("　　") and paragraphs[2].begins_with("　　"),
		"The seasonal card aligns all three indented paragraph starts")
	_check(ledger.text.contains("回港自动发物资") and ledger.tooltip_text.contains("按灯火档位"),
		"The ledger explains the automatically granted port income")
	await _click(story)
	_check(session.get_stage() == 1 and start.disabled, "Continue advances once and management requires a choice")
	_check(harbor.visible and harbor.texture.resource_path.ends_with("stage_regular.png"),
		"Regular management stage switches to its market wharf illustration")
	var rest := _button(view, "rest")
	await _click(rest)
	_check(session.get_stage() == 1 and rest.button_pressed and session.get_state().materials == 12,
		"A real single click selects without settling")
	var previous := _button(view, "PreviousEvent")
	var next := _button(view, "NextEvent")
	var panel := view.find_child("StoryPanel", true, false) as Control
	var calendar := view.find_child("Calendar", true, false) as Control
	var steps := view.get_node("%StageList") as Control
	_check(previous != null and next != null
		and panel.get_global_rect().has_point(previous.get_global_rect().get_center())
		and panel.get_global_rect().has_point(next.get_global_rect().get_center())
		and previous.position.x < next.position.x and rest.size.x >= panel.size.x,
		"Event arrows flank the story without reducing the option strip")
	_check(steps.global_position.y > compass.get_global_rect().end.y
		and calendar.size.x < 128 and calendar.get_global_rect().end.x <= steps.global_position.x,
		"The smaller calendar and event list fit side by side at the bottom left")
	var compass_mobilize := _button(view, "Compass_mobilize")
	var compass_rest := _button(view, "Compass_rest")
	var compass_trade := _button(view, "Compass_trade")
	_check(compass_mobilize.text == "积\n极\n备\n战" and compass_rest.text == "平\n安\n度\n日"
		and compass_trade.text == "大\n力\n经\n营", "Compass options read top to bottom without rotating the glyphs")
	_check(compass_rest.button_pressed and compass_mobilize.global_position.x < compass_rest.global_position.x
		and compass_rest.global_position.x < compass_trade.global_position.x
		and compass_mobilize.global_position.y == compass_trade.global_position.y
		and compass_trade.get_global_rect().end.y <= compass.global_position.y,
		"The selected option appears in a horizontal row of columns above the compass")
	await create_timer(0.30).timeout
	_check(_spoon_points_at(compass, compass_rest), "The center option aligns with the spoon handle")
	if previous != null and next != null and compass_trade != null:
		_move_mouse(compass.get_global_rect().get_center())
		_send_mouse_button(compass.get_global_rect().get_center(), true)
		_move_mouse(compass_trade.get_global_rect().get_center(), MOUSE_BUTTON_MASK_LEFT)
		_send_mouse_button(compass_trade.get_global_rect().get_center(), false)
		await process_frame
		_check(session.get_selection() == "trade" and not _spoon_points_at(compass, compass_trade),
			"Dragging the spoon selects the right-hand column immediately while its handle eases toward it")
		await create_timer(0.30).timeout
		_check(_spoon_points_at(compass, compass_trade), "The handle finishes at the dragged target")
		await _click(compass_mobilize)
		await create_timer(0.30).timeout
		_check(_spoon_points_at(compass, compass_mobilize), "Clicking the left-hand column turns the spoon toward it")
		await _click(compass_trade)
		await _click(compass_trade)
		_check(session.get_selection() == "trade" and _button(view, "trade").button_pressed and compass_trade.button_pressed,
			"The option above the compass selects the matching strip and stays selected on a repeat click")
		await _click(previous)
		var read_story := _button(view, "ContinueStory")
		_check(read_story != null and read_story.disabled and session.get_stage() == 1,
			"The previous arrow opens the completed story for reading")
		await _click(next)
		rest = _button(view, "rest")
		_check(session.get_selection() == "trade" and session.get_state().materials == 12,
			"The next arrow returns to management without claiming the story reward twice")
	await _click(rest)
	await _click(rest, true)
	_check(session.get_stage() == 2 and session.get_state().materials == 17, "A real double-click confirms and advances once")
	_check(ledger == view.get_node("%LedgerBody") and supplies == view.get_node("%Supplies")
		and compass.is_visible_in_tree() and ledger.text.contains("民意加成"), "Persistent UI remains and posts the bonus live")
	_check(view.get_node("%Feedback").get_child_count() > 0, "Resource changes produce top-bar flytext")

	var repair := _button(view, "RepairShip")
	_check(harbor.visible and harbor.texture.resource_path.ends_with("stage_repair.png"),
		"Repair stage switches to its drydock and bastion masonry illustration")
	await _click(repair)
	var hammer := repair.find_child("Hammer", true, false) as AnimatedSprite2D
	_check(hammer != null and hammer.is_playing() and hammer.sprite_frames.get_frame_count(&"default") == 4,
		"A click plays the four delivered hammer frames")
	await _click(repair, true)
	_check(session.get_stage() == 2 and session.get_state().ship_hp.hull == 86 and session.get_state().materials == 15,
		"A double click repairs twice without advancing out of repair")
	await _click(_button(view, "RepairFort"))
	_check(session.get_state().fort_hp == 146 and session.get_state().materials == 14,
		"The other silhouette repairs the fort")

	await _click(next if next != null else start)
	_check(session.get_stage() == 3 and compass.is_visible_in_tree(), "Forge opens with the compass still visible")
	_check(harbor.visible and harbor.texture.resource_path.ends_with("stage_forge.png"),
		"Forge stage switches to its coastal arsenal foundry illustration")
	for kind in ammo_files:
		var option := _button(view, "Forge_" + kind)
		_check(option.icon != null and option.icon.resource_path.get_file() == ammo_files[kind],
			"Forge option shows the matching art for %s" % kind)
		await _click(option)
	var before: Dictionary = session.get_state()
	await _click(_button(view, "ForgeButton"))
	_check(session.is_forging() and start.disabled and (previous == null or previous.disabled)
		and view.get_node("%ForgeQte").visible,
		"Opening a batch shows one timing bar and locks phase advancement")
	_check(not _button(view, "ForgeButton").disabled and session.forge_attempts_left() == 1,
		"The forge button stays enabled until the timing result consumes the last attempt")
	_press_space()
	await process_frame
	var reward_popup := view.get_node("%Feedback").find_child("ForgeRewardPopup", true, false) as Label
	_check(reward_popup != null and reward_popup.visible,
		"D1: Stopping Forge QTE spawns floating reward feedback text")
	_check(not session.is_forging() and session.get_state().materials == before.materials - 3
		and session.get_state().ammo.round >= before.ammo.round + 8
		and session.get_state().ammo.chain >= before.ammo.chain + 8
		and session.get_state().ammo.grape >= before.ammo.grape + 2,
		"Space stops the shared timing bar and grants all selected ammunition")
	var receipts: Array = session.get_ledger().back().items
	_check(receipts.filter(func(entry: Dictionary) -> bool: return entry.stage == "forge").size() == 1,
		"One timing stop writes one batch receipt")

	_check(_button(view, "ForgeButton").disabled and _button(view, "Forge_chain").disabled
		and (view.get_node("%ForgeGuide") as Label).text.contains("次数已用尽"),
		"The forge displays its exhausted limit and greys out batch controls")
	await _click(start)
	await _click(start, true)
	_check(session.get_stage() == 4 and start.text == "经营结算" and not start.disabled,
		"Double-clicking the persistent advance button cannot skip the upgrade stage")
	_check(harbor.visible and harbor.texture.resource_path.ends_with("stage_upgrade.png"),
		"Upgrade stage displays its garrison drafting chamber illustration")
	if session.get_stage() != 4:
		await create_timer(0.9).timeout
		return
	var ship := _button(view, "Upgrade_B1_1")
	var fort := _button(view, "Upgrade_A1_1")
	var next_ship := _button(view, "Upgrade_B1_2")
	var top_ship := _button(view, "Upgrade_B1_3")
	var artisan := _button(view, "Upgrade_C2_1")
	_check(ship != null and fort != null and next_ship != null and top_ship != null and artisan != null,
		"The fortress, ship and management branches have real purchase buttons")
	if ship == null or fort == null or next_ship == null or top_ship == null or artisan == null:
		return
	_check(ship.is_visible_in_tree() and not ship.disabled and next_ship.disabled and top_ship.disabled,
		"An unbought branch offers only its first rank")
	var fort_two := _button(view, "Upgrade_A1_2")
	var fort_three := _button(view, "Upgrade_A1_3")
	_check(ship.tooltip_text.contains("舰体 100 → 110") and next_ship.tooltip_text.contains("船体 第 1 档")
		and fort.tooltip_text.contains("200 → 240") and fort.tooltip_text.contains("0% → 5%")
		and fort_two.tooltip_text.contains("5% → 10%") and fort_three.tooltip_text.contains("10% → 20%"),
		"Hover text gives before and after durability, the tiered reduction caps and the exact prerequisite")
	var tree := view.get_node("%UpgradeTree")
	var guide := tree.find_child("UpgradeControlsGuide", true, false) as Label
	_check(guide != null and guide.visible and guide.text.contains("单击") and guide.text.contains("双击") and guide.text.contains("右键"),
		"B7: Upgrade UI visibly displays single-click/double-click/right-click instructions")
	# B7: Single-click opens detail popup without changing state
	await _click(ship)
	_check(tree.is_detail_popup_open() and session.get_state().ship_level == 1 and not ship.disabled,
		"B7: Single-clicking an upgrade node opens its detail popup with no state change")
	# B7: Double-click purchases upgrade and closes detail popup
	await _click(ship, true)
	_check(not tree.is_detail_popup_open() and ship.disabled and not next_ship.disabled and top_ship.disabled
		and session.get_state().ship_level == 2 and ledger.text.contains("船体") and departures.is_empty(),
		"B7: Double-clicking purchases the upgrade, closes the popup, and opens the next rank")
	# B7: Right-click directly purchases without opening detail popup
	await _right_click(fort)
	_check(not tree.is_detail_popup_open() and session.get_state().fort_level == 2 and session.get_state().research == 6,
		"B7: Right-clicking directly upgrades without opening the detail popup")
	await _right_click(artisan)
	_check(not tree.is_detail_popup_open() and session.get_state().research == 7 and session.get_state().materials == 9,
		"C2 rank 1 spends 2 materials via right-click and immediately grants 1 research")
	await _click(previous)
	_check(session.get_stage() == 4 and not _button(view, "ForgeButton").is_visible_in_tree()
		and (view.get_node("%Story") as Label).text.contains("账本"), "Revisiting forge shows the history without offering another batch")
	await _click(next)
	_press_escape()
	await process_frame
	var pause_menu := view.find_child("PauseMenu", true, false) as Control
	var pause_settings := view.find_child("Settings", true, false) as Button
	_check(paused and pause_menu != null and pause_menu.visible and pause_settings != null
		and view.find_child("MainMenu", true, false) != null and view.find_child("Quit", true, false) != null,
		"Pressing Escape in management opens the shared pause menu with resume, settings, main menu and quit")
	if pause_settings != null:
		pause_settings.pressed.emit()
		await process_frame
		_press_escape()
		await process_frame
		_check(paused and pause_menu.visible, "Escape closes management pause settings back to the pause actions")
	_press_escape()
	await process_frame
	_check(not paused and pause_menu != null and not pause_menu.visible,
		"Pressing Escape again resumes management cleanly")
	await _click(start)
	await create_timer(0.95).timeout
	_check(departures.size() == 1 and departures[0].ship_level == 2 and not view.visible, "Settlement automatically leaves for battle once")


func _button(view: Control, node_name: String) -> Button:
	return view.find_child(node_name, true, false) as Button


func _spoon_points_at(compass: Control, choice: Button) -> bool:
	var spoon := compass.get_node_or_null("Spoon") as Sprite2D
	if spoon == null or not spoon.is_visible_in_tree():
		return false
	var target_direction := spoon.global_position.direction_to(choice.get_global_rect().get_center())
	var handle_tip := spoon.to_global(spoon.offset + Vector2(13.5, 62.5))
	return target_direction.dot(spoon.global_position.direction_to(handle_tip)) > 0.9999


func _click(button: Button, double_click: bool = false) -> void:
	_push_click(button.get_global_rect().get_center(), double_click)
	await process_frame
	await process_frame


func _right_click(button: Button) -> void:
	var point := button.get_global_rect().get_center()
	_move_mouse(point)
	_send_mouse_button(point, true, false, MOUSE_BUTTON_RIGHT)
	_send_mouse_button(point, false, false, MOUSE_BUTTON_RIGHT)
	await process_frame
	await process_frame


func _push_click(point: Vector2, double_click: bool = false) -> void:
	_move_mouse(point)
	_send_mouse_button(point, true, double_click)
	_send_mouse_button(point, false)


func _move_mouse(point: Vector2, buttons: int = 0) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	motion.button_mask = buttons
	root.push_input(motion, true)


func _send_mouse_button(point: Vector2, pressed: bool, double_click: bool = false, button_index: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	var click := InputEventMouseButton.new()
	click.position = point
	click.global_position = point
	click.button_index = button_index
	click.pressed = pressed
	click.double_click = double_click
	root.push_input(click, true)


func _press_space() -> void:
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_SPACE
		key.physical_keycode = KEY_SPACE
		key.pressed = pressed
		root.push_input(key, true)


func _press_escape() -> void:
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_ESCAPE
		key.physical_keycode = KEY_ESCAPE
		key.pressed = pressed
		root.push_input(key, true)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)
