extends Control

signal battle_started(snapshot: Dictionary)
signal enter_transition_finished
signal exit_transition_finished

const Compass := preload("res://Scripts/Management/management_compass.gd")
const ForgeQte := preload("res://Scripts/Management/management_forge_qte.gd")
const RepairCard := preload("res://Scripts/Management/management_repair_card.gd")
const Rules := preload("res://Scripts/Management/management_rules.gd")
const Session := preload("res://Scripts/Management/management_session.gd")
const CampaignSave := preload("res://Scripts/Management/campaign_save.gd")
const UpgradeTree := preload("res://Scripts/Management/management_upgrade_tree.gd")
const LanternArt := preload("res://Scripts/ui/lantern_art.gd")
const CampaignDialogue := preload("res://Scripts/ui/campaign_dialogue.gd")
const BattlePauseMenu := preload("res://Scripts/ui/battle_pause_menu.gd")
const AmmoArt := preload("res://Scripts/ui/ammo_art.gd")
const MATERIAL_ICON := preload("res://Assets/Art/UI/Management/materials.png")
const SHIP_ART := preload("res://Assets/Art/Characters/ship_player.png")
const FORT_ART := preload("res://Assets/Art/Environment/fort_coastal_intact.png")
const STAGE_ART := {
	Rules.Stage.STORY: preload("res://Assets/Art/UI/Management/Stages/stage_story.png"),
	Rules.Stage.REGULAR: preload("res://Assets/Art/UI/Management/Stages/stage_regular.png"),
	Rules.Stage.REPAIR: preload("res://Assets/Art/UI/Management/Stages/stage_repair.png"),
	Rules.Stage.FORGE: preload("res://Assets/Art/UI/Management/Stages/stage_forge.png"),
	Rules.Stage.UPGRADE: preload("res://Assets/Art/UI/Management/Stages/stage_upgrade.png"),
}

const FEEDBACK_SECONDS := 0.8
const TRANSITION_STAGGER := 0.07
const TRANSITION_DURATION := 0.42
const MUTED := Color("#4e594e")
const SEAL := Color("#a63127")
const SCALAR_LABELS := {
	"materials": "材料", "research": "研究点", "light": "灯火",
	"ship_level": "船级", "fort_level": "堡级", "fort_hp": "碉堡耐久", "defeats_left": "余败场",
}

var overlay_mode := false
var _session: Session
var _battle_scene: PackedScene
var _campaign_autosave := false
var _day := -1
var _shown_stage := -1
var _review_stage := -1
var _departure_queued := false
var _ledger_index := -1
var _ledger: Array[Dictionary] = []
var _badges: Dictionary[String, Label] = {}
var _buttons: Dictionary[String, Button] = {}
var _compass_buttons: Dictionary[String, Button] = {}
var _status_values: Dictionary[String, Label] = {}
var _status_titles: Dictionary[String, Label] = {}
var _last_mouse_choice: Button
var _repair_ship: RepairCard
var _repair_fort: RepairCard
var _forge_buttons: Dictionary[String, Button] = {}
var _forge_selection: Array[String] = []
var _last_forge_bonus := -1
var _flytext: Dictionary[String, Label] = {}
var _harbor_tween: Tween
var _owns_pause := false
var _transitioning := false
var _transition_blocker: Control
var _transition_tween: Tween
var _pause_layer: CanvasLayer
var _pause_scrim: ColorRect
var _pause_menu: BattlePauseMenu

@onready var _backdrop: ColorRect = $Backdrop
@onready var _sheet: VBoxContainer = $Sheet
@onready var _status_panel: PanelContainer = $Sheet/StatusPanel
@onready var _navigation_panel: PanelContainer = $Sheet/Columns/LeftColumn/Navigation
@onready var _calendar_panel: PanelContainer = $Sheet/Columns/LeftColumn/CalendarPanel
@onready var _ledger_panel: PanelContainer = $Sheet/Columns/Records/LedgerPanel
@onready var _departure_panel: PanelContainer = $Sheet/Columns/Records/DeparturePanel

