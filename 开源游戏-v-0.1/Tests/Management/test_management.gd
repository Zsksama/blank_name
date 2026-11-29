extends SceneTree

const Session := preload("res://Scripts/Management/management_session.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	var session := Session.new()
	_check(session.retry_battle().ammo == {"round": 20, "chain": 30, "grape": 10},
		"Opening battle carries the three v2 ammunition stocks")
	_check_story_and_regular()
	_check_repair()
	_check_forge_and_departure()
	_check_battle_result_validation()
	print("Management checks: %d/%d passed" % [_checks - _failures, _checks])
	quit(0 if _failures == 0 else 1)


func _check_story_and_regular() -> void:
	var session := Session.new()
	_check(session.enter_rest(_result()), "Opening result is accepted")
	var initial: Dictionary = session.get_state()
	_check(initial.day == 1 and initial.materials == 4 and initial.research == 1,
		"Returning from battle opens the day without posting a second fixed yield")
	_check(session.get_stage() == 0 and session.start_battle().is_empty()
		and not session.select("regular", "rest"), "Only story can be completed when rest opens")
	_check(session.advance_stage() and session.get_stage() == 1, "Story advances to management")
	_check(session.get_state().materials == 6 and _items(session).size() == 1
		and _items(session)[0].delta == {"materials": 2}, "Continuing claims and immediately records today's free reward")
	_check(not session.advance_stage(), "Management requires the player to choose one option")
	var story_state: Dictionary = session.get_state()
	_check(session.select("regular", "trade") and session.select("regular", "rest")
		and session.get_state() == story_state and _items(session).size() == 1, "Single selection stays editable")
	_check(session.advance_stage() and session.get_stage() == 2, "Confirming management advances to repair")
	var managed: Dictionary = session.get_state()
	_check(managed.materials == 11 and managed.research == 7 and managed.light == 70
		and managed.ammo == {"round": 11, "chain": 9, "grape": 3}, "Warm recommendation applies base yield and bonus immediately")
	_check(_items(session).size() == 2 and _items(session)[1].bonus_delta == {"research": 1},
		"Recommendation records the additional yield separately")

	var cases := [
		{"light": 34, "id": "mobilize", "delta": {"materials": 4, "research": 2, "ammo": {"round": 8, "chain": 9, "grape": 3}}},
		{"light": 35, "id": "rest", "delta": {"materials": 5, "research": 6, "light": 10, "ammo": {"round": 3, "chain": 5, "grape": 1}}},
		{"light": 69, "id": "rest", "delta": {"materials": 5, "research": 6, "light": 10, "ammo": {"round": 3, "chain": 5, "grape": 1}}},
		{"light": 70, "id": "trade", "delta": {"materials": 15, "research": 3, "ammo": {"round": 3, "chain": 5, "grape": 1}}},
	]
	for fixture in cases:
		var tier_session := Session.new()
		var result := _result()
		result.light = fixture.light
		tier_session.enter_rest(result)
		tier_session.advance_stage()
		tier_session.select("regular", fixture.id)
		tier_session.advance_stage()
		_check(_items(tier_session)[1].delta == fixture.delta, "Recommendation and lamp yield at %d" % fixture.light)

	var card_rewards := [{"materials": 2}, {"light": 5}, {"ammo": {"round": 3}}, {"materials": 2}, {"light": 5}]
	for battle_id in range(2, 6):
		var card_session := Session.new("normal", battle_id)
		card_session.enter_rest(_result(battle_id))
		card_session.advance_stage()
		_check(_items(card_session)[0].delta == card_rewards[battle_id - 1], "Seasonal reward in battle %d" % battle_id)


func _check_repair() -> void:
	var session := Session.new()
	var result := _result()
	result.ship_hp.hull = 98
	_enter_repair(session, result)
	_check(not session.repair("unknown"), "Invalid repair target cannot consume materials")
	_check(session.repair("ship") and session.get_state().ship_hp == {"hull": 100, "rigging": 56, "guns": 52},
		"Ship gains five percent per damaged part and stops at each cap")
	_check(session.repair("fort") and session.get_state().fort_hp == 73
		and session.get_state().materials == 9, "Each repair costs exactly one material")
	_check(_items(session).size() == 4 and _items(session)[2].delta.ship_hp == {"hull": 2, "rigging": 4, "guns": 3}
		and _items(session)[3].delta == {"materials": -1, "fort_hp": 5}, "Each repair has an immediate ledger entry")
	for click in 6:
		_check(session.repair("fort"), "Fort can be repaired repeatedly")
	_check(session.get_state().fort_hp == 100 and not session.repair("fort")
		and session.get_state().materials == 3, "Repair is capped and full fort cannot be charged")
	for click in 3:
		_check(session.repair("ship"), "Ship remains repairable while materials last")
	_check(not session.repair("ship") and session.get_state().materials == 0, "An empty warehouse blocks repairs")
	var count := _items(session).size()
	_check(session.advance_stage() and _items(session).size() == count, "Advancing does not repost repairs")
	_check(not session.begin_forge(["round"]) and session.advance_stage(), "Zero materials blocks forging and allows skipping")
	_check(_items(session).back().stage == "forge" and _items(session).back().delta.is_empty(),
		"Skipping a stage with no activity records one line")


func _check_forge_and_departure() -> void:
	var session := Session.new()
	_enter_repair(session, _result())
	session.advance_stage()
	_check(session.get_stage() == 3 and _items(session)[2].stage == "repair", "Optional repair is skippable")
	_check(not session.begin_forge([]) and not session.begin_forge(["round", "round"])
		and not session.begin_forge(["invalid"]), "Empty, duplicate and unknown ammunition choices are rejected")
	var kinds: Array[String] = ["round", "chain", "grape"]
	_check(session.begin_forge(kinds) and session.is_forging() and not session.advance_stage()
		and not session.begin_forge(["round"]), "One QTE locks the selected batch and holds the stage")
	kinds.clear()
	_check(not session.finish_forge(NAN) and session.finish_forge(0.5)
		and not session.finish_forge(0.5), "A valid stop settles the locked batch exactly once")
	_check(session.get_state().ammo == {"round": 23, "chain": 27, "grape": 9}
		and session.get_state().materials == 8, "Green grants 50 percent to all three selected types")
	_check(_items(session).size() == 4 and _items(session)[3].bonus_percent == 50, "The batch posts one ledger entry")
	_check(session.begin_forge(["chain"]) and session.finish_forge(0.36)
		and session.get_state().ammo.chain == 42, "Yellow grants 25 percent in a subsequent batch")
	_check(session.begin_forge(["grape"]) and session.finish_forge(0.9)
		and session.get_state().ammo.grape == 13, "White grants the base amount")
	_check(session.advance_stage() and session.get_stage() == 4 and session.start_battle().is_empty(),
		"Departure waits for the final upgrade confirmation")
	_check(session.select("upgrade", "upgrade_fort") and session.get_state().fort_level == 1,
		"Upgrade selection does not spend research until confirmed")
	_check(session.advance_stage() and _items(session).back().delta == {
		"research": -5, "fort_level": 1, "fort_hp": 20,
	}, "Upgrade price and durability are applied before departure")
	var start: Dictionary = session.start_battle()
	_check(start.get("battle_id") == 2 and start.get("fort_hp") == 100 and start.get("fort_level") == 2
		and start.get("ammo") == {"round": 23, "chain": 42, "grape": 13} and start.get("light") == 70,
		"BattleStart carries immediately settled resources and one automatic fort repair")
	var retry_point := start.duplicate(true)
	start.ammo.round = 0
	_check(session.start_battle().is_empty() and session.retry_battle() == retry_point,
		"Only one battle starts and retry returns its immutable snapshot")
	var next_result := _result(2)
	next_result.light = 32
	_check(session.enter_rest(next_result) and session.get_stage() == 0 and session.get_state().light == 32
		and session.get_state().materials == 6, "The next rest applies only the battle result and opens a fresh story")
	var days: Array = session.get_ledger()
	_check(days.size() == 2 and days[0].items.size() == 7 and days[1].items.is_empty()
		and days[1].auto_fort_repair == 12, "Phase receipts stay in their own day without replay")


func _check_battle_result_validation() -> void:
	var session := Session.new("hard", 7)
	var opening: Dictionary = session.retry_battle()
	_check(opening.battle_id == 7 and opening.difficulty == "hard", "Opening ID and difficulty are supplied")
	_check(not session.enter_rest(_result(8)), "Future result cannot skip a battle")
	var malformed := _result(7)
	malformed.ammo.round = -1
	_check(not session.enter_rest(malformed), "Negative ammunition result is rejected")
	malformed = _result(7)
	malformed.ship_hp.guns = 900
	_check(not session.enter_rest(malformed), "Unrepresentable durability is rejected")
	malformed = _result(7)
	malformed.won = "true"
	_check(not session.enter_rest(malformed), "Non-boolean victory is rejected")
	_check(session.retry_battle() == opening and session.get_ledger().is_empty(), "Invalid inputs leave the battle retryable")
	_check(session.enter_rest(_result(7)) and not session.enter_rest(_result(7)), "The expected result is accepted only once")
	session.advance_stage()
	var state_copy: Dictionary = session.get_state()
	state_copy.ammo.round = 0
	var ledger_copy: Array = session.get_ledger()
	ledger_copy[0].items.clear()
	_check(session.get_state().ammo.round == 8 and _items(session).size() == 1, "Snapshots cannot mutate stock or ledger")


func _enter_repair(session: Session, result: Dictionary) -> void:
	session.enter_rest(result)
	session.advance_stage()
	session.select("regular", "rest")
	session.advance_stage()


func _items(session: Session) -> Array:
	return session.get_ledger().back().items


func _result(battle_id: int = 1) -> Dictionary:
	return {
		"battle_id": battle_id, "won": true, "light": 60, "defeats_left": 2,
		"ammo": {"round": 8, "chain": 4, "grape": 2},
		"ship_hp": {"hull": 76, "rigging": 52, "guns": 49}, "fort_hp": 68,
	}


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)