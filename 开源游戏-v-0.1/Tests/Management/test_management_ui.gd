extends SceneTree

const MANAGEMENT := "res://Scenes/Management/management.tscn"
const SESSION := "res://Scripts/Management/management_session.gd"

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var view := (load(MANAGEMENT) as PackedScene).instantiate() as Control
	var session = (load(SESSION) as Script).new()
	var departures: Array[Dictionary] = []
	view.battle_started.connect(func(snapshot: Dictionary) -> void: departures.append(snapshot))
	session.enter_rest({
		"battle_id": 1, "won": true, "light": 60, "defeats_left": 2,
		"ammo": {"round": 20, "chain": 30, "grape": 10},
		"ship_hp": {"hull": 76, "rigging": 52, "guns": 49}, "fort_hp": 68,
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
	print("Management UI checks: %d/%d passed" % [_checks - _failures, _checks])
	quit(0 if _failures == 0 else 1)


func _play_rest(view: Control, session: RefCounted, departures: Array[Dictionary], story: Button) -> void:
	var start := _button(view, "StartBattle")
	var ledger := view.get_node("%LedgerBody") as RichTextLabel
	var compass := view.get_node("%Compass") as Control
	var supplies := view.get_node("%Supplies") as Control
	_check(start.text == "下一阶段" and compass.is_visible_in_tree(), "The persistent UI is present on story")
	await _click(story)
	_check(session.get_stage() == 1 and start.disabled, "Continue advances once and management requires a choice")
	var rest := _button(view, "rest")
	await _click(rest)
	_check(session.get_stage() == 1 and rest.button_pressed and session.get_state().materials == 6,
		"A real single click selects without settling")
	await _click(_button(view, "NextChoice"))
	_check(session.get_selection() == "trade" and _button(view, "trade").button_pressed, "Right arrow changes the selected option")
	await _click(_button(view, "PreviousChoice"))
	_check(session.get_selection() == "rest", "Left arrow changes selection back")
	await _click(rest)
	await _click(rest, true)
	_check(session.get_stage() == 2 and session.get_state().materials == 11, "A real double-click confirms and advances once")
	_check(ledger == view.get_node("%LedgerBody") and supplies == view.get_node("%Supplies")
		and compass.is_visible_in_tree() and ledger.text.contains("民意加成"), "Persistent UI remains and posts the bonus live")
	_check(view.get_node("%Feedback").get_child_count() > 0, "Resource changes produce top-bar flytext")

	var repair := _button(view, "RepairShip")
	await _click(repair)
	var hammer := repair.find_child("Hammer", true, false) as AnimatedSprite2D
	_check(hammer != null and hammer.is_playing() and hammer.sprite_frames.get_frame_count(&"default") == 4,
		"A click plays the four delivered hammer frames")
	await _click(repair, true)
	_check(session.get_stage() == 2 and session.get_state().ship_hp.hull == 86 and session.get_state().materials == 9,
		"A double click repairs twice without advancing out of repair")
	await _click(_button(view, "RepairFort"))
	_check(session.get_state().fort_hp == 73 and session.get_state().materials == 8,
		"The other silhouette repairs the fort")

	await _click(start)
	_check(session.get_stage() == 3 and compass.is_visible_in_tree(), "Forge opens with the compass still visible")
	for kind in ["round", "chain", "grape"]:
		await _click(_button(view, "Forge_" + kind))
	var before: Dictionary = session.get_state()
	await _click(_button(view, "ForgeButton"))
	_check(session.is_forging() and start.disabled and view.get_node("%ForgeQte").visible,
		"Opening a batch shows one timing bar and locks phase advancement")
	_press_space()
	await process_frame
	_check(not session.is_forging() and session.get_state().materials == before.materials - 3
		and session.get_state().ammo.round >= before.ammo.round + 8
		and session.get_state().ammo.chain >= before.ammo.chain + 12
		and session.get_state().ammo.grape >= before.ammo.grape + 4,
		"Space stops the shared timing bar and grants all selected ammunition")
	var receipts: Array = session.get_ledger().back().items
	_check(receipts.filter(func(entry: Dictionary) -> bool: return entry.stage == "forge").size() == 1,
		"One timing stop writes one batch receipt")

	await _click(_button(view, "Forge_chain"))
	await _click(_button(view, "ForgeButton"))
	_push_click(view.get_node("%ForgeQte").get_global_rect().get_center())
	await process_frame
	_check(not session.is_forging() and session.get_state().materials == before.materials - 4,
		"A left click stops a later batch without repeating the first")
	await _click(start)
	await _click(start, true)
	_check(session.get_stage() == 4 and start.text == "经营结算" and not start.disabled,
		"Double-clicking the persistent advance button cannot skip the upgrade stage")
	if session.get_stage() != 4:
		await create_timer(0.9).timeout
		return
	var ship := _button(view, "upgrade_ship")
	await _click(ship)
	_check(session.get_state().ship_level == 1 and departures.is_empty(), "Selecting an upgrade previews it")
	await _click(ship, true)
	_check(session.get_state().ship_level == 2 and ledger.text.contains("升级战船"),
		"Double-clicking the upgrade applies it and writes the final ledger entry")
	await create_timer(0.95).timeout
	_check(departures.size() == 1 and departures[0].ship_level == 2 and not view.visible, "Settlement automatically leaves for battle once")


func _button(view: Control, node_name: String) -> Button:
	return view.find_child(node_name, true, false) as Button


func _click(button: Button, double_click: bool = false) -> void:
	_push_click(button.get_global_rect().get_center(), double_click)
	await process_frame
	await process_frame


func _push_click(point: Vector2, double_click: bool = false) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input(motion, true)
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = point
		click.global_position = point
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.double_click = pressed and double_click
		root.push_input(click, true)


func _press_space() -> void:
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_SPACE
		key.physical_keycode = KEY_SPACE
		key.pressed = pressed
		root.push_input(key, true)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)