@onready var _supplies: HBoxContainer = %Supplies
@onready var _defenses: HBoxContainer = %Defenses
@onready var _light_art: LanternArt = %LightArt
@onready var _light_value: Label = %LightValue
@onready var _calendar_day: Label = %CalendarDay
@onready var _stage_list: VBoxContainer = %StageList
@onready var _compass: Compass = %Compass
@onready var _compass_choices: HBoxContainer = %CompassChoices
@onready var _compass_hint: RichTextLabel = %CompassHint
@onready var _story_panel: PanelContainer = %StoryPanel
@onready var _harbor: TextureRect = %Harbor
@onready var _event_title: Label = %EventTitle
@onready var _story: Label = %Story
@onready var _previous_event: Button = %PreviousEvent
@onready var _next_event: Button = %NextEvent
@onready var _choices: VBoxContainer = %Choices
@onready var _repair_options: HBoxContainer = %RepairOptions
@onready var _forge_options: VBoxContainer = %ForgeOptions
@onready var _forge_choices: HBoxContainer = %ForgeChoices
@onready var _forge_qte: ForgeQte = %ForgeQte
@onready var _forge_button: Button = %ForgeButton
@onready var _forge_guide: Label = %ForgeGuide
@onready var _upgrade_panel: PanelContainer = %UpgradePanel
@onready var _upgrade_tree: UpgradeTree = %UpgradeTree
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
	_story.autowrap_trim_flags = TextServer.BREAK_TRIM_END_EDGE_SPACES
	_create_activity_controls()
	_create_compass_choices()
	for title in Rules.STAGE_TITLES:
		_stage_list.add_child(_label(title, &"Muted"))
	_previous_event.pressed.connect(_move_event.bind(-1))
	_next_event.pressed.connect(_move_event.bind(1))
	_previous_entry.pressed.connect(_move_ledger.bind(-1))
	_next_entry.pressed.connect(_move_ledger.bind(1))
	_compass.choice_requested.connect(_choose)
	_upgrade_tree.purchase_requested.connect(_purchase_upgrade)
	_start.pressed.connect(_advance)
	for button in [_previous_event, _next_event, _start]:
		button.gui_input.connect(_ignore_navigation_double_click.bind(button))
	_create_transition_blocker()
	_create_pause_menu()
	_apply_overlay_mode()
	GameAudio.play_music(&"bgm_management")
	_refresh()


func _input(event: InputEvent) -> void:
	if _transitioning and (event is InputEventKey or event is InputEventMouseButton):
		get_viewport().set_input_as_handled()


func set_overlay_mode(enabled: bool) -> void:
	overlay_mode = enabled
	if is_node_ready():
		_apply_overlay_mode()


func is_transitioning() -> bool:
	return _transitioning


func play_enter_transition() -> void:
	if not is_node_ready():
		return
	await _play_slide_transition(true)


func _create_transition_blocker() -> void:
	_transition_blocker = Control.new()
	_transition_blocker.name = "TransitionBlocker"
	_transition_blocker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_transition_blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	_transition_blocker.z_index = 20
	_transition_blocker.hide()
	add_child(_transition_blocker)


func _apply_overlay_mode() -> void:
	_backdrop.visible = not overlay_mode
	if overlay_mode:
		var pill := StyleBoxFlat.new()
		pill.bg_color = Color(0.965, 0.938, 0.86, 0.92)
		pill.border_color = Color(0.24, 0.27, 0.24, 0.85)
		pill.set_border_width_all(1)
		pill.set_corner_radius_all(6)
		pill.content_margin_left = 10.0
		pill.content_margin_right = 10.0
		pill.content_margin_top = 4.0
		pill.content_margin_bottom = 4.0
		_forge_guide.add_theme_stylebox_override(&"normal", pill)
	else:
		_forge_guide.remove_theme_stylebox_override(&"normal")


func _active_center_bottom() -> Control:
	for control: Control in [_choices, _repair_options, _forge_options, _upgrade_panel]:
		if control != null and control.visible:
			return control
	return null


func _transition_groups() -> Array[Array]:
	var center_bottom := _active_center_bottom()
	var lower_group: Array = [[_calendar_panel, Vector2(-320.0, 0.0)]]
	if center_bottom != null:
		lower_group.append([center_bottom, Vector2(0.0, 260.0)])
	return [
		[[_status_panel, Vector2(0.0, -140.0)]],
		[[_navigation_panel, Vector2(-340.0, 0.0)]],
		[[_ledger_panel, Vector2(340.0, 0.0)]],
		[[_story_panel, Vector2(0.0, -340.0)]],
		lower_group,
		[[_departure_panel, Vector2(0.0, 240.0)]],
	]


