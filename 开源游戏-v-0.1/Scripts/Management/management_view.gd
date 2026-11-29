extends Control

signal battle_started(snapshot: Dictionary)

const Compass := preload("res://Scripts/Management/management_compass.gd")
const ForgeQte := preload("res://Scripts/Management/management_forge_qte.gd")
const RepairCard := preload("res://Scripts/Management/management_repair_card.gd")
const Rules := preload("res://Scripts/Management/management_rules.gd")
const Session := preload("res://Scripts/Management/management_session.gd")
const LanternArt := preload("res://Scripts/ui/lantern_art.gd")
const MATERIAL_ICON := preload("res://Assets/Art/UI/Management/materials.png")
const AMMO_ICON := preload("res://Assets/Art/UI/Management/ammo.png")
const SHIP_ART := preload("res://Assets/Art/Characters/ship_player.png")
const FORT_ART := preload("res://Assets/Art/Environment/fort_coastal_intact.png")

const FEEDBACK_SECONDS := 0.8
const MUTED := Color("#4e594e")
const SEAL := Color("#a63127")
const SCALAR_LABELS := {
	"materials": "材料", "research": "研究点", "light": "灯火",
	"ship_level": "船级", "fort_level": "堡级", "fort_hp": "碉堡耐久", "defeats_left": "余败场",
}

var _session: Session
var _battle_scene: PackedScene
var _day := -1
var _shown_stage := -1
var _departure_queued := false
var _ledger_index := -1
var _ledger: Array[Dictionary] = []
var _badges: Dictionary[String, Label] = {}
var _buttons: Dictionary[String, Button] = {}
var _status_values: Dictionary[String, Label] = {}
var _status_titles: Dictionary[String, Label] = {}
var _lamp_tier := ""
var _last_mouse_choice: Button
var _repair_ship: RepairCard
var _repair_fort: RepairCard
var _forge_buttons: Dictionary[String, Button] = {}
var _forge_selection: Array[String] = []
var _last_forge_bonus := -1
var _flytext: Dictionary[String, Label] = {}

@onready var _supplies: HBoxContainer = %Supplies
@onready var _defenses: HBoxContainer = %Defenses
@onready var _light_art: TextureRect = %LightArt
@onready var _light_value: Label = %LightValue
@onready var _calendar_day: Label = %CalendarDay
@onready var _stage_list: VBoxContainer = %StageList
@onready var _compass: Compass = %Compass
@onready var _compass_hint: RichTextLabel = %CompassHint
@onready var _event_title: Label = %EventTitle
@onready var _story: Label = %Story
@onready var _choice_navigation: HBoxContainer = %ChoiceNavigation
@onready var _previous_choice: Button = %PreviousChoice
@onready var _next_choice: Button = %NextChoice
@onready var _choices: VBoxContainer = %Choices
@onready var _repair_options: HBoxContainer = %RepairOptions
@onready var _forge_options: VBoxContainer = %ForgeOptions
@onready var _forge_choices: HBoxContainer = %ForgeChoices
@onready var _forge_qte: ForgeQte = %ForgeQte
@onready var _forge_button: Button = %ForgeButton
@onready var _forge_guide: Label = %ForgeGuide
@onready var _ledger_date: Label = %LedgerDate
@onready var _ledger_body: RichTextLabel = %LedgerBody
@onready var _ledger_scroll: ScrollContainer = %LedgerScroll
@onready var _ledger_page: Label = %LedgerPage
@onready var _previous_entry: Button = %PreviousEntry
@onready var _next_entry: Button = %NextEntry
@onready var _departure_status: Label = %DepartureStatus
@onready var _start: Button = %StartBattle
@onready var _feedback: Control = %Feedback


func _ready() -> void:
	_create_status_cells()
	_create_activity_controls()
	for title in Rules.STAGE_TITLES:
		_stage_list.add_child(_label(title, &"Muted"))
	_previous_choice.pressed.connect(_move_choice.bind(-1))
	_next_choice.pressed.connect(_move_choice.bind(1))
	_previous_entry.pressed.connect(_move_ledger.bind(-1))
	_next_entry.pressed.connect(_move_ledger.bind(1))
	_compass.choice_requested.connect(_choose)
	_start.pressed.connect(_advance)
	_start.gui_input.connect(_ignore_footer_double_click)
	GameAudio.play_music(&"bgm_management")
	_refresh()


