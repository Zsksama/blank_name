extends VBoxContainer

signal purchase_requested(branch: String, rank: int)

const Rules := preload("res://Scripts/Management/management_rules.gd")
const Upgrades := preload("res://Scripts/Management/management_upgrades.gd")
const SEAL := Color("#a63127")
const CONNECTOR := Color("#947a53")
const ACQUIRED := Color("#3d573e")

var _balance := Label.new()
var _opportunity := Label.new()
var _controls_guide := Label.new()
var _headings: Dictionary[String, Label] = {}
var _branches: Dictionary[String, Label] = {}
var _buttons: Dictionary[String, Array] = {}
var _card_styles: Dictionary[String, StyleBox] = {}
var _purchased_style: StyleBoxFlat
var _last_state: Dictionary = {}
var _active := false
var _detail_popup: PanelContainer
var _detail_title: Label
var _detail_meta: Label
var _detail_body: Label
var _detail_footer: Label
var _detail_branch := ""
var _detail_rank := 0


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
	_balance.mouse_filter = MOUSE_FILTER_PASS
	summary.add_child(_balance)
	_opportunity.theme_type_variation = &"Muted"
	summary.add_child(_opportunity)

	_controls_guide.name = "UpgradeControlsGuide"
	_controls_guide.text = "操作说明：左键单击查看详情　｜　左键双击或右键直接升级"
	_controls_guide.theme_type_variation = &"Muted"
	_controls_guide.add_theme_font_size_override("font_size", 12)
	_controls_guide.add_theme_color_override("font_color", Color("#6e442c"))
	add_child(_controls_guide)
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
	_build_detail_popup()
	visibility_changed.connect(func():
		if not is_visible_in_tree():
			close_detail_popup()
	)


func _build_detail_popup() -> void:
	_detail_popup = PanelContainer.new()
	_detail_popup.name = "UpgradeDetailPopup"
	_detail_popup.top_level = true
	_detail_popup.z_index = 25
	_detail_popup.mouse_filter = Control.MOUSE_FILTER_STOP
	_detail_popup.custom_minimum_size = Vector2(320, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#fbf5e6fa")
	style.border_color = Color("#9f6c3a")
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.content_margin_left = 14.0
	style.content_margin_right = 14.0
	style.content_margin_top = 10.0
	style.content_margin_bottom = 10.0
	style.shadow_color = Color(0.08, 0.06, 0.04, 0.36)
	style.shadow_size = 8
	_detail_popup.add_theme_stylebox_override(&"panel", style)

	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 5)
	_detail_popup.add_child(box)

	var header := HBoxContainer.new()
	header.add_theme_constant_override(&"separation", 8)
	box.add_child(header)
	_detail_title = Label.new()
	_detail_title.name = "DetailTitle"
	_detail_title.size_flags_horizontal = SIZE_EXPAND_FILL
	_detail_title.theme_type_variation = &"Heading"
	_detail_title.add_theme_font_size_override(&"font_size", 16)
	_detail_title.add_theme_color_override(&"font_color", SEAL)
	header.add_child(_detail_title)

	var close_btn := Button.new()
	close_btn.name = "DetailClose"
	close_btn.text = "×"
	close_btn.custom_minimum_size = Vector2(26, 24)
	close_btn.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	close_btn.pressed.connect(close_detail_popup)
	header.add_child(close_btn)

	_detail_meta = Label.new()
	_detail_meta.name = "DetailMeta"
	_detail_meta.add_theme_font_size_override(&"font_size", 13)
	_detail_meta.add_theme_color_override(&"font_color", Color("#6a5133"))
	box.add_child(_detail_meta)

	box.add_child(HSeparator.new())

	_detail_body = Label.new()
	_detail_body.name = "DetailBody"
	_detail_body.custom_minimum_size = Vector2(288, 0)
	_detail_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_body.add_theme_font_size_override(&"font_size", 14)
	_detail_body.add_theme_color_override(&"font_color", Color("#2a221c"))
	box.add_child(_detail_body)

	_detail_footer = Label.new()
	_detail_footer.name = "DetailFooter"
	_detail_footer.custom_minimum_size = Vector2(288, 0)
	_detail_footer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_footer.add_theme_font_size_override(&"font_size", 12)
	_detail_footer.add_theme_color_override(&"font_color", Color("#686153"))
	box.add_child(_detail_footer)

	_detail_popup.hide()
	add_child(_detail_popup)


func is_detail_popup_open() -> bool:
	return _detail_popup != null and _detail_popup.visible


func close_detail_popup() -> void:
	if _detail_popup != null:
		_detail_popup.hide()
	_detail_branch = ""
	_detail_rank = 0


func _input(event: InputEvent) -> void:
	if _detail_popup == null or not _detail_popup.visible:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		close_detail_popup()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var pos: Vector2 = event.global_position
		if _detail_popup.get_global_rect().has_point(pos):
			return
		for cards: Array in _buttons.values():
			for btn: Button in cards:
				if btn.get_global_rect().has_point(pos):
					return
		close_detail_popup()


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
		button.gui_input.connect(_on_node_gui_input.bind(branch, rank, button))
		ranks.add_child(button)
		buttons.append(button)
	_buttons[branch] = buttons