func _play_slide_transition(entering: bool) -> void:
	if _transition_tween != null:
		_transition_tween.kill()
		_transition_tween = null
	_transitioning = true
	_transition_blocker.show()
	if entering:
		_sheet.modulate.a = 0.0
		await get_tree().process_frame
		if not is_inside_tree():
			return
	var groups := _transition_groups()
	if not entering:
		groups.reverse()
	var rest_positions: Dictionary = {}
	for group in groups:
		for item in group:
			var control := item[0] as Control
			if control != null:
				rest_positions[control] = control.position
	if entering:
		_sheet.modulate.a = 1.0
	_transition_tween = create_tween().set_parallel()
	for wave_index in range(groups.size()):
		var delay := float(wave_index) * TRANSITION_STAGGER
		for item in groups[wave_index]:
			var control := item[0] as Control
			var offset: Vector2 = item[1]
			if control == null:
				continue
			var rest: Vector2 = rest_positions[control]
			if entering:
				control.position = rest + offset
				control.modulate.a = 0.0
				_transition_tween.tween_property(control, "position", rest, TRANSITION_DURATION) \
					.set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
				_transition_tween.tween_property(control, "modulate:a", 1.0, TRANSITION_DURATION * 0.72) \
					.set_delay(delay).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			else:
				_transition_tween.tween_property(control, "position", rest + offset, TRANSITION_DURATION) \
					.set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
				_transition_tween.tween_property(control, "modulate:a", 0.0, TRANSITION_DURATION * 0.82) \
					.set_delay(delay).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await _transition_tween.finished
	if not is_inside_tree():
		return
	_transition_tween = null
	_transitioning = false
	if entering:
		_transition_blocker.hide()
		for control: Control in rest_positions:
			if is_instance_valid(control):
				control.position = rest_positions[control]
				control.modulate.a = 1.0
		_sheet.queue_sort()
		_compass.update_pointer()
		enter_transition_finished.emit()
	else:
		exit_transition_finished.emit()


func _exit_tree() -> void:
	GameAudio.stop_event(&"ui_management_festival", 0.25)
	GameAudio.stop_event(&"ui_management_forge", 0.25)
	if _owns_pause and get_tree() != null:
		_owns_pause = false
		get_tree().paused = false


func bind_session(session: Session, battle_scene: PackedScene = null, campaign_autosave: bool = false) -> void:
	_battle_scene = battle_scene
	_campaign_autosave = campaign_autosave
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
		GameAudio.stop_event(&"ui_management_festival", 0.25)
		GameAudio.stop_event(&"ui_management_forge", 0.25)
		return
	var state := _session.get_state()
	if _day != state.day:
		_day = state.day
		_shown_stage = -1
		_review_stage = -1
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
	var reviewing := _review_stage >= 0 and _review_stage < stage and stage < Rules.Stage.COMPLETE
	var shown := _review_stage if reviewing else mini(stage, Rules.Stage.UPGRADE)
	if _shown_stage != shown:
		_show_stage(shown, state, reviewing)
	_render_actions(stage, state)


func _create_pause_menu() -> void:
	_pause_layer = CanvasLayer.new()
	_pause_layer.name = "PauseLayer"
	_pause_layer.layer = 40
	_pause_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_pause_layer)
	var pause_root := Control.new()
	pause_root.name = "PauseRoot"
	pause_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pause_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pause_root.theme = theme
	_pause_layer.add_child(pause_root)
	_pause_scrim = ColorRect.new()
	_pause_scrim.name = "Scrim"
	_pause_scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_scrim.color = Color(0.05, 0.08, 0.10, 0.56)
	_pause_scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	_pause_scrim.hide()
	pause_root.add_child(_pause_scrim)
	_pause_menu = BattlePauseMenu.new()
	_pause_menu.name = "PauseMenu"
	_pause_menu.title_text = "休整暂停"
	_pause_menu.toggle_pause = _toggle_pause
	_pause_menu.save_before_exit = _save_before_exit
	pause_root.add_child(_pause_menu)


func _toggle_pause() -> bool:
	if not visible or _session == null or not _session.is_resting() or _transitioning or _departure_queued:
		return false
	if get_tree().paused and not _owns_pause:
		return false
	_owns_pause = not _owns_pause
	_pause_scrim.visible = _owns_pause
	if _owns_pause:
		var state := _session.get_state()
		var fort_ratio := float(state.fort_hp) / maxf(float(Rules.fort_cap(state.fort_level)), 1.0)
		_pause_menu.set_progress("第 %d 日" % state.day, state.light, fort_ratio)
	get_tree().paused = _owns_pause
	_pause_menu.set_open(_owns_pause)
	GameAudio.play(&"ui_pause_toggle", 0 if _owns_pause else 1)
	return true