func bind_session(session: Session, battle_scene: PackedScene = null) -> void:
	_battle_scene = battle_scene
	if _session == session:
		return
	if _session != null:
		_session.changed.disconnect(_refresh)
		_session.settled.disconnect(_on_settled)
	_session = session
	_day = -1
	_departure_queued = false
	if _session != null:
		_session.changed.connect(_refresh)
		_session.settled.connect(_on_settled)
	_refresh()


func _refresh() -> void:
	if not is_node_ready():
		return
	visible = _session != null and _session.is_resting()
	if not visible:
		_forge_qte.cancel()
		return
	var state := _session.get_state()
	if _day != state.day:
		_day = state.day
		_shown_stage = -1
		_departure_queued = false
		_forge_selection.clear()
		_last_forge_bonus = -1
		_forge_qte.cancel()
		_ledger = _session.get_ledger()
		_ledger_index = _ledger.size() - 1
		_render_ledger()
		GameAudio.play(&"ui_management_open")
		GameAudio.play_music(&"bgm_management")

	_render_status(state)
	var stage := _session.get_stage()
	var shown := mini(stage, Rules.Stage.UPGRADE)
	if _shown_stage != shown:
		_show_stage(shown, state)
	_render_actions(stage, state)


func _create_status_cells() -> void:
	_supplies.add_child(_resource_icon(MATERIAL_ICON, Vector2(38, 34)))
	_add_status_cell(_supplies, "materials", "材料")
	_supplies.add_child(VSeparator.new())
	_supplies.add_child(_resource_icon(AMMO_ICON, Vector2(31, 31)))
	for key in Rules.AMMO_NAMES:
		_add_status_cell(_supplies, key, Rules.AMMO_NAMES[key])
	_supplies.add_child(VSeparator.new())
	# 工匠图标到货前用字印占位。
	var artisan := _label("匠", &"Heading")
	artisan.custom_minimum_size = Vector2(24, 24)
	artisan.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	artisan.add_theme_font_size_override("font_size", 19)
	artisan.add_theme_color_override("font_color", SEAL)
	_supplies.add_child(artisan)
	_add_status_cell(_supplies, "research", "研究点")
	_add_status_cell(_defenses, "ship", "战船", 2.1)
	_defenses.add_child(VSeparator.new())
	_add_status_cell(_defenses, "fort", "碉堡")


func _resource_icon(texture: Texture2D, minimum_size: Vector2) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = texture
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = minimum_size
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon


func _add_status_cell(parent: HBoxContainer, key: String, caption: String, ratio: float = 1.0) -> void:
	var stack := VBoxContainer.new()
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stack.size_flags_stretch_ratio = ratio
	stack.alignment = BoxContainer.ALIGNMENT_CENTER
	stack.add_theme_constant_override("separation", 1)
	var title := _label(caption, &"Muted")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var value := _label("", &"Heading")
	value.add_theme_font_size_override("font_size", 22)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value.mouse_filter = Control.MOUSE_FILTER_PASS
	stack.add_child(title)
	stack.add_child(value)
	parent.add_child(stack)
	_status_titles[key] = title
	_status_values[key] = value


