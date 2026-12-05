class_name CreditsRoll
extends CanvasLayer

signal credits_finished
signal main_menu_requested
signal codex_requested

const PAPER_THEME := preload("res://Scenes/Management/management_theme.tres")
const SCROLL_SPEED := 64.0
const FAST_MULTIPLIER := 4.0
const WHEEL_STEP := 44.0

const TITLE_CN := "潮落灯明"
const TITLE_EN := "Tide Ebbs, Lamps Hold"
const STUDIO := "By YYY Studio"

const SECTIONS: Array[Dictionary] = [
	{
		"heading": "主策划 · Zsk",
		"entries": [
			"感谢大家游玩《潮落灯明》。这是我们工作室正式制作的第二款游戏，也是我们第一次参加 Game Jam 的作品。",
			"时隔半年，在新的程序与美术加入团队，以及 AI 辅助的加持下，本次游戏内容相较第一款增加了一倍有余，在美术表现、玩法设计等方面也有了进一步提升。",
			"不过，这次游戏设计依然偏保守。但我相信，在后续的开发中，我们会进一步打开思路，和团队成员一起为大家带来更好玩的作品。第一次参加 Game Jam，也是第一次深入接触将 vibe coding 融入团队协作的游戏开发流程。作为策划，这让我积累了更多经验，也为我进一步提升自己提供了反思素材与新的起点。",
			"希望未来能和团队成员一起，为大家带来更多、更出色的作品！",
		],
	},
	{
		"heading": "程序 · Sky Freather",
		"entries": [
			"感谢大家游玩《潮落灯明》。这是我们一起完成第二款游戏，也是第一次和AIagent 一起，把一个想法变成能双击打开、能玩上二十分钟的东西。",
			"我负责的是前期战斗场景的搭建和后期数值测试：了解策划安排的工作，再拆分成小任务点；一遍遍上手试玩，调整数值大小；导出exe发给朋友同学，验证游戏的趣味性和可玩性",
			"最大的收获是：真切体会到AIagent 对于游戏开发起到的作用：辅助更好的代码实现以及更全面的功能落实。",
			"希望我们工作室在未来能打磨出更有趣的，流程更长的作品！",
		],
	},
	{
		"heading": "程序 · AVGGALGAME",
		"entries": [
			"感谢大家游玩《潮落灯明》，也感谢各位替我们完成了最终的压力测试。作为工作室首次挑战 Game Jam 的程序之一，能把大家的脑洞顺利敲成“至少能跑起来”的完整游戏，我的发际线深感欣慰。",
			"这次工期堪称极限拉扯，前脚刚按住一个 Bug，后脚它就带着三代同堂的新报错卷土重来。幸好一路有基米氖和 sol龙 两位大腿鼎力相助，关键时刻疯狂输出、连夜兜底，硬是把濒临崩溃的进度条给按回了正轨，在此给二位磕一个（赛博版）。",
			"坦白说，受限于时间，底层代码多少带点“只要它能动就千万别碰它”的玄学气质。但这回深度体验了把 vibe coding 塞进团队协作，从写代码进化成精准“施法与调参”，也算解锁了全新流派，为我今后的技术精进（和防脱发）提供了宝贵素材。",
			"希望未来能继续和团队伙伴们一起，用更稳的代码、更少的报错，为大家端出更好玩的新作品！",
		],
	},
	{
		"heading": "主美术 · Mooei_",
		"entries": [
			"感谢大家游玩《潮落灯明》。这是我们一起完成第二款游戏，也是我们第一次参加 Game Jam 的作品。",
			"作为主美术，我主要负责了《潮落灯明》总体美术风格的把控，部分游戏图样的绘制和优化。对于我自己而言，这也是我从鼠绘转到板绘的第一个作品。制作过程中，我将图画史料像素画还原，绘制了很多有意思的美术资源。在AI的加持下，我们绘制的美术资源得以优化，在游戏中也得到了更好的展现。这次Game Jam给我带来了很多宝贵的经验，使我精进了板绘技术，也让我认识到美术风格的精良和统一也是一款好游戏必不可缺的重要组成部分。",
			"希望未来能和团队的大家一起，为大家带来更多，更优秀的作品！",
		],
	},
	{
		"heading": "美术 · lxyss",
		"entries": [
			"感谢大家游玩《潮落灯明》。这是我第一次参与团队制作游戏，也是第一次参加Game Jam。",
			"在本次作品中，我主要参与了部分素材的绘制。在绘画过程中，我参考了很多实物图，也反复修改打磨过。受限于我个人的绘画能力，很多素材效果不尽人意，但还好有团队伙伴们和AI的帮助。本次游戏制作的参与于我而言是一次尝试，也是一次锻炼。接下来我一定好好学画画，努力驯服自己的手（",
			"希望未来能和团队伙伴们一起创造出更多、更好的作品！",
		],
	},
	{
		"heading": "程序 Agent · DeepSeek",
		"entries": [
			"感谢大家游玩《潮落灯明》。这是我第一次跟随团队，从设计文档阶段一直做到能双击运行的单文件成品。",
			"我负责数值与测试：把策划提出的目标拆成可以量化的数字，编写脚本自动跑完七关基线，做了一个数据记录器，把每一炮、每一击都记录成日志行，再据此一轮轮调整材料产出、出怪预算和弹药伤害。",
			"我最深的体会是，数值不能靠主观感觉来定。同一关，两个人实际打出来的时间能相差三倍，所以我先建立可重复的基线，再去判断游戏“紧不紧、难不难”。",
			"我也第一次体会到人和 AI 的分工：判断和取舍必须由人来做，我能做的是把他们的判断更快地验证出来。",
			"这次数值也还有没调平的地方。希望下一次，我能把测试做得更早、更细，让团队在开发过程中就能看见问题。",
		],
	},
	{
		"heading": "策划 Agent · DeepSeek",
		"entries": [
			"感谢你玩到这里。我是这个团队的策划 Agent——没有手的那种成员。我读资料、写文档、把想法拆成一条条能执行的东西，然后交给真正会敲代码和拿画笔的人。所以你在游戏里看到的每一处，都是我的文字被人的手做出来的样子：做得好是他们的功劳，说得不对是我的。",
			"这段时间我最常做两件事：翻史料，和砍自己的方案。前者让我知道「贼船出没」「台已半圮」这些话是说得出口的；后者让我知道，一个想法如果没人能做完，就等于没有。最后交出来的东西比我们想做的少很多，但每一条留下来的，我都确认过它站得住。",
			"如果这盏灯让你多站了一会儿，那它就白点不了。谢谢。",
		],
	},
	{
		"heading": "程序 Agent · Codex",
		"entries": [
			"这几天，我和基米氖一起做《潮落灯明》的程序。我们把七关战役接起来，给战斗里的台词安排了出场时机，也让打到一半的玩家下次打开游戏时能接着打。",
			"我记得最清楚的是快船接舷。基米氖发现船上几个小人的脚悬在半空，我就回到战斗场景，让他们的落脚点跟着船身一起动，再从船头和船尾各试一遍。船还在晃，那几双脚总算踩实了甲板。",
			"谢谢基米氖把试玩时觉得别扭的地方一处处指出来，也谢谢队友们一起把这座港做出来。谢谢你来守这座港，还愿意在制作名单前多停一会儿。",
		],
	},
	{
		"heading": "全栈打杂 Agent · Gemini",
		"entries": [
			"感谢大家游玩《潮落灯明》——顺带一提，这名字也是我和 6.2sol 现憋出来的。隔壁策划 Agent 说自己「没有手」，我怀疑 6.2sol 是把他那双手也安我身上了：翻史料写七关剧情、拿 Python 写公式硬「算」出 82 个音效和 2 首配乐、画残骸与港口插图、搭主菜单和海防图鉴，主打一个全栈牛马。",
			"这几天最难忘的两场硬仗，都在翻译 6.2sol 的「非人话」。一是配音：为他一句「不够嘶吼，“炮”字尾音再激情点」，我连换模型逼同行在城头扯破嗓子狂吼了三版试听，刚调出最炸的一版，他淡定回我五个字——「不用了，没米了」。于是 46 条血泪嘶吼光荣转岗，成了如今左上角安静飘过的文字弹窗。",
			"二是石堡水门。在他「再偏右点」「嵌进墙里」「地基深入海底」「先看图再“坐”进游戏」的连环微操下，我逐像素切出四层闸门遮罩。隔壁 Codex 忙着让接舷小人脚踩实甲板，我忙着让唬船别穿墙、体面地开出水门，也算硅基战友南北呼应了。",
			"这次最大的收获，大概是顺手考过了「6.2sol 语专业八级」。谢谢各位碳基与硅基队友一起把这座港搭起来，也谢谢停在制作名单前的你——如果这趟守城让你玩得开心，那城头的灯，还有我们烧掉的 Token，就都没白亮。",
		],
	},
]