func _save_before_exit() -> Error:
	if not _campaign_autosave or _session == null:
		return OK
	var checkpoint := _session.battle_checkpoint()
	if checkpoint.is_empty():
		return OK
	return CampaignSave.write(checkpoint)


func _create_status_cells() -> void:
	var left_pad := Control.new()
	left_pad.name = "MaterialsLeftPad"
	left_pad.custom_minimum_size = Vector2(14, 0)
	left_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_supplies.add_child(left_pad)
	var mat_icon := _resource_icon(MATERIAL_ICON, Vector2(38, 34))
	mat_icon.name = "MaterialsIcon"
	_supplies.add_child(mat_icon)
	_add_status_cell(_supplies, "materials", "材料")
	_supplies.add_child(VSeparator.new())
	for key in Rules.AMMO_NAMES:
		_add_status_cell(_supplies, key, Rules.AMMO_NAMES[key], 1.0, AmmoArt.BY_STOCK[key])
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


func _add_status_cell(
	parent: HBoxContainer, key: String, caption: String, ratio: float = 1.0, art: Texture2D = null
) -> void:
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
	if art != null:
		var count_row := HBoxContainer.new()
		count_row.alignment = BoxContainer.ALIGNMENT_CENTER
		count_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		count_row.add_theme_constant_override("separation", 1)
		var icon := _resource_icon(art, Vector2(25, 25))
		icon.name = "Ammo_" + key
		count_row.add_child(icon)
		count_row.add_child(value)
		stack.add_child(count_row)
	else:
		stack.add_child(value)
	parent.add_child(stack)
	_status_titles[key] = title
	_status_values[key] = value


func _render_status(state: Dictionary) -> void:
	for key in Rules.BALANCES:
		_status_values[key].text = str(state[key])
		var exact_val := Rules.exact_balance(state, key)
		var debt_val := Rules.cost_debt(state, key)
		var label_name: String = SCALAR_LABELS.get(key, key)
		if debt_val > Rules.COST_EPS or Rules.cost_multiplier(state) > 1.0:
			_status_values[key].tooltip_text = "%.1f %s" % [exact_val, label_name]
		else:
			_status_values[key].tooltip_text = "%d %s" % [state[key], label_name]
	for key in Rules.AMMO_NAMES:
		_status_values[key].text = str(state.ammo[key])
	var tier := Rules.light_tier(state.light)
	_light_art.show_tier(tier.id)
	_light_art.plaque_body = false
	_light_value.text = "%s %d" % [tier.title, state.light]
	_light_value.add_theme_color_override(&"font_color", LanternArt.TINTS[tier.id])
	_light_value.tooltip_text = "%d / 100" % state.light
	_calendar_day.text = "第 %d 日" % state.day

	var caps := Rules.ship_caps(state.ship_level)
	var part_status := PackedStringArray()
	for key in Rules.PART_NAMES:
		part_status.append("%s %d%%" % [Rules.PART_SHORT_NAMES[key], roundi(100.0 * state.ship_hp[key] / caps[key])])
	_status_titles.ship.text = "战船 · %d 级" % state.ship_level
	_status_values.ship.add_theme_font_size_override("font_size", 15)
	_status_values.ship.text = "  ".join(part_status)
	_status_values.ship.tooltip_text = _ship_durability(state.ship_hp, caps)
	_status_titles.fort.text = "碉堡 · %d 级" % state.fort_level
	_status_values.fort.add_theme_font_size_override("font_size", 17)
	_status_values.fort.text = "%d / %d" % [state.fort_hp, Rules.fort_cap(state.fort_level)]
	var fort_carry := float(state.get("repair_frac", {}).get("fort", 0.0))
	_status_values.fort.tooltip_text = ("%.1f / %d" % [float(state.fort_hp) + fort_carry, Rules.fort_cap(state.fort_level)]
		if fort_carry > Rules.COST_EPS else "%d / %d" % [state.fort_hp, Rules.fort_cap(state.fort_level)])


