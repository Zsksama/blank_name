extends VBoxContainer

signal purchase_requested(branch: String, rank: int)

const Rules := preload("res://Scripts/Management/management_rules.gd")
const Upgrades := preload("res://Scripts/Management/management_upgrades.gd")
const SEAL := Color("#a63127")
const CONNECTOR := Color("#947a53")
const ACQUIRED := Color("#3d573e")

var _balance := Label.new()
var _opportunity := Label.new()
var _headings: Dictionary[String, Label] = {}
var _branches: Dictionary[String, Label] = {}
var _buttons: Dictionary[String, Array] = {}
var _card_styles: Dictionary[String, StyleBox] = {}
var _purchased_style: StyleBoxFlat


func _ready() -> void:
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var style := get_theme_stylebox(state, &"Button").duplicate() as StyleBox
		style.content_margin_left = 3
		style.content_margin_right = 3
		style.content_margin_top = 2
		style.content_margin_bottom = 2
		_card_styles[state] = style
	_purchased_style = _card_styles.disabled.duplicate() as StyleBoxFlat
	_purchased_style.bg_color = Color("#e0e7ca")
	_purchased_style.border_color = Color("#80916d")

	var summary := HBoxContainer.new()
	add_child(summary)
	_balance.theme_type_variation = &"Heading"
	_balance.add_theme_font_size_override("font_size", 17)
	_balance.size_flags_horizontal = SIZE_EXPAND_FILL
	summary.add_child(_balance)
	_opportunity.theme_type_variation = &"Muted"
	summary.add_child(_opportunity)
	add_child(HSeparator.new())

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 8)
	add_child(columns)
	for line in Upgrades.LINES:
		var column := VBoxContainer.new()
		column.size_flags_horizontal = SIZE_EXPAND_FILL
		column.add_theme_constant_override("separation", 3)
		columns.add_child(column)
		var heading := _heading(line, 16)
		column.add_child(heading)
		_headings[line] = heading
		for branch: String in Upgrades.LINES[line]:
			_add_branch(column, branch)
	var bottom_pad := Control.new()
	bottom_pad.custom_minimum_size.y = 8
	add_child(bottom_pad)


func _add_branch(column: VBoxContainer, branch: String) -> void:
	var data: Dictionary = Upgrades.BRANCHES[branch]
	var inset := MarginContainer.new()
	inset.add_theme_constant_override("margin_left", 8)
	column.add_child(inset)
	var group := VBoxContainer.new()
	group.add_theme_constant_override("separation", 2)
	inset.add_child(group)
	var title := _heading("%s  %s" % [data.icon, data.title], 14)
	group.add_child(title)
	_branches[branch] = title

	var ranks := HBoxContainer.new()
	ranks.add_theme_constant_override("separation", 3)
	group.add_child(ranks)
	var buttons: Array[Button] = []
	for index in range(data.tiers.size()):
		var rank := index + 1
		var button := Button.new()
		button.name = "Upgrade_%s_%d" % [branch, rank]
		button.accessibility_name = "%s 第 %d 档" % [data.title, rank]
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 46
		button.add_theme_font_size_override("font_size", 11)
		button.clip_text = true
		for state in _card_styles:
			button.add_theme_stylebox_override(state, _card_styles[state])
		button.pressed.connect(purchase_requested.emit.bind(branch, rank))
		ranks.add_child(button)
		buttons.append(button)
	_buttons[branch] = buttons


func render(state: Dictionary, active: bool) -> void:
	_balance.text = "可用研究点  %d" % state.research
	_opportunity.text = "第 %d / %d 次升级" % [state.battle_id, Rules.CAMPAIGN_BATTLES - 1]
	for branch in _buttons:
		var buttons: Array = _buttons[branch]
		var costs_materials := Upgrades.currency(branch) == "materials"
		var currency := "材" if costs_materials else "点"
		for index in range(buttons.size()):
			var rank := index + 1
			var button: Button = buttons[index]
			var status := Upgrades.status(state, branch, rank)
			var purchased := status == Upgrades.Status.PURCHASED
			button.disabled = not active or status != Upgrades.Status.AVAILABLE
			button.mouse_default_cursor_shape = CURSOR_ARROW if button.disabled else CURSOR_POINTING_HAND
			var mark: String = ["◇", "·", "✓", "○"][status]
			var tier_cost := Upgrades.cost(state, branch, rank)
			button.text = "%s %d\n%d %s\n%s" % [mark, rank, tier_cost, currency, Upgrades.caption(branch, rank)]
			var reason: String = ["", "前置未满足", "已升级", "材料不足" if costs_materials else "研究点不足"][status]
			var prerequisite := "无" if rank == 1 else "%s 第 %d 档" % [Upgrades.BRANCHES[branch].title, rank - 1]
			var details := PackedStringArray([
				button.accessibility_name,
				"花费 %d %s" % [tier_cost, "材料" if costs_materials else "研究点"],
				_description(branch, rank),
				"前置  %s" % prerequisite,
			])
			if not reason.is_empty():
				details.append(reason)
			button.tooltip_text = "\n".join(details)
			button.accessibility_description = button.tooltip_text
			if purchased:
				button.add_theme_stylebox_override("disabled", _purchased_style)
				button.add_theme_color_override("font_disabled_color", ACQUIRED)
			else:
				button.add_theme_stylebox_override("disabled", _card_styles.disabled)
				button.remove_theme_color_override("font_disabled_color")