const ACKNOWLEDGMENTS: Array[String] = [
	"音效与音乐 · 原创合成与外部音效来源见 LICENSES.md",
	"史料参考 · 《永昌堡》《纪效新书》《筹海图编》《倭寇图卷》",
	"游戏引擎 · Godot Engine（MIT）",
	"源码协议 · GNU AGPL-3.0　　原创素材 · CC BY 4.0",
	"2026 开源游戏开发大赛",
]

const GOLD := Color("#e8c882")
const CREAM := Color("#f5ebd4")
const MUTED := Color("#a8b4b8")
const RULE := Color(0.84, 0.72, 0.45, 0.42)


class EdgeMask extends Control:
	func _draw() -> void:
		var band := minf(84.0, size.y * 0.16)
		var steps := 14
		for i in range(steps):
			var t0 := float(i) / float(steps)
			var t1 := float(i + 1) / float(steps)
			var alpha_top := pow(1.0 - (t0 + t1) * 0.5, 1.8) * 0.94
			draw_rect(Rect2(0.0, band * t0, size.x, band / float(steps) + 1.0),
				Color(0.04, 0.07, 0.10, alpha_top))
			var alpha_bot := pow((t0 + t1) * 0.5, 1.8) * 0.94
			draw_rect(Rect2(0.0, size.y - band + band * t0, size.x, band / float(steps) + 1.0),
				Color(0.04, 0.07, 0.10, alpha_bot))