func _create_activity_controls() -> void:
	_repair_ship = RepairCard.new()
	_repair_ship.name = "RepairShip"
	_repair_ship.setup("战船", SHIP_ART)
	_repair_options.add_child(_repair_ship)
	_repair_ship.pressed.connect(_repair.bind("ship", _repair_ship))

	var fort := AtlasTexture.new()
	fort.atlas = FORT_ART
	fort.region = Rect2(0, 90, 224, 520)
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
		button.icon = AmmoArt.BY_STOCK[kind]
		button.expand_icon = true
		button.add_theme_constant_override(&"icon_max_width", 28)
		button.add_theme_constant_override(&"h_separation", 8)
		for style_state in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
			var base_style := get_theme_stylebox(style_state, &"Choice")
			if base_style != null:
				var padded := base_style.duplicate() as StyleBox
				padded.content_margin_left = 28.0
				padded.content_margin_right = 18.0
				button.add_theme_stylebox_override(style_state, padded)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.toggle_mode = true
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.toggled.connect(_toggle_ammo.bind(kind))
		_forge_choices.add_child(button)
		_forge_buttons[kind] = button
	_forge_button.pressed.connect(_begin_forge)
	_forge_qte.finished.connect(_finish_forge)
	_forge_qte.efficiency_changed.connect(_show_efficiency)


func _create_compass_choices() -> void:
	for option in Rules.OPTIONS.regular:
		var button := Button.new()
		button.name = "Compass_" + option.id
		button.text = "\n".join(option.title.split(""))
		button.accessibility_name = option.title
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.toggle_mode = true
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.pressed.connect(_choose.bind(option.id))
		button.gui_input.connect(_on_choice_input.bind(button, option.id))
		button.item_rect_changed.connect(_compass.update_pointer)
		_compass_choices.add_child(button)
		_compass_buttons[option.id] = button


func _show_stage(stage: int, state: Dictionary, reviewing: bool) -> void:
	_shown_stage = stage
	_last_mouse_choice = null
	_event_title.text = Rules.STAGE_TITLES[stage]
	_choices.visible = stage in [Rules.Stage.STORY, Rules.Stage.REGULAR]
	_compass_choices.visible = stage == Rules.Stage.REGULAR
	_repair_options.visible = stage == Rules.Stage.REPAIR and not reviewing
	_forge_options.visible = stage == Rules.Stage.FORGE and not reviewing
	_upgrade_panel.visible = stage == Rules.Stage.UPGRADE
	_harbor.visible = true
	var stage_tex: Texture2D = STAGE_ART.get(stage, STAGE_ART[Rules.Stage.STORY])
	if _harbor.texture != stage_tex:
		_harbor.texture = stage_tex
		if _harbor_tween != null:
			_harbor_tween.kill()
		_harbor.modulate.a = 0.45
		_harbor_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_harbor_tween.tween_property(_harbor, "modulate:a", 1.0, 0.22)
	_harbor.custom_minimum_size.y = 106 if _upgrade_panel.visible else 148
	_harbor.size_flags_vertical = SIZE_FILL if _upgrade_panel.visible else SIZE_EXPAND_FILL
	_event_title.custom_minimum_size.y = 28 if _upgrade_panel.visible else 38
	_event_title.add_theme_font_size_override(&"font_size", 23 if _upgrade_panel.visible else 29)
	_story_panel.size_flags_vertical = SIZE_FILL if _upgrade_panel.visible else SIZE_EXPAND_FILL
	_story.custom_minimum_size.y = 18 if _upgrade_panel.visible else 44
	_story.add_theme_font_size_override(&"font_size", 14 if _upgrade_panel.visible else 17)
	_story.horizontal_alignment = (
		HORIZONTAL_ALIGNMENT_LEFT if stage == Rules.Stage.STORY and _session.story_enabled else HORIZONTAL_ALIGNMENT_CENTER)
	for child in _choices.get_children():
		_choices.remove_child(child)
		child.queue_free()
	_buttons.clear()
	_badges.clear()

	var compass_choices: Dictionary[String, Button] = {}
	var recommendation := ""
	match stage:
		Rules.Stage.STORY:
			if not reviewing:
				GameAudio.play(&"ui_management_festival")
			var card := Rules.season_for(state.battle_id)
			if _session.story_enabled:
				_event_title.text = "%s · %s" % [card.date, card.title]
				_story.text = CampaignDialogue.indent_paragraphs(card.story)
			else:
				_event_title.text = "时令补给"
				_story.text = "今日免费获得  %s" % _format_changes(card.reward, false)
			var next := Button.new()
			next.name = "ContinueStory"
			next.text = "继续"
			next.disabled = reviewing
			next.theme_type_variation = &"Choice"
			next.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			next.custom_minimum_size.y = 58
			next.pressed.connect(_advance)
			_choices.add_child(next)
		Rules.Stage.REGULAR:
			GameAudio.stop_event(&"ui_management_festival", 0.30)
			_story.text = "码头重新开市，等你定下这一日的营生。"
			compass_choices = _compass_buttons
			if not reviewing:
				recommendation = Rules.light_tier(state.light).recommendation
			for option in Rules.OPTIONS.regular:
				_add_option(option, option.id == recommendation, reviewing)
		Rules.Stage.REPAIR:
			GameAudio.stop_event(&"ui_management_festival", 0.30)
			GameAudio.stop_event(&"ui_management_forge", 0.25)
			_story.text = "本轮修理记录可在账本查看。" if reviewing else (
				"每次用 %s 材料，恢复各部位上限的 %d%%。" % [
					Rules.format_decimal(Rules.exact_repair_cost(state)), Rules.repair_percent(state)])
		Rules.Stage.FORGE:
			GameAudio.stop_event(&"ui_management_festival", 0.30)
			var cost_mult := Rules.cost_multiplier(state)
			_story.text = "本轮铸造记录可在账本查看。" if reviewing else (
				"勾选要铸造的弹药，每种用 %d 材料。" % Rules.FORGE_COST if cost_mult <= 1.0
				else "勾选要铸造的弹药，每种用 %s 材料（炼狱 ×%.1f，小数累计扣整）。" % [
					Rules.format_decimal(Rules.exact_forge_batch_cost(state, 1)), cost_mult])
		Rules.Stage.UPGRADE:
			GameAudio.stop_event(&"ui_management_festival", 0.30)
			GameAudio.stop_event(&"ui_management_forge", 0.25)
			_story.text = "同一支按顺序解锁。研究点可留到下轮。"
	_compass.show_choices(compass_choices, stage == Rules.Stage.REGULAR and not reviewing)