func _render_status(state: Dictionary) -> void:
	for key in Rules.BALANCES:
		_status_values[key].text = str(state[key])
	for key in Rules.AMMO_NAMES:
		_status_values[key].text = str(state.ammo[key])
	var tier := Rules.light_tier(state.light)
	if tier.id != _lamp_tier:
		_lamp_tier = tier.id
		_light_art.texture = LanternArt.frame(_lamp_tier)
	_light_value.text = "灯火 · %s %d" % [tier.title, state.light]
	_light_value.tooltip_text = "%d / 100" % state.light
	_calendar_day.text = "第 %d 日" % state.day

	var caps := Rules.ship_caps(state.ship_level)
	var part_status := PackedStringArray()
	for key in Rules.PART_NAMES:
		part_status.append("%s %d%%" % [Rules.PART_NAMES[key], roundi(100.0 * state.ship_hp[key] / caps[key])])
	_status_titles.ship.text = "战船 · %d 级" % state.ship_level
	_status_values.ship.add_theme_font_size_override("font_size", 15)
	_status_values.ship.text = "  ".join(part_status)
	_status_values.ship.tooltip_text = _ship_durability(state.ship_hp, caps)
	_status_titles.fort.text = "碉堡 · %d 级" % state.fort_level
	_status_values.fort.add_theme_font_size_override("font_size", 17)
	_status_values.fort.text = "%d / %d" % [state.fort_hp, Rules.fort_cap(state.fort_level)]


func _create_activity_controls() -> void:
	_repair_ship = RepairCard.new()
	_repair_ship.name = "RepairShip"
	_repair_ship.setup("战船", SHIP_ART)
	_repair_options.add_child(_repair_ship)
	_repair_ship.pressed.connect(_repair.bind("ship", _repair_ship))

	var fort := AtlasTexture.new()
	fort.atlas = FORT_ART
	fort.region = Rect2(0, 45, 112, 260)
	fort.filter_clip = true
	_repair_fort = RepairCard.new()
	_repair_fort.name = "RepairFort"
	_repair_fort.setup("碉堡", fort)
	_repair_options.add_child(_repair_fort)
	_repair_fort.pressed.connect(_repair.bind("fort", _repair_fort))

	for kind in Rules.AMMO_NAMES:
		var button := Button.new()
		button.name = "Forge_" + kind
		button.theme_type_variation = &"Choice"
		button.custom_minimum_size.y = 52
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.toggle_mode = true
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.toggled.connect(_toggle_ammo.bind(kind))
		_forge_choices.add_child(button)
		_forge_buttons[kind] = button
	_forge_button.pressed.connect(_begin_forge)
	_forge_qte.finished.connect(_finish_forge)
	_forge_qte.efficiency_changed.connect(_show_efficiency)


func _show_stage(stage: int, state: Dictionary) -> void:
	_shown_stage = stage
	_last_mouse_choice = null
	for index in _stage_list.get_child_count():
		var step := _stage_list.get_child(index) as Label
		var mark := "✓" if index < stage else ("●" if index == stage else "○")
		step.text = "  %s   %s" % [mark, Rules.STAGE_TITLES[index]]
		step.add_theme_color_override("font_color", SEAL if index == stage else MUTED)

	_event_title.text = Rules.STAGE_TITLES[stage]
	_choice_navigation.visible = stage in [Rules.Stage.STORY, Rules.Stage.REGULAR, Rules.Stage.UPGRADE]
	_previous_choice.visible = _choice_navigation.visible and stage != Rules.Stage.STORY
	_next_choice.visible = _previous_choice.visible
	_repair_options.visible = stage == Rules.Stage.REPAIR
	_forge_options.visible = stage == Rules.Stage.FORGE
	for child in _choices.get_children():
		_choices.remove_child(child)
		child.queue_free()
	_buttons.clear()
	_badges.clear()

	var compass_choices: Array[String] = []
	var recommendation := ""
	match stage:
		Rules.Stage.STORY:
			var card := Rules.season_for(state.battle_id)
			_event_title.text = "%s · %s" % [card.date, card.title]
			_story.text = "%s\n今日免费获得  %s" % [card.story, _format_changes(card.reward, false)]
			var next := Button.new()
			next.name = "ContinueStory"
			next.text = "继续"
			next.theme_type_variation = &"Choice"
			next.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			next.custom_minimum_size.y = 58
			next.pressed.connect(_advance)
			_choices.add_child(next)
		Rules.Stage.REGULAR, Rules.Stage.UPGRADE:
			var event: String = Rules.STAGE_IDS[stage]
			if stage == Rules.Stage.REGULAR:
				_story.text = "码头重新开市，等你定下这一日的营生。"
				recommendation = Rules.light_tier(state.light).recommendation
			else:
				_story.text = "船匠翻开图样，堡工也带来了工事清单。"
			for option in Rules.OPTIONS[event]:
				_add_option(option, event, state, option.id == recommendation)
				if stage == Rules.Stage.REGULAR:
					compass_choices.append(option.id)
		Rules.Stage.REPAIR:
			_story.text = "每次用 %d 材料，恢复上限的 %d%%。" % [Rules.REPAIR_COST, roundi(Rules.REPAIR_FRACTION * 100)]
		Rules.Stage.FORGE:
			_story.text = "勾选要铸造的弹药，每种用 %d 材料（本轮第 %d 次铸造，每造一次成本翻倍）。" % [_forge_unit_cost(), _session.forge_crafts() + 1]
	_compass.show_choices(compass_choices, _session.get_selection(), recommendation)


