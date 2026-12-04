extends SceneTree

const Session := preload("res://Scripts/Management/management_session.gd")
const Rules := preload("res://Scripts/Management/management_rules.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	var session := Session.new()
	_check(session.retry_battle().ammo == {"round": 20, "chain": 30, "grape": 10},
		"Opening battle carries the three v2 ammunition stocks")
	_check_story_and_regular()
	_check_repair()
	_check_forge_and_departure()
	_check_chain_forge_rounding()
	_check_upgrade_exchange()
	_check_upgrade_workshops()
	_check_militia_reserve()
	_check_campaign_end()
	_check_battle_result_validation()
	_check_inferno_cost_scaling()
	print("Management checks: %d/%d passed" % [_checks - _failures, _checks])
	quit(0 if _failures == 0 else 1)


func _check_story_and_regular() -> void:
	var session := Session.new()
	_check(session.enter_rest(_result()), "Opening result is accepted")
	var initial: Dictionary = session.get_state()
	_check(initial.day == 1 and initial.materials == 10 and initial.research == 4
		and initial.ammo == {"round": 11, "chain": 10, "grape": 3},
		"Entering port grants warm lantern income before the player continues")
	_check(session.get_stage() == 0 and session.start_battle().is_empty()
		and not session.select("regular", "rest"), "Only story can be completed when rest opens")
	_check(session.advance_stage() and session.get_stage() == 1, "Story advances to management")
	_check(session.get_state().materials == 12 and _items(session).size() == 2
		and _items(session).back().delta == {"materials": 2}, "Continuing claims and immediately records today's free reward")
	_check(not session.advance_stage(), "Management requires the player to choose one option")
	var story_state: Dictionary = session.get_state()
	_check(session.select("regular", "trade") and session.select("regular", "rest")
		and session.get_state() == story_state and _items(session).size() == 2, "Single selection stays editable")
	_check(session.advance_stage() and session.get_stage() == 2, "Confirming management advances to repair")
	var managed: Dictionary = session.get_state()
	_check(managed.materials == 17 and managed.research == 9 and managed.light == 70
		and managed.ammo == {"round": 14, "chain": 15, "grape": 4}, "Warm recommendation applies base yield and bonus immediately")
	_check(_items(session).size() == 3 and _items(session).back().get("bonus_delta") == {"light": 5},
		"Recommendation records the additional yield separately")

	var cases := [
		{"light": 34, "id": "mobilize", "delta": {"materials": 3, "research": 2, "light": 8, "ammo": {"round": 6, "chain": 9, "grape": 3}}},
		{"light": 35, "id": "rest", "delta": {"materials": 5, "research": 5, "light": 10, "ammo": {"round": 3, "chain": 5, "grape": 1}}},
		{"light": 69, "id": "rest", "delta": {"materials": 5, "research": 5, "light": 10, "ammo": {"round": 3, "chain": 5, "grape": 1}}},
		{"light": 70, "id": "trade", "delta": {"materials": 7, "research": 3, "light": 8, "ammo": {"round": 3, "chain": 5, "grape": 1}}},
	]
	for fixture in cases:
		var tier_session := Session.new()
		var result := _result()
		result.light = fixture.light
		tier_session.enter_rest(result)
		tier_session.advance_stage()
		tier_session.select("regular", fixture.id)
		tier_session.advance_stage()
		var entry: Dictionary = _items(tier_session).back()
		_check(entry.delta == fixture.delta and entry.bonus_delta == {"light": 5}, "Recommendation at %d" % fixture.light)
	_check(Rules.port_income({"light": 70, "upgrade_ranks": {}})
		== {"materials": 8, "research": 5, "light": 0, "ammo": {"round": 4, "chain": 8, "grape": 2}},
		"Bright lantern income grants the final material, research and ammunition values")

	var card_rewards := [{"materials": 2}, {"light": 5}, {"ammo": {"chain": 3}}, {"materials": 2},
		{"light": 5}, {"ammo": {"round": 3}}]
	for battle_id in range(2, 7):
		var card_session := Session.new("normal", battle_id)
		card_session.enter_rest(_result(battle_id))
		card_session.advance_stage()
		_check(_items(card_session).back().delta == card_rewards[battle_id - 1], "Seasonal reward in battle %d" % battle_id)


func _check_repair() -> void:
	var session := Session.new()
	var result := _result()
	result.ship_hp.hull = 98
	result.ship_hp.guns = 0
	_enter_repair(session, result)
	_check(not session.repair("unknown"), "Invalid repair target cannot consume materials")
	_check(session.repair("ship") and session.get_state().ship_hp == {
		"hull": 100, "rigging": 45, "guns": 3, "rudder": 23, "ram": 37,
	},
		"Ship gains five percent per damaged part and stops at each cap")
	_check(session.repair("fort") and session.get_state().fort_hp == 146
		and session.get_state().materials == 15, "Each repair costs exactly one material")
	var repairs := _items(session).filter(func(entry: Dictionary) -> bool: return entry.stage == "repair")
	_check(repairs.size() == 2 and repairs[0].delta.ship_hp == {
		"hull": 2, "rigging": 3, "guns": 3, "rudder": 2, "ram": 2,
	}
		and repairs[1].delta == {"materials": -1, "fort_hp": 10}, "Each repair has an immediate ledger entry")
	for click in 6:
		_check(session.repair("fort"), "Fort can be repaired repeatedly")
	_check(session.get_state().fort_hp == 200 and not session.repair("fort")
		and session.get_state().materials == 9, "Repair is capped and full fort cannot be charged")
	for click in 9:
		_check(session.repair("ship"), "Ship remains repairable while materials last")
	_check(not session.repair("ship") and session.get_state().materials == 0, "An empty warehouse blocks repairs")
	var count := _items(session).size()
	_check(session.advance_stage() and _items(session).size() == count, "Advancing does not repost repairs")
	_check(not session.begin_forge(["round"]) and session.advance_stage(), "Zero materials blocks forging and allows skipping")
	_check(_items(session).back().stage == "forge" and _items(session).back().delta.is_empty(),
		"Skipping a stage with no activity records one line")
	_check(not _buy(session, "C2", 1), "Artisan exchange cannot spend materials the player doesn't have")


func _check_forge_and_departure() -> void:
	var session := Session.new()
	_enter_repair(session, _result())
	session.advance_stage()
	_check(session.get_stage() == 3 and _items(session).back().stage == "repair", "Optional repair is skippable")
	_check(not session.begin_forge([]) and not session.begin_forge(["round", "round"])
		and not session.begin_forge(["invalid"]), "Empty, duplicate and unknown ammunition choices are rejected")
	var kinds: Array[String] = ["round", "chain", "grape"]
	_check(session.begin_forge(kinds) and session.is_forging() and not session.advance_stage()
		and not session.begin_forge(["round"]), "One QTE locks the selected batch and holds the stage")
	kinds.clear()
	_check(not session.finish_forge(NAN) and session.finish_forge(0.5)
		and not session.finish_forge(0.5), "A valid stop settles the locked batch exactly once")
	_check(session.get_state().ammo == {"round": 26, "chain": 27, "grape": 7}
		and session.get_state().materials == 14, "Green applies the type-specific yield to the selected types")
	_check(_items(session).size() == 5 and _items(session).back().bonus_percent == 50, "The batch posts one ledger entry")
	_check(not session.begin_forge(["chain"]) and session.get_state().materials == 14,
		"One batch exhausts the default limit even when materials remain")
	var grades := [Vector2(0.36, 10), Vector2(0.9, 8)]
	for grade in grades:
		var new_session := Session.new()
		_enter_repair(new_session, _result())
		new_session.advance_stage()
		_check(new_session.begin_forge(["chain"]) and new_session.finish_forge(grade.x)
			and new_session.get_state().ammo.chain == 15 + int(grade.y),
			"Each QTE grade grants the expected ammunition")
	_check(session.advance_stage() and session.get_stage() == 4 and session.start_battle().is_empty(),
		"Departure waits for the final upgrade confirmation")
	_check(_buy(session, "A1", 1) and _items(session).back().delta == {
		"research": -2, "fort_level": 1, "fort_hp": 40,
	}, "A fortress node immediately spends research and adds forty durability")
	_check(_buy(session, "B1", 1) and session.get_state().ship_hp == {
		"hull": 86, "rigging": 52, "guns": 59, "rudder": 31, "ram": 45,
	},
		"One opportunity can purchase another branch while preserving existing damage")
	_check(session.advance_stage(), "Management can settle after multiple purchases")
	var start: Dictionary = session.start_battle()
	_check(start.get("battle_id") == 2 and start.get("fort_hp") == 200 and start.get("fort_level") == 2
		and start.get("ammo") == {"round": 26, "chain": 27, "grape": 7} and start.get("light") == 70,
		"BattleStart carries immediately settled resources and one automatic fort repair")
	if start.is_empty():
		return
	var retry_point := start.duplicate(true)
	start.ammo.round = 0
	_check(session.start_battle().is_empty() and session.retry_battle() == retry_point,
		"Only one battle starts and retry returns its immutable snapshot")
	var next_result := _result(2)
	next_result.light = 32
	_check(session.enter_rest(next_result) and session.get_stage() == 0 and session.get_state().light == 32
		and session.get_state().materials == 18, "The next rest grants the income of the new lantern tier")
	var days: Array = session.get_ledger()
	_check(days.size() == 2 and days[0].items.size() == 7 and days[1].items.size() == 1
		and days[1].auto_fort_repair == 24, "Phase receipts stay in their own day without replay")
	session.advance_stage()
	session.select("regular", "trade")
	session.advance_stage()
	session.advance_stage()
	_check(session.begin_forge(["chain"]) and session.finish_forge(0.9), "A new rest restores the forge allowance")


func _check_chain_forge_rounding() -> void:
	var rank_two := {"upgrade_ranks": {"C3": 2}}
	var yields := [Rules.forge_yield(rank_two, "round", 50), Rules.forge_yield(rank_two, "chain", 50),
		Rules.forge_yield(rank_two, "grape", 50)]
	_check(yields == [14, 15, 3], "Rank two and green output is [14, 15, 3], measured %s" % [yields])
	var unbonused := Rules.forge_yield(rank_two, "chain")
	_check(unbonused == 10, "Rank two still grants 10 chain on a missed QTE, measured %d" % unbonused)
	var unbonused_grape := Rules.forge_yield(rank_two, "grape")
	_check(unbonused_grape == 2, "Rank two grants 2 grape on a missed QTE at 50%% yield, measured %d" % unbonused_grape)


func _check_upgrade_exchange() -> void:
	var session := Session.new("easy")
	var first := _result()
	first.light = 75
	session.enter_rest(first)
	_check(not _buy(session, "C2", 1), "Research exchange only opens during the upgrade stage")
	_to_upgrade(session, "trade")
	var before := session.get_state()
	_check(not _buy(session, "C2", 2) and not _buy(session, "C5", 1)
		and not _buy(session, "C2", 0) and session.get_state() == before,
		"Missing prerequisites and unknown tiers cannot spend stock")
	_check(_buy(session, "C2", 1) and _buy(session, "C2", 2) and _buy(session, "C2", 3)
		and session.get_state().materials == 6 and session.get_state().research == 15,
		"Three sequential exchanges charge 2/4/9 materials and yield 6 research")
	_check(_buy(session, "C1", 1) and _buy(session, "C1", 2) and _buy(session, "C1", 3)
		and session.get_state().light == 83 and session.get_state().materials == 6,
		"Market ranks stack without paying their income early")
	session.advance_stage()
	var start := session.start_battle()
	_check(start.get("upgrade_ranks", {}) == {"C1": 3, "C2": 3}, "The purchased ranks travel in the next battle snapshot")
	var second := _result(2)
	second.light = 34
	_check(session.enter_rest(second) and session.get_state().materials == 15
		and session.get_state().light == 36 and session.get_state().research == 12
		and session.get_state().ammo == {"round": 10, "chain": 8, "grape": 3},
		"Market bonuses stack on the entering tier's income before changing lantern level")
	_to_upgrade(session)
	var unspent := session.get_state()
	_check(not _buy(session, "C2", 3) and session.get_state() == unspent,
		"A previously bought exchange cannot be bought again in a later rest")


func _check_upgrade_workshops() -> void:
	var session := Session.new("easy")
	for battle_id in range(1, 3):
		var result := _result(battle_id)
		result.light = 75
		session.enter_rest(result)
		_to_upgrade(session)
		if battle_id == 1:
			_check(_buy(session, "A5", 1) and _buy(session, "A5", 2)
				and _buy(session, "A4", 1)
				and _buy(session, "C3", 1) and _buy(session, "C3", 2) and not _buy(session, "C3", 3),
				"Unaffordable research purchases are rejected")
		else:
			_check(_buy(session, "C3", 3) and _buy(session, "C4", 1), "Forge and repair upgrades can share the same opportunity")
		session.advance_stage()
		session.start_battle()
	var third := _result(3)
	third.light = 75
	session.enter_rest(third)
	_enter_regular(session)
	_check(session.repair("ship") and session.get_state().ship_hp == {
		"hull": 83, "rigging": 46, "guns": 53, "rudder": 23, "ram": 37,
	} and is_equal_approx(float(session.get_state().repair_frac.ship.rudder), 0.8),
		"The first repair rank cures seven percent with fractional carry instead of roundi")
	session.advance_stage()
	var before: Dictionary = session.get_state().ammo
	_check(session.begin_forge(["round", "chain", "grape"]) and session.finish_forge(0.5)
		and session.begin_forge(["chain"]) and session.finish_forge(0.9) and not session.begin_forge(["round"])
		and session.get_state().ammo == {"round": before.round + 15, "chain": before.chain + 26, "grape": before.grape + 3},
		"Rank three adds a second batch and applies cumulative output before QTE rounding")
	session.advance_stage()
	_check(_buy(session, "C4", 2), "The second repair rank can be purchased in the next opportunity")
	session.advance_stage()
	session.start_battle()
	_enter_repair(session, _result(4))
	_check(session.repair("ship") and session.get_state().ship_hp == {
		"hull": 85, "rigging": 47, "guns": 54, "rudder": 24, "ram": 38,
	} and is_equal_approx(float(session.get_state().repair_frac.ship.rudder), 0.6),
		"Both repair ranks together restore nine percent with exact fractional carry")
	_check(session.repair("ship") and session.get_state().ship_hp.rudder == 28
		and is_equal_approx(float(session.get_state().repair_frac.ship.rudder), 0.2),
		"A second 9%% repair carries 0.6 + 3.6 = 4.2 (+4 rudder, carry 0.2) without rounding drift")


func _check_militia_reserve() -> void:
	var session := Session.new()
	session.enter_rest(_result())
	_to_upgrade(session)
	_check(_buy(session, "B3", 1) and _buy(session, "B3", 2)
		and session.get_state().defeats_left == 2, "Early militia ranks do not grant extra defeats")
	session.advance_stage()
	session.start_battle()
	session.enter_rest(_result(2))
	_to_upgrade(session)
	_check(_buy(session, "B3", 3) and not _buy(session, "B3", 3) and session.get_state().defeats_left == 3,
		"The final militia rank grants exactly one extra defeat reserve")
	session.advance_stage()
	var start := session.start_battle()
	_check(start.get("defeats_left") == 3 and session.retry_battle() == start,
		"BattleStart and retry carry the same extra reserve")


func _check_campaign_end() -> void:
	var session := Session.new()
	for battle_id in range(1, 7):
		_check(session.enter_rest(_result(battle_id)), "Each of the first six results opens one rest")
		_to_upgrade(session)
		_check(session.advance_stage() and session.start_battle().get("battle_id") == battle_id + 1,
			"Each upgrade opportunity can advance to the next battle")
	var before := session.get_state()
	_check(session.enter_rest(_result(7)) and not session.is_resting()
		and session.retry_battle().is_empty() and session.start_battle().is_empty()
		and not _buy(session, "A1", 1) and session.get_state().materials == before.materials,
		"Battle seven closes the campaign without issuing a seventh upgrade or port income")


func _check_battle_result_validation() -> void:
	var session := Session.new("hard", 3)
	var opening: Dictionary = session.retry_battle()
	_check(opening.battle_id == 3 and opening.difficulty == "hard", "Opening ID and difficulty are supplied")
	_check(not session.enter_rest(_result(4)), "Future result cannot skip a battle")
	var malformed := _result(3)
	malformed.ammo.round = -1
	_check(not session.enter_rest(malformed), "Negative ammunition result is rejected")
	malformed = _result(3)
	malformed.ship_hp.guns = 900
	_check(not session.enter_rest(malformed), "Unrepresentable durability is rejected")
	malformed = _result(3)
	malformed.ship_hp.erase("rudder")
	_check(not session.enter_rest(malformed), "A partially populated five-part result is rejected")
	malformed = _result(3)
	malformed.won = "true"
	_check(not session.enter_rest(malformed), "Non-boolean victory is rejected")
	_check(session.retry_battle() == opening and session.get_ledger().is_empty(), "Invalid inputs leave the battle retryable")
	_check(session.enter_rest(_result(3)) and not session.enter_rest(_result(3)), "The expected result is accepted only once")
	session.advance_stage()
	var state_copy: Dictionary = session.get_state()
	state_copy.ammo.round = 0
	var ledger_copy: Array = session.get_ledger()
	ledger_copy[0].items.clear()
	_check(session.get_state().ammo.round == 11 and session.get_state().ammo.chain == 13
		and _items(session).size() == 2, "Snapshots cannot mutate stock or ledger")
	var legacy_session := Session.new()
	var legacy := _result()
	legacy.fort_hp = 68
	legacy.ship_hp = {"hull": 76, "rigging": 52, "guns": 49}
	_check(legacy_session.enter_rest(legacy) and legacy_session.get_state().fort_hp == 136
		and legacy_session.get_state().ship_hp == {"hull": 76, "rigging": 39, "guns": 49, "rudder": 40, "ram": 40},
		"Legacy three-part results keep the old fortress and sail ratios and preserve untouched parts")


func _check_inferno_cost_scaling() -> void:
	var session := Session.new("inferno", 1, {}, 1.2, 1.3)
	var opening: Dictionary = session.retry_battle()
	_check(opening.difficulty == "inferno" and is_equal_approx(opening.cost_multiplier, 1.2)
		and is_equal_approx(opening.enemy_hull_multiplier, 1.3)
		and opening.light == 45 and opening.defeats_left == 1,
		"Inferno session starts with hard baseline and configured 1.2x/1.3x multipliers")
	var result := _result()
	result.light = 45
	result.defeats_left = 1
	result.fort_hp = 100
	_enter_repair(session, result)
	# 1.2x fractional debt: 5 repairs of base 1 deduct [1, 1, 1, 1, 2] -> total 6 (no 1->2 jump!)
	var start_mat: int = session.get_state().materials
	var expected_deductions := [1, 1, 1, 1, 2]
	var expected_debts := [0.2, 0.4, 0.6, 0.8, 0.0]
	var prev_mat := start_mat
	for step in range(5):
		_check(session.repair("fort"), "Inferno 1.2x repair %d succeeds" % (step + 1))
		var st := session.get_state()
		var spent: int = prev_mat - st.materials
		prev_mat = st.materials
		_check(spent == expected_deductions[step]
			and is_equal_approx(Rules.cost_debt(st, "materials"), expected_debts[step]),
			"Inferno 1.2x repair %d spends %d and keeps debt %.1f (actual spent=%d debt=%.2f)" % [
				step + 1, expected_deductions[step], expected_debts[step], spent, Rules.cost_debt(st, "materials")])
	_check(start_mat - prev_mat == 6, "Five 1.2x repairs spend exactly 6 materials total")
	session.advance_stage()
	var mat_before_forge: int = session.get_state().materials
	_check(is_equal_approx(Rules.exact_forge_batch_cost(session.get_state(), 3), 3.6)
		and session.begin_forge(["round", "chain", "grape"]) and session.finish_forge(0.5)
		and session.get_state().materials == mat_before_forge - 3
		and is_equal_approx(Rules.cost_debt(session.get_state(), "materials"), 0.6),
		"Inferno 1.2x 3-kind forge batch charges 3.6 (deducts 3, carries 0.6 debt)")
	session.advance_stage()
	var res_before_upgrade: int = session.get_state().research
	var mat_before_c2: int = session.get_state().materials
	_check(_buy(session, "A1", 1) and session.get_state().research == res_before_upgrade - 2
		and is_equal_approx(Rules.cost_debt(session.get_state(), "research"), 0.4),
		"Inferno 1.2x A1 rank 1 charges 2.4 research (deducts 2, carries 0.4 debt)")
	# C2 rank 1 base 2 -> 2.4 materials + 0.6 existing debt = 3.0 -> deducts 3, clears debt!
	_check(_buy(session, "C2", 1) and session.get_state().materials == mat_before_c2 - 3
		and is_equal_approx(Rules.cost_debt(session.get_state(), "materials"), 0.0),
		"Inferno 1.2x C2 rank 1 (2.4) combines with 0.6 debt to deduct 3 and clear debt")
	# Values above 1.3 clamp cleanly to INFERNO_MAX_MULTIPLIER (1.3)
	var maxed := Session.new("inferno", 1, {}, 2.0, 2.0)
	_check(is_equal_approx(maxed.get_state().cost_multiplier, 1.3)
		and is_equal_approx(maxed.get_state().enemy_hull_multiplier, 1.3)
		and is_equal_approx(Rules.exact_forge_batch_cost(maxed.get_state(), 3), 3.9),
		"Inferno multipliers clamp at the new 1.3 ceiling")
	# B4 & B5 upgrade purchases and cumulative effects
	var b_session := Session.new("easy")
	for battle_id in range(1, 4):
		var r := _result(battle_id)
		r.light = 75
		b_session.enter_rest(r)
		_to_upgrade(b_session)
		if battle_id == 1:
			_check(_buy(b_session, "B4", 1) and _buy(b_session, "B4", 2), "B4 Ship Cannon ranks 1-2 cost 3/5 research")
		elif battle_id == 2:
			_check(_buy(b_session, "B5", 1) and _buy(b_session, "B5", 2) and _buy(b_session, "B5", 3),
				"B5 Field Artisans ranks 1-3 cost 2/2/2 research")
		b_session.advance_stage()
		b_session.start_battle()
	var eff := Rules.Upgrades.battle_effects(b_session.get_state().upgrade_ranks)
	_check(int(eff.get("player_damage_pct", 0)) == 25 and int(eff.get("field_repair_rank", 0)) == 3,
		"B4 and B5 deliver +25% player damage and rank 3 field repair")


func _enter_repair(session: Session, result: Dictionary) -> void:
	session.enter_rest(result)
	_enter_regular(session)


func _enter_regular(session: Session, choice: String = "rest") -> void:
	session.advance_stage()
	session.select("regular", choice)
	session.advance_stage()


func _to_upgrade(session: Session, choice: String = "rest") -> void:
	_enter_regular(session, choice)
	session.advance_stage()
	session.advance_stage()


func _buy(session: Session, branch: String, rank: int) -> bool:
	return session.has_method("purchase_upgrade") and bool(session.call("purchase_upgrade", branch, rank))


func _items(session: Session) -> Array:
	return session.get_ledger().back().items


func _result(battle_id: int = 1) -> Dictionary:
	return {
		"battle_id": battle_id, "won": true, "light": 60, "defeats_left": 2,
		"ammo": {"round": 8, "chain": 4, "grape": 2},
		"ship_hp": {"hull": 76, "rigging": 42, "guns": 49, "rudder": 21, "ram": 35}, "fort_hp": 136,
	}


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)