func _description(branch: String, rank: int) -> String:
	var before := Upgrades.rank_effects(branch, rank - 1)
	var after := Upgrades.rank_effects(branch, rank)
	match branch:
		"A1":
			var previous := Upgrades.fort_reduction_range(rank - 1)
			var reduced := Upgrades.fort_reduction_range(rank)
			var previous_text := "0" if previous == Vector2i.ZERO else "%d–%d" % [previous.x, previous.y]
			var previous_cap := roundi(Upgrades.fort_reduction_cap(rank - 1) * 100.0)
			var next_cap := roundi(Upgrades.fort_reduction_cap(rank) * 100.0)
			return "堡体耐久上限 %d → %d\n每次受击随机减免 %s → %d–%d 点\n单次减免上限 %d%% → %d%%" % [
				Rules.fort_cap(rank), Rules.fort_cap(rank + 1), previous_text, reduced.x, reduced.y,
				previous_cap, next_cap,
			]
		"A2":
			return ("炮位 4 → 6 门\n最外侧两条航道各添 1 门" if rank == 1
				else "炮位 6 → 7 门\n水门道加装 1 门炮，全部炮口射击间隔缩短 15%")
		"A3":
			return _fort_gun_description(before, after, rank)
		"A4":
			return "望楼同时锁定 %d → %d 艘" % [1 + before.get("watchtower_targets", 0), 1 + after.watchtower_targets]
		"A5":
			return "标记船只全船承伤 +%d%% → +%d%%" % [
				50 + before.get("watchtower_damage_pct", 0), 50 + after.watchtower_damage_pct,
			]
		"B1":
			var previous := Rules.ship_caps(rank)
			var caps := Rules.ship_caps(rank + 1)
			var parts := PackedStringArray(["各部位耐久上限"])
			for part in Rules.PART_NAMES:
				parts.append("%s %d → %d" % [Rules.PART_NAMES[part], previous[part], caps[part]])
			return "\n".join(parts)
		"B2":
			return "完好船速 %d → %d px/s\n换道 %.1f → %.1f 秒" % [
				25 + before.get("ship_speed", 0), 25 + after.ship_speed,
				0.8 - before.get("lane_switch_ms", 0) / 1000.0, 0.8 - after.lane_switch_ms / 1000.0,
			]
		"B3":
			var details := "基础乡兵战力 %d → %d" % [100 + before.get("boarding_power", 0), 100 + after.boarding_power]
			if after.has("defeats_left"):
				details += "\n重守余量 +0 → +%d 次" % after.defeats_left
			return details
		"C1":
			var details := "每次入港额外材料 +%d → +%d" % [before.get("entry_materials", 0), after.entry_materials]
			if after.has("entry_light"):
				details += "\n每次入港额外灯火 +%d → +%d" % [before.get("entry_light", 0), after.entry_light]
			return details
		"C2":
			return "兑换立即增加 %d 研究点\n每档全战役可购买 1 次" % Upgrades.tier(branch, rank).research
		"C3":
			return _forge_description(before, after, rank)
		"C4":
			return "单次维修恢复耐久上限的 %d%% → %d%%" % [
				Rules.repair_percent({"upgrade_ranks": {"C4": rank - 1}}),
				Rules.repair_percent({"upgrade_ranks": {"C4": rank}}),
			]
	return ""


func _fort_gun_description(before: Dictionary, after: Dictionary, rank: int) -> String:
	var details := "单发伤害为基础值的 %d%% → %d%%" % [100 + before.get("fort_damage_pct", 0), 100 + after.fort_damage_pct]
	if rank >= 2:
		details += "\n射程 %.1f → %.1f px" % [
			Upgrades.FORT_BASE_RANGE * (1.0 + before.get("fort_range_pct", 0) / 100.0),
			Upgrades.FORT_BASE_RANGE * (1.0 + after.fort_range_pct / 100.0),
		]
	if after.has("fort_cooldown_pct"):
		details += "\n射击间隔缩为升级前的 %d%%" % (100 - after.fort_cooldown_pct)
	return details


func _forge_description(before: Dictionary, after: Dictionary, rank: int) -> String:
	var previous_state := {"upgrade_ranks": {"C3": rank - 1}}
	var next_state := {"upgrade_ranks": {"C3": rank}}
	var details := "产量加成 %d%% → %d%%\n未获时机奖励时每批产量" % [before.get("forge_yield_pct", 0), after.forge_yield_pct]
	for kind in Rules.AMMO_NAMES:
		details += "\n%s %d → %d" % [Rules.AMMO_NAMES[kind], Rules.forge_yield(previous_state, kind), Rules.forge_yield(next_state, kind)]
	if after.has("forge_batches"):
		details += "\n每轮最多铸造 %d → %d 次" % [Rules.forge_limit(previous_state), Rules.forge_limit(next_state)]
	return details


func _heading(content: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = content
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.theme_type_variation = &"Heading"
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", SEAL)
	label.item_rect_changed.connect(queue_redraw)
	return label


func _draw() -> void:
	for line in _headings:
		var root := _headings[line].get_global_rect()
		var x := root.position.x - global_position.x + 5.0
		var start := Vector2(x, root.end.y - global_position.y)
		for branch: String in Upgrades.LINES[line]:
			var title := _branches[branch].get_global_rect()
			var fork := Vector2(x, title.get_center().y - global_position.y)
			draw_line(start, fork, CONNECTOR, 1.0)
			draw_line(fork, Vector2(title.position.x - global_position.x - 3.0, fork.y), CONNECTOR, 1.0)
			start = fork
			var cards: Array = _buttons[branch]
			for index in range(1, cards.size()):
				var left: Rect2 = cards[index - 1].get_global_rect()
				var right: Rect2 = cards[index].get_global_rect()
				draw_line(Vector2(left.end.x, left.get_center().y) - global_position,
					Vector2(right.position.x, right.get_center().y) - global_position, CONNECTOR, 1.0)