func _add_option(option: Dictionary, event: String, state: Dictionary, recommended: bool) -> void:
	var button := Button.new()
	button.name = option.id
	button.theme_type_variation = &"Choice"
	button.custom_minimum_size.y = 65
	button.toggle_mode = true
	button.disabled = not Rules.option_available(event, option.id, state)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.accessibility_name = option.title
	button.accessibility_description = option.description
	button.pressed.connect(_choose.bind(option.id))
	button.gui_input.connect(_on_choice_input.bind(button, option.id))
	_choices.add_child(button)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	button.add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 14
	row.offset_right = -14

	var badge := _label("◇", &"Heading")
	badge.custom_minimum_size.x = 19
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(badge)
	_badges[option.id] = badge
	var title := _label(option.title, &"Heading")
	title.custom_minimum_size.x = 96
	title.add_theme_font_size_override("font_size", 20)
	row.add_child(title)
	if button.disabled:
		title.add_theme_color_override("font_color", MUTED)

	var copy := VBoxContainer.new()
	copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy.alignment = BoxContainer.ALIGNMENT_CENTER
	copy.add_theme_constant_override("separation", 2)
	row.add_child(copy)
	var description := _label(option.description, &"Muted")
	description.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	copy.add_child(description)

	if event == "regular":
		var output: Dictionary = option.yield
		var result := "材料 +%d   研究 +%d   实心 +%d   破帆 +%d   爆炸 +%d" % [
			output.materials, output.research, output.ammo.round, output.ammo.chain, output.ammo.grape,
		]
		copy.add_child(_label(result, &"Muted"))
		if recommended:
			var tag := _label("★ 推荐", &"Muted")
			tag.add_theme_color_override("font_color", SEAL)
			row.add_child(tag)
	elif option.id != "skip":
		var tag := "%d 研究点" % option.costs.research
		if button.disabled:
			tag = "已达上限" if state[option.asset + "_level"] >= Rules.MAX_LEVEL else "研究点不足"
		row.add_child(_label(tag, &"Muted"))
	_buttons[option.id] = button


func _on_choice_input(event: InputEvent, button: Button, choice: String) -> void:
	if button.disabled or not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed):
		return
	if not event.double_click:
		_last_mouse_choice = button
		return
	button.accept_event()
	if _last_mouse_choice == button and _choose(choice):
		_advance()


func _choose(choice: String) -> bool:
	var stage := _session.get_stage()
	if stage not in [Rules.Stage.REGULAR, Rules.Stage.UPGRADE]:
		return false
	var previous := _session.get_selection()
	var selected := _session.select(Rules.STAGE_IDS[stage], choice)
	if selected and previous != choice:
		GameAudio.play(&"ui_management_choice")
	# Toggle buttons can emit again even when their associated option is unchanged.
	if selected:
		_sync_choice(choice)
	return selected


func _sync_choice(selection: String) -> void:
	for id in _buttons:
		var selected := id == selection
		_buttons[id].set_pressed_no_signal(selected)
		_badges[id].text = "◆" if selected else "◇"
		_badges[id].add_theme_color_override("font_color", SEAL if selected else MUTED)