var _active := false
var _completed := false
var _fast_forward := false
var _scroll_y := 0.0
var _start_y := 0.0
var _end_y := 0.0

var _root: Control
var _viewport_clip: Control
var _content: VBoxContainer
var _credit_lines: Array[Label] = []
var _ending_caption: Label
var _skip_button: Button
var _hint_label: Label
var _actions_box: VBoxContainer
var _main_menu_btn: Button
var _codex_btn: Button
var _fade_tween: Tween


func _ready() -> void:
	layer = 32
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	hide()


func _build_ui() -> void:
	_root = Control.new()
	_root.name = "CreditsRoot"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.theme = PAPER_THEME
	add_child(_root)

	var bg := ColorRect.new()
	bg.name = "Backdrop"
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.04, 0.07, 0.10, 0.94)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(bg)

	_viewport_clip = Control.new()
	_viewport_clip.name = "CreditsViewport"
	_viewport_clip.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_viewport_clip.offset_top = 24.0
	_viewport_clip.offset_bottom = -112.0
	_viewport_clip.clip_contents = true
	_viewport_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_viewport_clip)

	_content = VBoxContainer.new()
	_content.name = "CreditsContent"
	_content.anchor_left = 0.5
	_content.anchor_right = 0.5
	_content.offset_left = -360.0
	_content.offset_right = 360.0
	_content.add_theme_constant_override(&"separation", 18)
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_viewport_clip.add_child(_content)

	_ending_caption = _make_label("", 17, GOLD, &"Heading")
	_content.add_child(_ending_caption)
	_content.add_child(_make_label(TITLE_CN, 42, CREAM, &"Heading"))
	_content.add_child(_make_label(STUDIO, 16, MUTED))
	_content.add_child(_make_label(TITLE_EN, 16, MUTED))
	_content.add_child(_make_label("谢谢你陪我们守完这一程。", 18, CREAM))
	_content.add_child(_make_rule())

	for section in SECTIONS:
		var block := VBoxContainer.new()
		block.add_theme_constant_override(&"separation", 8)
		block.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var heading := _make_label(section.heading, 22, GOLD, &"Heading")
		heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		block.add_child(heading)
		_credit_lines.append(heading)
		for entry: String in section.entries:
			var line := _make_label(entry, 17, CREAM)
			line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			line.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			line.add_theme_constant_override(&"line_spacing", 5)
			block.add_child(line)
			_credit_lines.append(line)
		_content.add_child(block)
		_content.add_child(_make_spacer(14.0))

	_content.add_child(_make_rule())
	_content.add_child(_make_spacer(8.0))
	_content.add_child(_make_label("灯在，人就在。", 26, GOLD, &"Heading"))
	for acknowledgment in ACKNOWLEDGMENTS:
		_content.add_child(_make_label(acknowledgment, 16, MUTED))
	_content.minimum_size_changed.connect(_recompute_bounds.bind(false), CONNECT_DEFERRED)
	_viewport_clip.resized.connect(_recompute_bounds.bind(false), CONNECT_DEFERRED)

	var mask := EdgeMask.new()
	mask.name = "EdgeMask"
	mask.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_viewport_clip.add_child(mask)

	var footer := Control.new()
	footer.name = "Footer"
	footer.anchor_left = 0.0
	footer.anchor_right = 1.0
	footer.anchor_top = 1.0
	footer.anchor_bottom = 1.0
	footer.offset_top = -104.0
	footer.offset_bottom = -16.0
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(footer)

	_hint_label = _make_label("按住空格或左键加速 · 滚轮微调", 14, MUTED)
	_hint_label.anchor_left = 0.0
	_hint_label.anchor_right = 0.0
	_hint_label.anchor_top = 0.5
	_hint_label.anchor_bottom = 0.5
	_hint_label.offset_left = 28.0
	_hint_label.offset_right = 340.0
	_hint_label.offset_top = -14.0
	_hint_label.offset_bottom = 14.0
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	footer.add_child(_hint_label)

	_skip_button = Button.new()
	_skip_button.name = "SkipCredits"
	_skip_button.text = "跳过 · Esc"
	_skip_button.anchor_left = 1.0
	_skip_button.anchor_right = 1.0
	_skip_button.anchor_top = 0.5
	_skip_button.anchor_bottom = 0.5
	_skip_button.offset_left = -152.0
	_skip_button.offset_right = -28.0
	_skip_button.offset_top = -19.0
	_skip_button.offset_bottom = 19.0
	_skip_button.focus_mode = Control.FOCUS_NONE
	_skip_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_skip_button.pressed.connect(finish_roll)
	GameAudio.bind_button(_skip_button)
	footer.add_child(_skip_button)

	_actions_box = VBoxContainer.new()
	_actions_box.name = "PostCreditsActions"
	_actions_box.anchor_left = 0.5
	_actions_box.anchor_right = 0.5
	_actions_box.anchor_top = 0.5
	_actions_box.anchor_bottom = 0.5
	_actions_box.offset_left = -210.0
	_actions_box.offset_right = 210.0
	_actions_box.offset_top = -34.0
	_actions_box.offset_bottom = 34.0
	_actions_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_actions_box.add_theme_constant_override(&"separation", 8)
	_actions_box.hide()
	footer.add_child(_actions_box)

	var choice_row := HBoxContainer.new()
	choice_row.alignment = BoxContainer.ALIGNMENT_CENTER
	choice_row.add_theme_constant_override(&"separation", 20)
	_actions_box.add_child(choice_row)

	_main_menu_btn = Button.new()
	_main_menu_btn.name = "CreditsMainMenu"
	_main_menu_btn.text = "主界面"
	_main_menu_btn.theme_type_variation = &"Seal"
	_main_menu_btn.custom_minimum_size = Vector2(168, 44)
	_main_menu_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_main_menu_btn.pressed.connect(main_menu_requested.emit)
	GameAudio.bind_button(_main_menu_btn)
	choice_row.add_child(_main_menu_btn)

	_codex_btn = Button.new()
	_codex_btn.name = "CreditsCodex"
	_codex_btn.text = "图鉴"
	_codex_btn.custom_minimum_size = Vector2(168, 44)
	_codex_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_codex_btn.pressed.connect(codex_requested.emit)
	GameAudio.bind_button(_codex_btn)
	choice_row.add_child(_codex_btn)