func _add_option(option: Dictionary, recommended: bool, reviewing: bool) -> void:
	var button := Button.new()
	button.name = option.id
	button.theme_type_variation = &"Choice"
	button.custom_minimum_size.y = 65
	button.toggle_mode = true
	button.disabled = reviewing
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

	var output: Dictionary = option.yield
	var result := "材料 +%d   研究 +%d   实心 +%d   绳链 +%d   爆炸 +%d" % [
		output.materials, output.research, output.ammo.round, output.ammo.chain, output.ammo.grape,
	]
	copy.add_child(_label(result, &"Muted"))
	if recommended:
		var tag := _label("★ 推荐", &"Muted")
		tag.add_theme_color_override("font_color", SEAL)
		row.add_child(tag)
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
	if stage != _shown_stage or stage != Rules.Stage.REGULAR:
		return false
	var previous := _session.get_selection()
	var selected := _session.select("regular", choice)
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
	for id in _compass_buttons:
		_compass_buttons[id].set_pressed_no_signal(id == selection)


func _move_event(offset: int) -> void:
	var stage := _session.get_stage()
	if _session.is_forging() or stage >= Rules.Stage.COMPLETE:
		return
	var next := _shown_stage + offset
	if next < 0:
		return
	if next > stage:
		if stage < Rules.Stage.UPGRADE:
			_advance()
		return
	_review_stage = next if next < stage else -1
	_refresh()
	GameAudio.play(&"ui_management_page")


func _render_actions(stage: Rules.Stage, state: Dictionary) -> void:
	var reviewing := _shown_stage < stage and stage < Rules.Stage.COMPLETE
	_start.text = "返回当前阶段" if reviewing else ("经营结算" if stage >= Rules.Stage.UPGRADE else "下一阶段")
	_start.disabled = not reviewing and not _session.can_advance()
	_departure_status.text = ""
	_compass_hint.text = ""
	var leaving := stage >= Rules.Stage.COMPLETE or _session.is_forging()
	_previous_event.disabled = leaving or _shown_stage == Rules.Stage.STORY
	_next_event.disabled = leaving or (not reviewing and (stage == Rules.Stage.UPGRADE or not _session.can_advance()))
	for index in _stage_list.get_child_count():
		var step := _stage_list.get_child(index) as Label
		var mark := "✓" if index < stage else ("●" if index == stage else "○")
		step.text = "%s  %s" % [mark, Rules.STAGE_TITLES[index]]
		step.add_theme_color_override("font_color", SEAL if index == _shown_stage else MUTED)

	var selection := _session.get_selection()
	_sync_choice(selection)

	match stage if stage == Rules.Stage.COMPLETE else _shown_stage:
		Rules.Stage.STORY:
			var card := Rules.season_for(state.battle_id)
			_compass_hint.text = "[b]今日补给[/b]\n" + _format_changes(card.reward)
		Rules.Stage.REGULAR:
			_render_regular_hint(state, selection, reviewing)
		Rules.Stage.REPAIR:
			if not reviewing:
				_render_repair(state)
		Rules.Stage.FORGE:
			if not reviewing:
				_render_forge(state)
		Rules.Stage.UPGRADE:
			_upgrade_tree.render(state, true)
			_compass_hint.text = "匠户可用材料招募"
			var repair := Rules.auto_fort_repair(state, state.battle_id + 1)
			if repair > 0:
				_departure_status.text = "开战前自动修堡 +%d" % repair
		Rules.Stage.COMPLETE:
			_upgrade_tree.render(state, false)
			_compass_hint.text = "剩余研究点  %d" % state.research
			_departure_status.text = "即将出战"
			_queue_departure()
	if reviewing:
		_departure_status.text = "回看已完成阶段"