func _move_choice(offset: int) -> void:
	var available := _available_choices()
	var index := available.find(_session.get_selection())
	if available.size() > 1 and index >= 0 and _choose(available[posmod(index + offset, available.size())]):
		GameAudio.play(&"ui_management_page")


func _available_choices() -> Array[String]:
	var available: Array[String] = []
	for id in _buttons:
		if not _buttons[id].disabled:
			available.append(id)
	return available


func _render_actions(stage: Rules.Stage, state: Dictionary) -> void:
	_start.text = "经营结算" if stage >= Rules.Stage.UPGRADE else "下一阶段"
	_start.disabled = not _session.can_advance()
	_departure_status.text = ""
	_compass_hint.text = ""
	var selection := _session.get_selection()
	var can_move := not selection.is_empty() and _available_choices().size() > 1 and stage < Rules.Stage.COMPLETE
	_previous_choice.disabled = not can_move
	_next_choice.disabled = not can_move
	_sync_choice(selection)

	match stage:
		Rules.Stage.STORY:
			var card := Rules.season_for(state.battle_id)
			_compass_hint.text = "[b]今日补给[/b]\n" + _format_changes(card.reward)
		Rules.Stage.REGULAR:
			_render_regular_hint(state, selection)
		Rules.Stage.REPAIR:
			_render_repair(state)
		Rules.Stage.FORGE:
			_render_forge(state)
		Rules.Stage.UPGRADE:
			_compass_hint.text = "可用研究点  %d" % state.research
			var repair := Rules.auto_fort_repair(state, state.battle_id + 1)
			if repair > 0:
				_departure_status.text = "开战前自动修堡 +%d" % repair
		Rules.Stage.COMPLETE:
			for button in _buttons.values():
				button.disabled = true
			_compass_hint.text = "剩余研究点  %d" % state.research
			_departure_status.text = "即将出战"
			_queue_departure()


func _render_regular_hint(state: Dictionary, selection: String) -> void:
	_compass.set_selection(selection)
	var recommendation: String = Rules.light_tier(state.light).recommendation
	var favored := Rules.option("regular", recommendation)
	_compass_hint.text = "[b]民意推荐 · %s[/b]\n%s" % [favored.title, _format_changes(favored.bonus)]
	if selection.is_empty():
		_departure_status.text = "请选择一项经营方针"
	else:
		var option := Rules.option("regular", selection)
		_compass_hint.text += "\n已选 %s" % option.title
		if option.yield.has("light"):
			_compass_hint.text += "  灯火 +%d" % mini(option.yield.light, 100 - state.light)


func _render_repair(state: Dictionary) -> void:
	var caps := Rules.ship_caps(state.ship_level)
	var can_afford: bool = state.materials >= Rules.REPAIR_COST
	_repair_ship.update_damage(_sum_stock(state.ship_hp), _sum_stock(caps), can_afford,
		_ship_durability(state.ship_hp, caps))
	_repair_fort.update_damage(state.fort_hp, Rules.fort_cap(state.fort_level), can_afford)
	@warning_ignore("integer_division")
	var attempts: int = state.materials / Rules.REPAIR_COST
	_compass_hint.text = "[b]还能修 %d 次[/b]\n工料库存  %d" % [attempts, state.materials]
	_departure_status.text = "修理可跳过"


func _repair(target: String, card: RepairCard) -> void:
	if _session.repair(target):
		card.play_hammer()
		GameAudio.play(&"ui_management_choice")


func _toggle_ammo(checked: bool, kind: String) -> void:
	if checked:
		_forge_selection.append(kind)
	else:
		_forge_selection.erase(kind)
	_render_forge(_session.get_state())
	GameAudio.play(&"ui_management_choice")


## 当前每种弹药的铸造材料成本（随本轮已铸造次数翻倍）。
func _forge_unit_cost() -> int:
	return Rules.FORGE_COST * int(pow(Rules.FORGE_COST_GROWTH, _session.forge_crafts()))