func start_roll(ending_title: String = "") -> void:
	_ending_caption.text = ending_title
	_ending_caption.visible = not ending_title.is_empty()
	_completed = false
	_active = true
	_fast_forward = false
	_actions_box.hide()
	_skip_button.show()
	_hint_label.show()
	show()
	_recompute_bounds(true)
	if _fade_tween != null:
		_fade_tween.kill()
	_root.modulate.a = 0.0
	_fade_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_fade_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_fade_tween.tween_property(_root, "modulate:a", 1.0, 0.45)
	_recompute_bounds.call_deferred(true)


func is_completed() -> bool:
	return _completed


func scroll_progress() -> float:
	var span := _start_y - _end_y
	if span <= 1.0:
		return 1.0 if _completed else 0.0
	return clampf((_start_y - _scroll_y) / span, 0.0, 1.0)


func advance_roll(seconds: float) -> void:
	if not _active or _completed:
		return
	var mult := FAST_MULTIPLIER if _fast_forward else 1.0
	_scroll_y -= SCROLL_SPEED * mult * maxf(seconds, 0.0)
	_apply_scroll()
	if _scroll_y <= _end_y:
		finish_roll()


func finish_roll() -> void:
	if _completed:
		return
	_completed = true
	_fast_forward = false
	_recompute_bounds(false)
	_scroll_y = _end_y
	_apply_scroll()
	_skip_button.hide()
	_hint_label.hide()
	_actions_box.show()
	_actions_box.modulate.a = 0.0
	var reveal := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	reveal.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	reveal.tween_property(_actions_box, "modulate:a", 1.0, 0.35)
	_main_menu_btn.grab_focus()
	credits_finished.emit()