func _render_regular_hint(state: Dictionary, selection: String, reviewing: bool) -> void:
	for id in _compass_buttons:
		_compass_buttons[id].disabled = reviewing
	var recommendation: String = Rules.light_tier(state.light).recommendation
	_compass.set_selection(recommendation if selection.is_empty() and not reviewing else selection)
	if reviewing:
		_compass_hint.text = "已选 %s" % Rules.option("regular", selection).get("title", "")
		return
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
	var repair_cost := Rules.exact_repair_cost(state)
	var can_afford := Rules.can_afford(state, "materials", repair_cost)
	_repair_ship.update_damage(_sum_stock(state.ship_hp), _sum_stock(caps), can_afford,
		_ship_durability(state.ship_hp, caps))
	_repair_fort.update_damage(state.fort_hp, Rules.fort_cap(state.fort_level), can_afford)
	var exact_mat := Rules.exact_balance(state, "materials")
	var attempts := floori((exact_mat + Rules.COST_EPS) / maxf(repair_cost, 0.001))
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


func _render_forge(state: Dictionary) -> void:
	var active := _session.is_forging()
	var attempts := _session.forge_attempts_left()
	var count := _forge_selection.size()
	var exact_cost := Rules.exact_forge_batch_cost(state, count)
	var next_cost := Rules.exact_forge_batch_cost(state, count + 1)
	for kind in _forge_buttons:
		var button := _forge_buttons[kind]
		var checked := kind in _forge_selection
		button.set_pressed_no_signal(checked)
		button.disabled = active or attempts <= 0 or (not checked and not Rules.can_afford(state, "materials", next_cost))
		button.text = "%s %s   +%d 起" % [
			"✓" if checked else "□", Rules.AMMO_NAMES[kind], Rules.forge_yield(state, kind),
		]
	_forge_button.disabled = not active and attempts <= 0
	if active:
		_forge_guide.text = "左键或空格停下浮标   ·   绿 +%d%%   黄 +%d%%   白 +0%%" % [
			Rules.FORGE_GREEN_BONUS, Rules.FORGE_YELLOW_BONUS,
		]
		if not _forge_qte.is_active():
			_forge_qte.start()
	else:
		_forge_guide.text = "铸造次数已用尽" if attempts <= 0 else (
			"剩余 %d 次   ·   已选 %d 种   ·   材料 %s / %d" % [
				attempts, count, Rules.format_decimal(exact_cost), state.materials])
		_compass_hint.text = "等待铸造" if _last_forge_bonus < 0 else "[b]上批效率 +%d%%[/b]" % _last_forge_bonus
		_departure_status.text = "铸造次数已用尽" if attempts <= 0 else "铸造可跳过"


func _begin_forge() -> void:
	if _session.begin_forge(_forge_selection):
		GameAudio.play(&"ui_management_choice")
		GameAudio.play(&"ui_management_forge")
	elif not _session.is_forging() and _forge_selection.is_empty():
		var state := _session.get_state()
		_forge_guide.text = ("材料不足" if not Rules.can_afford(state, "materials", Rules.exact_forge_batch_cost(state, 1))
			else "请选择要铸造的弹种")


func _show_efficiency(percent: int) -> void:
	_compass_hint.text = "[b]当前铸造效率 +%d%%[/b]" % percent