func _render_forge(state: Dictionary) -> void:
	var active := _session.is_forging()
	var count := _forge_selection.size()
	var unit := _forge_unit_cost()
	var cost := count * unit
	for kind in _forge_buttons:
		var button := _forge_buttons[kind]
		var checked := kind in _forge_selection
		button.set_pressed_no_signal(checked)
		button.disabled = active or (not checked and cost + unit > state.materials)
		button.text = "%s %s   +%d 起   ·   %d 材料" % [
			"✓" if checked else "□", Rules.AMMO_NAMES[kind], Rules.FORGE_BASE_AMMO[kind], unit,
		]
	_forge_button.disabled = active or count == 0 or cost > state.materials
	if active:
		_forge_guide.text = "左键或空格停下浮标   ·   绿 +%d%%   黄 +%d%%   白 +0%%" % [
			Rules.FORGE_GREEN_BONUS, Rules.FORGE_YELLOW_BONUS,
		]
		if not _forge_qte.is_processing():
			_forge_qte.start()
	else:
		_forge_guide.text = "已选 %d 种   ·   材料 %d / %d" % [count, cost, state.materials]
		_compass_hint.text = "等待铸造" if _last_forge_bonus < 0 else "[b]上批效率 +%d%%[/b]" % _last_forge_bonus
		_departure_status.text = "铸造可跳过"


func _begin_forge() -> void:
	if _session.begin_forge(_forge_selection):
		GameAudio.play(&"ui_management_choice")


func _show_efficiency(percent: int) -> void:
	_compass_hint.text = "[b]当前铸造效率 +%d%%[/b]" % percent


func _finish_forge(position_fraction: float) -> void:
	_last_forge_bonus = Rules.forge_bonus_percent(position_fraction)
	_forge_selection.clear()
	_session.finish_forge(position_fraction)


func _on_settled(entry: Dictionary) -> void:
	if not is_node_ready():
		return
	_ledger = _session.get_ledger()
	_ledger_index = _ledger.size() - 1
	_render_ledger(true)
	_show_feedback(entry)


func _move_ledger(offset: int) -> void:
	var next := clampi(_ledger_index + offset, 0, _ledger.size() - 1)
	if next == _ledger_index:
		return
	_ledger_index = next
	GameAudio.play(&"ui_management_page")
	_render_ledger()


func _render_ledger(scroll_to_latest: bool = false) -> void:
	var page := _ledger[_ledger_index]
	_ledger_date.text = "第 %d 日 · 第 %d 战" % [page.day, page.battle_id]
	_ledger_page.text = "%d / %d" % [_ledger_index + 1, _ledger.size()]
	_previous_entry.disabled = _ledger_index == 0
	_next_entry.disabled = _ledger_index == _ledger.size() - 1

	var lines := PackedStringArray()
	lines.append("[b]战果 · %s[/b]\n%s" % ["胜利" if page.won else "败退", _format_changes(page.battle_delta)])
	if page.auto_fort_repair > 0:
		lines.append("开战前修堡  [color=#276361]+%d[/color]" % page.auto_fort_repair)
	for entry in page.items:
		var stage: String = Rules.STAGE_TITLES[Rules.STAGE_IDS.find(entry.stage)]
		var title := "[b]%s[/b]  %s" % [stage, entry.title]
		if entry.has("bonus_percent"):
			title += " +%d%%" % entry.bonus_percent
		lines.append("\n" + title)
		if not entry.delta.is_empty():
			lines.append(_format_changes(entry.delta))
		if entry.has("bonus_delta"):
			lines.append("民意加成  " + _format_changes(entry.bonus_delta))
	_ledger_body.text = "\n".join(lines)
	if scroll_to_latest:
		_scroll_to_latest(page.day)
	else:
		_ledger_scroll.set_deferred("scroll_vertical", 0)


func _scroll_to_latest(day: int) -> void:
	await get_tree().process_frame
	if is_inside_tree() and _ledger[_ledger_index].day == day:
		_ledger_scroll.scroll_vertical = roundi(_ledger_scroll.get_v_scroll_bar().max_value)