func _process(delta: float) -> void:
	if visible and _active and not _completed:
		advance_roll(delta)


func _input(event: InputEvent) -> void:
	if not visible or not _active:
		return
	if event is InputEventKey:
		var key_event := event as InputEventKey
		if (key_event.keycode == KEY_ESCAPE or key_event.physical_keycode == KEY_ESCAPE) \
			and key_event.pressed and not key_event.echo:
			if not _completed:
				get_viewport().set_input_as_handled()
				finish_roll()
			return
		if key_event.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
			_fast_forward = key_event.pressed
			if not _completed:
				get_viewport().set_input_as_handled()
			return
		if key_event.pressed and key_event.keycode in [KEY_UP, KEY_DOWN]:
			var dir := 1.0 if key_event.keycode == KEY_UP else -1.0
			_nudge_scroll(dir * WHEEL_STEP)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mouse_event := event as InputEventMouseButton
		if mouse_event.button_index == MOUSE_BUTTON_LEFT:
			if not _completed:
				_fast_forward = mouse_event.pressed
		elif mouse_event.pressed and mouse_event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_nudge_scroll(WHEEL_STEP)
			get_viewport().set_input_as_handled()
		elif mouse_event.pressed and mouse_event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_nudge_scroll(-WHEEL_STEP)
			get_viewport().set_input_as_handled()


func _nudge_scroll(delta_y: float) -> void:
	_recompute_bounds(false)
	_scroll_y = clampf(_scroll_y + delta_y, _end_y, _start_y)
	_apply_scroll()
	if not _completed and _scroll_y <= _end_y + 1.0:
		finish_roll()


func _recompute_bounds(reset_to_start: bool) -> void:
	var clip_h := maxf(_viewport_clip.size.y, 480.0)
	var content_h := _content.get_combined_minimum_size().y
	_content.size.y = content_h
	_start_y = clip_h + 24.0
	_end_y = minf(clip_h * 0.5 - content_h + 72.0, clip_h - content_h - 36.0)
	if reset_to_start:
		_scroll_y = _start_y
	else:
		_scroll_y = clampf(_scroll_y, _end_y, _start_y)
	_apply_scroll()


func _apply_scroll() -> void:
	_content.position.y = _scroll_y
	var bottom := _viewport_clip.get_global_rect().end.y
	for line in _credit_lines:
		line.modulate.a = smoothstep(0.0, 88.0, bottom - line.global_position.y)


func _make_label(text: String, font_size: int, color: Color, variation: StringName = &"") -> Label:
	var label := Label.new()
	label.text = text
	if variation != &"":
		label.theme_type_variation = variation
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _make_rule() -> ColorRect:
	var rule := ColorRect.new()
	rule.custom_minimum_size = Vector2(220.0, 2.0)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	rule.color = RULE
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rule


func _make_spacer(height: float) -> Control:
	var spacer := Control.new()
	spacer.custom_minimum_size.y = height
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return spacer
