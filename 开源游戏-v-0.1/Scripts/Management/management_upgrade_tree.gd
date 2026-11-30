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
		style.content_margin_left = 2
		style.content_margin_right = 2
		style.content_margin_top = 1
		style.content_margin_bottom = 1
		_card_styles[state] = style
	_purchased_style = _card_styles.disabled.duplicate() as StyleBoxFlat
	_purchased_style.bg_color = Color("#e0e7ca")
	_purchased_style.border_color = Color("#80916d")

	var summary := HBoxContainer.new()
	add_child(summary)
	_balance.theme_type_variation = &"Heading"
	_balance.add_theme_font_size_override("font_size", 19)
	_balance.size_flags_horizontal = SIZE_EXPAND_FILL
	summary.add_child(_balance)
	_opportunity.theme_type_variation = &"Muted"
	summary.add_child(_opportunity)
	add_child(HSeparator.new())

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 13)
	add_child(columns)
	for line in Upgrades.LINES:
		var column := VBoxContainer.new()
		column.size_flags_horizontal = SIZE_EXPAND_FILL
		column.add_theme_constant_override("separation", 5)
		columns.add_child(column)
		var heading := _heading(line, 18)
		column.add_child(heading)
		_headings[line] = heading
		for branch: String in Upgrades.LINES[line]:
			_add_branch(column, branch)


func _add_branch(column: VBoxContainer, branch: String) -> void:
	var data: Dictionary = Upgrades.BRANCHES[branch]
	var inset := MarginContainer.new()
	inset.add_theme_constant_override("margin_left", 16)
	column.add_child(inset)
	var group := VBoxContainer.new()
	group.add_theme_constant_override("separation", 2)
	inset.add_child(group)
	var title := _heading("%s  %s" % [data.icon, data.title], 15)
	group.add_child(title)
	_branches[branch] = title

	var ranks := HBoxContainer.new()
	ranks.add_theme_constant_override("separation", 5)
	group.add_child(ranks)
	var buttons: Array[Button] = []
	for index in range(data.tiers.size()):
		var rank := index + 1
		var button := Button.new()
		button.name = "Upgrade_%s_%d" % [branch, rank]
		button.accessibility_name = "%s 第 %d 档" % [data.title, rank]
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 55
		button.add_theme_font_size_override("font_size", 12)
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
			var tier := Upgrades.tier(branch, rank)
			button.text = "%s %d\n%d %s\n%s" % [mark, rank, tier.cost, currency, Upgrades.caption(branch, rank)]
			var reason: String = ["", "前置未满足", "已升级", "材料不足" if costs_materials else "研究点不足"][status]
			button.tooltip_text = "%s\n%s%s" % [
				button.accessibility_name, Upgrades.description(branch, rank), "\n" + reason if not reason.is_empty() else "",
			]
			button.accessibility_description = button.tooltip_text
			if purchased:
				button.add_theme_stylebox_override("disabled", _purchased_style)
				button.add_theme_color_override("font_disabled_color", ACQUIRED)
			else:
				button.add_theme_stylebox_override("disabled", _card_styles.disabled)
				button.remove_theme_color_override("font_disabled_color")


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
