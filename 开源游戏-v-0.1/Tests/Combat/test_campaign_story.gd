extends SceneTree

const Story := preload("res://Scripts/Combat/campaign_story.gd")
const Dialogue := preload("res://Scripts/ui/campaign_dialogue.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_briefing_branches()
	_test_cannon_branches()
	_test_seasonal_cards()
	_test_boss_hints()
	_test_endings()
	_test_dialogue_indent()
	print("Campaign story checks: %d/%d passed" % [_checks - _failures, _checks])
	quit(0 if _failures == 0 else 1)


func _test_dialogue_indent() -> void:
	var dialogue := Dialogue.new()
	root.add_child(dialogue)
	dialogue.open_intro(PackedStringArray(["头儿，水门底下可是你？\n　咱乡兵各守一头。"]))
	var body := dialogue.find_child("DialogueText", true, false) as Label
	_check(body.text == "　　头儿，水门底下可是你？\n　　咱乡兵各守一头。",
		"Each authored paragraph starts with exactly two full-width spaces")
	_check(body.autowrap_trim_flags & TextServer.BREAK_TRIM_START_EDGE_SPACES == 0,
		"Automatic line breaking preserves the first-line indentation")
	dialogue.free()


func _test_briefing_branches() -> void:
	var page_counts := [5, 4, 4, 4, 4, 4, 6]
	for battle_id in range(1, page_counts.size() + 1):
		var default_lines := Story.briefing(battle_id, {})
		var breach_lines := Story.briefing(battle_id, {}, true, 2)
		_check(default_lines.size() == page_counts[battle_id - 1], "Battle %d has its full briefing" % battle_id)
		_check((breach_lines[0] != default_lines[0]) == (battle_id > 1)
			and breach_lines.slice(1) == default_lines.slice(1),
			"Battle %d changes only its opening after an earlier breach, except for battle 1" % battle_id)

	var battle_seven := Story.briefing(7, {})
	var lookout := Story.briefing(7, {"A4": 1})
	var last_life := Story.briefing(7, {"A4": 2}, false, 1)
	_check(lookout[4].contains("同盯几船") and lookout.slice(0, 4) == battle_seven.slice(0, 4)
		and lookout[5] == battle_seven[5], "A4 replaces the fifth page of the revised battle 7 briefing")
	_check(last_life[0] == Story.briefing(7, {}, true)[0] and last_life.slice(1) == lookout.slice(1),
		"The final reserve triggers the battle 7 opening and combines with the lookout branch")
	_check(Story.briefing(6, {}, false, 1) == Story.briefing(6, {}),
		"The final reserve alone leaves battle 6 on its normal opening")


func _test_cannon_branches() -> void:
	var signatures := ["中道水门眼下还空着", "上下两翼敌台刚多架了新炮", "水门顶上新添那门炮刚架稳了"]
	var default_lines := Story.briefing(5, {})
	for rank in range(signatures.size()):
		var lines := Story.briefing(5, {"A2": rank}, false, -1, rank == 2)
		_check(lines.size() == 4 and lines[2].contains(signatures[rank]),
			"Battle 5 uses the A2 rank %d branch on page 3" % rank)
		_check(lines.slice(0, 2) == default_lines.slice(0, 2) and lines.slice(3) == default_lines.slice(3),
			"Battle 5 keeps the other pages for A2 rank %d" % rank)


func _test_seasonal_cards() -> void:
	var titles := ["抬关老爷", "宗祠春祭", "宗祠誓戒", "东瓯王庙官祭", "端午竞渡", "盐场迎神祭"]
	for after_battle in range(1, titles.size() + 1):
		var card := Story.seasonal_card(after_battle)
		var card_text: String = card.get("text", "")
		_check(card.get("title") == titles[after_battle - 1] and card_text.split("\n", false).size() == 3,
			"Rest %d has the approved three-line seasonal card" % after_battle)
	var spring := Story.seasonal_card(2)
	_check(spring.date == "立春" and spring.text.contains("循《族约》"),
		"The second seasonal card uses the 2B spring rite")
	_check(Story.seasonal_card(0).is_empty() and Story.seasonal_card(7).is_empty(),
		"Seasonal cards are only available for the six rests")


func _test_boss_hints() -> void:
	_check(Story.BOSS_LINES.size() == 4 and Story.BOSS_LINES.arrival.contains("黑帆")
		and Story.BOSS_LINES.telegraph.contains("亮红圈") and Story.BOSS_LINES.interrupted.contains("打哑了")
		and Story.BOSS_LINES.impact.contains("水花"), "Each Boss event has its own authored hint")


func _test_endings() -> void:
	var vigil: PackedStringArray = Story.ending("vigil").pages
	var dim: PackedStringArray = Story.ending("dim").pages
	var breach: PackedStringArray = Story.ending("breach").pages
	_check(vigil[1].ends_with("明年端午初晴，还一道去河渠看竞渡。"), "Vigil story uses the revised closing line")
	_check(dim[1].ends_with("往后入夜，还有谁来点灯啊……」"), "Dim story uses the revised closing line")
	_check(vigil.slice(2, -1) == dim.slice(2, -1) and "".join(vigil.slice(2, -1)).contains("迁界令")
		and vigil[-1] != dim[-1], "Both victories play the same three historical pages and distinct closing pages")
	_check(not "".join(breach).contains("迁界令") and breach[-1].contains("这一仗"),
		"Breach uses its private closing")


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: ", message)