func _show_feedback(entry: Dictionary) -> void:
	var changes: Dictionary = entry.delta.duplicate()
	changes.merge(entry.delta.get("ammo", {}))
	changes["ship"] = _sum_stock(entry.delta.get("ship_hp", {}))
	changes["fort"] = changes.get("fort_hp", 0)
	var bonus: Dictionary = entry.get("bonus_delta", {}).duplicate()
	bonus.merge(bonus.get("ammo", {}))
	for key in changes:
		var anchor: Label = _light_value if key == "light" else _status_values.get(key)
		if anchor != null and changes[key] != 0:
			_float_at(key, anchor, changes[key], bonus.get(key, 0))


func _float_at(key: String, anchor: Label, amount: int, bonus: int) -> void:
	if is_instance_valid(_flytext.get(key)):
		_flytext[key].queue_free()
	var value := "%+d" % amount
	if bonus != 0:
		value += "\n民意 %+d" % bonus
	var label := _label(value, &"Heading")
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 19)
	label.add_theme_color_override("font_color", Color("#e9ffdd") if amount > 0 else Color("#ffdad1"))
	label.add_theme_color_override("font_outline_color", Color("#243831") if amount > 0 else Color("#722d23"))
	label.add_theme_constant_override("outline_size", 5)
	_feedback.add_child(label)
	_flytext[key] = label
	var target := anchor.get_global_rect()
	label.position = Vector2(target.get_center().x - label.size.x * 0.5, target.end.y + 7.0) - _feedback.global_position
	var tween := label.create_tween().set_parallel()
	tween.tween_property(label, "position:y", label.position.y - 14.0, FEEDBACK_SECONDS)
	tween.tween_property(label, "modulate:a", 0.0, FEEDBACK_SECONDS).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(label.queue_free)


func _ignore_footer_double_click(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and event.double_click:
		_start.accept_event()


func _advance() -> void:
	if _session.advance_stage() and _session.get_stage() != Rules.Stage.COMPLETE:
		GameAudio.play(&"ui_management_page")


func _queue_departure() -> void:
	if _departure_queued:
		return
	_departure_queued = true
	GameAudio.play(&"ui_management_gong")
	var session := _session
	await get_tree().create_timer(FEEDBACK_SECONDS).timeout
	if not is_inside_tree() or _session != session:
		return
	_depart()


func _depart() -> void:
	var snapshot := _session.start_battle()
	if snapshot.is_empty():
		return
	battle_started.emit(snapshot)
	if _battle_scene != null:
		var battle := _battle_scene.instantiate()
		battle.management_session = _session
		var error := get_tree().change_scene_to_node(battle)
		if error != OK:
			battle.free()
			push_error("无法进入下一战（%d）" % error)


func _label(content: String, variant: StringName) -> Label:
	var label := Label.new()
	label.text = content
	label.theme_type_variation = variant
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label


func _ship_durability(points: Dictionary, caps: Dictionary) -> String:
	var parts := PackedStringArray()
	for key in Rules.PART_NAMES:
		parts.append("%s %d / %d" % [Rules.PART_NAMES[key], points[key], caps[key]])
	return "\n".join(parts)


func _sum_stock(points: Dictionary) -> int:
	var total := 0
	for value in points.values():
		total += value
	return total


func _format_changes(delta: Dictionary, rich: bool = true) -> String:
	var parts := PackedStringArray()
	for key in SCALAR_LABELS:
		if delta.has(key):
			parts.append(_format_change(SCALAR_LABELS[key], delta[key], rich))
	for key in delta.get("ammo", {}):
		parts.append(_format_change(Rules.AMMO_NAMES[key], delta.ammo[key], rich))
	for key in delta.get("ship_hp", {}):
		parts.append(_format_change(Rules.PART_NAMES[key], delta.ship_hp[key], rich))
	return "暂无变化" if parts.is_empty() else "  ".join(parts)


func _format_change(title: String, amount: int, rich: bool) -> String:
	if not rich:
		return "%s %+d" % [title, amount]
	var color := "#276361" if amount > 0 else "#9f3025"
	return "%s [color=%s]%+d[/color]" % [title, color, amount]