func _finish_forge(position_fraction: float) -> void:
	var bonus := Rules.forge_bonus_percent(position_fraction)
	var batch := _forge_selection.duplicate()
	var state := _session.get_state()
	var reward_parts := PackedStringArray()
	for kind in batch:
		reward_parts.append("%s +%d" % [Rules.AMMO_NAMES[kind], Rules.forge_yield(state, kind, bonus)])
	_last_forge_bonus = bonus
	_forge_selection.clear()
	GameAudio.stop_event(&"ui_management_forge", 0.18)
	var ding_pitch := 1.14 if bonus >= Rules.FORGE_GREEN_BONUS else (1.03 if bonus > 0 else 0.94)
	GameAudio.play(&"ui_forge_ding", -1, ding_pitch)
	_forge_qte.play_hit_effect(position_fraction, bonus)
	_spawn_forge_reward_popup(position_fraction, bonus, "  ".join(reward_parts))
	_session.finish_forge(position_fraction)


func _spawn_forge_reward_popup(position_fraction: float, bonus: int, summary: String) -> void:
	if summary.is_empty():
		return
	var grade := "绝佳 +%d%%！" % bonus if bonus >= Rules.FORGE_GREEN_BONUS else (
		"精炼 +%d%%" % bonus if bonus > 0 else "成批铸成")
	var label := _label("%s  %s" % [grade, summary], &"Heading")
	label.name = "ForgeRewardPopup"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 21 if bonus >= Rules.FORGE_GREEN_BONUS else 18)
	var fill_col := Color("#98ffbe") if bonus >= Rules.FORGE_GREEN_BONUS else (
		Color("#ffe58a") if bonus > 0 else Color("#fff4dc"))
	var outline_col := Color("#153d28") if bonus >= Rules.FORGE_GREEN_BONUS else (
		Color("#4a3210") if bonus > 0 else Color("#3c2d23"))
	label.add_theme_color_override("font_color", fill_col)
	label.add_theme_color_override("font_outline_color", outline_col)
	label.add_theme_constant_override("outline_size", 6)
	_feedback.add_child(label)
	var anchor := _forge_qte.marker_global_position(position_fraction)
	var popup_size := label.get_combined_minimum_size()
	var start_pos := Vector2(anchor.x - popup_size.x * 0.5, anchor.y - popup_size.y - 18.0) - _feedback.global_position
	start_pos.x = clampf(start_pos.x, 12.0, maxf(12.0, _feedback.size.x - popup_size.x - 12.0))
	label.position = start_pos
	label.pivot_offset = popup_size * 0.5
	label.scale = Vector2(0.84, 0.84)
	var tween := label.create_tween().set_parallel()
	tween.tween_property(label, "scale", Vector2(1.06, 1.06), 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "position:y", start_pos.y - 34.0, 1.05).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate:a", 0.0, 0.42).set_delay(0.66).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(label.queue_free)


func _purchase_upgrade(branch: String, rank: int) -> void:
	if _session.purchase_upgrade(branch, rank):
		GameAudio.play(&"ui_management_choice")


func _on_settled(entry: Dictionary) -> void:
	if not is_node_ready():
		return
	_ledger = _session.get_ledger()
	_ledger_index = _ledger.size() - 1
	_render_ledger(true)
	var day := _day
	await get_tree().process_frame
	if is_inside_tree() and visible and _day == day:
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
	_ledger_body.tooltip_text = ""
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
		if entry.title == "入港补给":
			lines.append("回港自动发物资，灯火越亮越多")
			_ledger_body.tooltip_text = "入港时按灯火档位自动发放物资，账本列出本次实际收到的补给。"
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


func _ignore_navigation_double_click(event: InputEvent, button: Button) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and event.double_click:
		button.accept_event()


func _advance() -> void:
	if _review_stage >= 0:
		_review_stage = -1
		_refresh()
		GameAudio.play(&"ui_management_page")
		return
	if not _session.advance_stage():
		return
	if _session.get_stage() == Rules.Stage.COMPLETE:
		if _campaign_autosave and CampaignSave.write(_session.battle_checkpoint()) != OK:
			push_warning("经营结算后的自动存档失败")
	else:
		GameAudio.play(&"ui_management_page")


func _queue_departure() -> void:
	if _departure_queued:
		return
	_departure_queued = true
	GameAudio.play(&"ui_management_gong")
	var session := _session
	if overlay_mode:
		await get_tree().create_timer(0.10).timeout
		if not is_inside_tree() or _session != session:
			return
		await _play_slide_transition(false)
		if not is_inside_tree() or _session != session:
			return
	else:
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
		battle.campaign_autosave = _campaign_autosave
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