func _on_node_gui_input(event: InputEvent, branch: String, rank: int, button: Button) -> void:
	if not (event is InputEventMouseButton and event.pressed):
		return
	if event.button_index == MOUSE_BUTTON_RIGHT:
		button.accept_event()
		close_detail_popup()
		if _active and not _last_state.is_empty() and Upgrades.status(_last_state, branch, rank) == Upgrades.Status.AVAILABLE:
			purchase_requested.emit(branch, rank)
		return
	if event.button_index == MOUSE_BUTTON_LEFT:
		button.accept_event()
		if event.double_click:
			close_detail_popup()
			if _active and not _last_state.is_empty() and Upgrades.status(_last_state, branch, rank) == Upgrades.Status.AVAILABLE:
				purchase_requested.emit(branch, rank)
		else:
			_open_detail_popup(branch, rank, button)


func _open_detail_popup(branch: String, rank: int, button: Button) -> void:
	if _detail_popup == null or _last_state.is_empty():
		return
	_detail_branch = branch
	_detail_rank = rank
	var data: Dictionary = Upgrades.BRANCHES[branch]
	var costs_materials := Upgrades.currency(branch) == "materials"
	var exact_tier_cost := Upgrades.exact_cost(_last_state, branch, rank)
	var cost_text := Rules.format_decimal(exact_tier_cost)
	var status := Upgrades.status(_last_state, branch, rank)
	var status_text: String = ["可升级", "前置未满足", "已升级", "材料不足" if costs_materials else "研究点不足"][status]
	var prerequisite := "无" if rank == 1 else "%s 第 %d 档" % [data.title, rank - 1]
	_detail_title.text = "%s %s · 第 %d 档" % [data.icon, data.title, rank]
	_detail_meta.text = "花费 %s %s　｜　状态：%s" % [cost_text, "材料" if costs_materials else "研究点", status_text]
	_detail_body.text = _description(branch, rank)
	_detail_footer.text = "前置：%s　｜　双击节点或右键直接升级" % prerequisite
	_detail_popup.size = Vector2(320.0, 0.0)
	_detail_popup.reset_size()
	_detail_popup.show()
	var btn_rect := button.get_global_rect()
	var min_size := _detail_popup.get_combined_minimum_size()
	var popup_size := Vector2(maxf(320.0, min_size.x), min_size.y)
	_detail_popup.size = popup_size
	var vp := get_viewport_rect().size
	var px := clampf(btn_rect.get_center().x - popup_size.x * 0.5, 14.0, maxf(14.0, vp.x - popup_size.x - 14.0))
	var py := btn_rect.position.y - popup_size.y - 10.0
	if py < 12.0:
		if btn_rect.end.y + 10.0 + popup_size.y <= vp.y - 12.0:
			py = btn_rect.end.y + 10.0
		else:
			py = clampf(btn_rect.get_center().y - popup_size.y * 0.5, 12.0, maxf(12.0, vp.y - popup_size.y - 12.0))
			if btn_rect.end.x + 12.0 + popup_size.x <= vp.x - 12.0:
				px = btn_rect.end.x + 12.0
			elif btn_rect.position.x - 12.0 - popup_size.x >= 12.0:
				px = btn_rect.position.x - 12.0 - popup_size.x
	_detail_popup.global_position = Vector2(px, py)


func render(state: Dictionary, active: bool) -> void:
	_last_state = state.duplicate(true)
	_active = active
	if not active:
		close_detail_popup()
	_balance.text = "可用研究点  %d" % state.research
	var exact_res := Rules.exact_balance(state, "research")
	var res_debt := Rules.cost_debt(state, "research")
	_balance.tooltip_text = "%s 研究点" % Rules.format_decimal(exact_res) if res_debt <= Rules.COST_EPS else (
		"%.1f 研究点（待扣小数 %.1f）" % [exact_res, res_debt])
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
			button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
			var mark: String = ["◇", "·", "✓", "○"][status]
			var exact_tier_cost := Upgrades.exact_cost(state, branch, rank)
			var cost_label := Rules.format_decimal(exact_tier_cost)
			button.text = "%s %d\n%s %s\n%s" % [mark, rank, cost_label, currency, Upgrades.caption(branch, rank)]
			var reason: String = ["", "前置未满足", "已升级", "材料不足" if costs_materials else "研究点不足"][status]
			var prerequisite := "无" if rank == 1 else "%s 第 %d 档" % [Upgrades.BRANCHES[branch].title, rank - 1]
			var details := PackedStringArray([
				button.accessibility_name,
				"花费 %s %s" % [cost_label, "材料" if costs_materials else "研究点"],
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
	if _detail_popup != null and _detail_popup.visible and _buttons.has(_detail_branch) and _detail_rank > 0:
		var cards: Array = _buttons[_detail_branch]
		if _detail_rank <= cards.size():
			_open_detail_popup(_detail_branch, _detail_rank, cards[_detail_rank - 1])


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
				details += "\n失败兜底次数 +%d" % after.defeats_left
			return details
		"B4":
			return "玩家唬船炮弹伤害 +%d%% → +%d%%" % [
				before.get("player_damage_pct", 0), after.player_damage_pct,
			]
		"B5":
			var prev_interval := Upgrades.field_repair_interval(rank - 1)
			var next_interval := Upgrades.field_repair_interval(rank)
			var prev_rate := Upgrades.field_repair_rate(rank - 1) * 100.0
			var next_rate := Upgrades.field_repair_rate(rank) * 100.0
			if rank == 1:
				return "战中每 %d 秒，为己方船只每个受损部位\n恢复最大血量的 %s%%（暂停时停计，按小数累计）" % [
					roundi(next_interval), Rules.format_decimal(next_rate),
				]
			return "战中自动修船周期 %d → %d 秒\n每次恢复各受损部位上限 %s%% → %s%%" % [
				roundi(prev_interval), roundi(next_interval),
				Rules.format_decimal(prev_rate), Rules.format_decimal(next_rate),
			]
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
