extends Node2D
## 堡-海连接处动态浪沫（M2）、堡体水下深潜地基（海底基础）与海浪拍打堡底动画（M3）。
## 全部采用 2px 像素网格对齐绘制，与敌船和石堡像素画风统一；随波浪与天气同步。
## 水下地基层按航道分片置于海面之上、船只与堡体之下（content_z(lane) - 1），确保船只航经堡脚时遮挡关系正确。

const CRASH_SHEET := preload("res://Assets/Art/Effects/fort_wave_crash.png")
const CRASH_FRAMES := 4
const FOAM_LIGHT := Color("#f2fcff")
const FOAM_CYAN := Color("#9bd6e8")
const FOAM_MID := Color("#5ba6be")
const SHADOW_DEEP := Color("#071c2b")
const ABYSS_DEEP := Color("#041320")
const SUB_STONE_TOP := Color("#16485e")
const SUB_STONE_MID := Color("#0e3346")
const SUB_STONE_DEEP := Color("#082132")
const SUB_MORTAR := Color("#041420")
const SUB_CAUSTIC := Color("#74cce0")

class CrashCycle:
	var lane: int
	var phase: float
	var period: float
	var timer: float
	var active_age := -1.0
	var duration := 0.72
	var scale := 1.0
	var y_bias := 0.0

class SprayDrop:
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var age := 0.0
	var life := 0.0
	var size := 2.0
	var bright := true

class SubmergedBand extends Node2D:
	var owner_surf: Node2D
	var band_lane := 0

	func _draw() -> void:
		if owner_surf != null:
			owner_surf.call("_draw_submerged_band", self, band_lane)

var _lanes: Lanes
var _fortress: Node2D
var _cycles: Array[CrashCycle] = []
var _drops: Array[SprayDrop] = []
var _submerged_bands: Array[SubmergedBand] = []
var _drop_cursor := 0
var _clock := 0.0
var _weather_tint := Color.WHITE
var _intensity := 1.0
var _speed_scale := 1.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	z_index = 1
	_rng.seed = 155803
	for i in range(56):
		_drops.append(SprayDrop.new())


func configure(fortress: Node2D, lanes: Lanes) -> void:
	_fortress = fortress
	_lanes = lanes
	_cycles.clear()
	for old_band in _submerged_bands:
		if is_instance_valid(old_band):
			old_band.queue_free()
	_submerged_bands.clear()
	if _lanes == null:
		return
	for lane in range(_lanes.lane_count):
		var cycle := CrashCycle.new()
		cycle.lane = lane
		cycle.phase = lane * 1.43
		cycle.period = 1.05 + float(lane % 3) * 0.28
		# Stagger so 2 bastions already show lively surf right at battle start
		if lane == 1 or lane == 4:
			cycle.active_age = 0.14 * float(lane)
			cycle.timer = 0.0
		else:
			cycle.timer = 0.28 + float(lane) * 0.24
		cycle.scale = 0.54 if lane == 2 else lerpf(0.86, 1.18, float(lane) / maxf(1.0, float(_lanes.lane_count - 1)))
		cycle.y_bias = 0.0 if lane == 2 else 2.0
		_cycles.append(cycle)

		# Per-lane underwater foundation band: strictly above WaterBand and below ships & FortVisual
		var band := SubmergedBand.new()
		band.name = "SubmergedFoundation%d" % lane
		band.owner_surf = self
		band.band_lane = lane
		band.z_as_relative = false
		band.z_index = _lanes.content_z(lane) - 1
		band.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		band.material = _lanes.water_effect_material
		add_child(band)
		_submerged_bands.append(band)
	_redraw_all()


func set_weather(tint: Color, wave_amplitude: float = 1.0, wave_speed: float = 1.0) -> void:
	_weather_tint = tint
	_intensity = clampf(wave_amplitude, 0.65, 2.2)
	_speed_scale = clampf(wave_speed, 0.65, 2.0)
	_redraw_all()


func _redraw_all() -> void:
	queue_redraw()
	for band in _submerged_bands:
		if is_instance_valid(band):
			band.queue_redraw()


func _process(delta: float) -> void:
	if _lanes == null or _fortress == null or _lanes.sea == null:
		return
	if not _lanes.sea.waves_enabled:
		return
	var step := delta * _speed_scale
	_clock += step

	if material != _lanes.water_effect_material:
		material = _lanes.water_effect_material
		for band in _submerged_bands:
			if is_instance_valid(band):
				band.material = _lanes.water_effect_material

	for cycle in _cycles:
		if cycle.active_age >= 0.0:
			cycle.active_age += step
			if cycle.active_age >= cycle.duration:
				cycle.active_age = -1.0
				cycle.timer = cycle.period * _rng.randf_range(0.65, 1.15) / maxf(0.85, sqrt(_intensity))
		else:
			cycle.timer -= step
			if cycle.timer <= 0.0:
				cycle.active_age = 0.0
				cycle.duration = _rng.randf_range(0.62, 0.82) / maxf(0.88, sqrt(_speed_scale))
				_spawn_crash_droplets(cycle)

	for drop in _drops:
		if drop.life <= 0.0:
			continue
		drop.age += delta
		if drop.age >= drop.life:
			drop.life = 0.0
			continue
		drop.vel.y += 170.0 * delta
		drop.pos += drop.vel * delta

	_redraw_all()


func _shore_point(lane: int, y_bias: float = 0.0) -> Vector2:
	if lane == 2 and _fortress != null:
		# Anchor water-gate surf cleanly outside the right gate pier (clear of Bastion 3's dry merlons!)
		var gate_world: Vector2 = _fortress.gate_entrance()
		var local_gate := _lanes.to_local(gate_world)
		var ripple := sin(_clock * 2.4 + 1.2) * 2.0 * _intensity
		return to_local(_lanes.to_global(Vector2(local_gate.x + 8.0, local_gate.y - 4.0 + ripple + y_bias)))
	var base_y := _lanes.lane_bottom_y(lane) - 6.0 + y_bias
	var world_y := _lanes.to_global(Vector2(0.0, base_y)).y
	var edge_x: float = _fortress.target_x(lane) if _fortress != null else _lanes.to_global(Vector2(_lanes.sea_left, 0.0)).x
	var local_x := _lanes.to_local(Vector2(edge_x, world_y)).x
	var wave_y := _lanes.sea.surface_y(lane, local_x + 4.0) - 4.0 + y_bias
	return to_local(_lanes.to_global(Vector2(local_x, wave_y)))


func _spawn_crash_droplets(cycle: CrashCycle) -> void:
	var origin := _shore_point(cycle.lane, cycle.y_bias)
	var count := roundi(clampf(7.0 * _intensity, 5.0, 13.0))
	for i in range(count):
		var drop := _drops[_drop_cursor]
		_drop_cursor = (_drop_cursor + 1) % _drops.size()
		drop.pos = origin + Vector2(_rng.randf_range(-4.0, 8.0), _rng.randf_range(-16.0, 2.0))
		drop.vel = Vector2(
			_rng.randf_range(18.0, 68.0) * cycle.scale * sqrt(_intensity),
			_rng.randf_range(-92.0, -34.0) * cycle.scale * sqrt(_intensity)
		)
		drop.age = 0.0
		drop.life = _rng.randf_range(0.32, 0.62)
		drop.size = 2.0 if _rng.randf() < 0.55 else 4.0
		drop.bright = _rng.randf() < 0.65


func _snap2(v: float) -> float:
	return roundf(v * 0.5) * 2.0


func _art_scale_y() -> float:
	if _fortress == null:
		return 1.0
	var bounds: Rect2 = _fortress.art_bounds()
	return bounds.size.y / 720.0 if bounds.size.y > 1.0 else 1.0


func _art_pos(ax: float, ay: float) -> Vector2:
	if _fortress == null:
		return Vector2(ax, ay)
	var bounds: Rect2 = _fortress.art_bounds()
	var sx := bounds.size.x / 224.0
	var sy := bounds.size.y / 720.0
	return to_local(bounds.position + Vector2(ax * sx, ay * sy))


## 判断给定艺术像素 Y 坐标是否位于堡体真正入水的“底脚水线区”（区分上方高耸的干石顶面与底部入水段）。
func _is_wet_waterline_art_y(ay: float) -> bool:
	return (
		(ay >= 184.0 and ay <= 226.0)    # 1 号敌台入水底脚
		or (ay >= 312.0 and ay <= 354.0) # 2 号敌台入水底脚
		or (ay >= 418.0 and ay <= 456.0) # 水门幕墙入水段
		or (ay >= 566.0 and ay <= 610.0) # 3 号敌台入水底脚
		or (ay >= 678.0)                 # 4 号敌台入水底脚及底部延展
	)


func _world_y_to_art_y(world_y: float) -> float:
	if _fortress == null:
		return world_y
	var bounds: Rect2 = _fortress.art_bounds()
	if bounds.size.y <= 1.0:
		return world_y
	return (world_y - bounds.position.y) * 720.0 / bounds.size.y


## 按航道分层绘制堡体深入海底的阶梯条石地基、水下抛石护脚、海床深影与水下焦散波纹。
func _draw_submerged_band(canvas: Node2D, lane: int) -> void:
	if _lanes == null or _fortress == null or _lanes.sea == null:
		return
	var sections: Array[Rect2] = _fortress.hit_sections
	if sections.is_empty():
		return
	var sy := _art_scale_y()
	var sea_top := to_local(_lanes.to_global(Vector2(0.0, _lanes.sea_top))).y
	var view := get_global_transform_with_canvas().affine_inverse() * get_viewport_rect()
	var sea_bottom := maxf(to_local(_lanes.to_global(Vector2(0.0, _lanes.sea_bottom))).y, view.end.y)

	# 1. Seaward underwater footings strictly at each bastion's wet base + soft cast shadow beside dry upper walls
	var y_start := sea_top if lane == 0 else to_local(_lanes.to_global(Vector2(0.0, _lanes.lane_bottom_y(lane - 1)))).y
	var y_end := sea_bottom if lane == _lanes.lane_count - 1 else to_local(_lanes.to_global(Vector2(0.0, _lanes.lane_bottom_y(lane)))).y
	_draw_seaward_submerged_shelf(canvas, sections, y_start, y_end + 2.0, lane, sy)

	# 2. Plunging south-facing underwater foundations directly beneath projecting bastions!
	#    Each bastion's south wall continues deep underwater in battered stepped granite courses + submerged boulders.
	if lane == 0:
		# Bastion 1 bottom-right sea pocket (art x=178..224, y=224 plunging 38px down into seabed)
		_draw_plunging_south_foundation(canvas, _art_pos(178.0, 224.0), 46.0 * sy, 38.0 * sy, 1.3, 0.90)
	elif lane == 2:
		# HERO SPOT: Bastion 2 entire 70px south sea wall (art x=152..224, y=352 plunging 72px deep into harbor channel!)
		_draw_plunging_south_foundation(canvas, _art_pos(152.0, 352.0), 72.0 * sy, 72.0 * sy, 2.7, 1.0)
		# Deep shaded harbor channel floor along the recessed water gate (art x=152..192, y=412..458)
		_draw_watergate_submerged_apron(canvas, sy)
	elif lane == 4:
		# Bastion 3 bottom-right sea pocket (art x=192..224, y=608 plunging 42px deep into seabed)
		_draw_plunging_south_foundation(canvas, _art_pos(192.0, 608.0), 34.0 * sy, 42.0 * sy, 4.1, 0.96)


func _draw_plunging_south_foundation(
	canvas: Node2D, top_left: Vector2, width: float, depth: float, seed: float, strength: float
) -> void:
	var x0 := _snap2(top_left.x)
	var y0 := _snap2(top_left.y)
	var w := _snap2(width)
	var d_max := _snap2(depth)
	var caustic_mul := _weather_tint.lerp(Color.WHITE, 0.25)

	# Pass A: Deep seabed drop-off trench shadow tapering smoothly into the ocean floor
	var dy := 0.0
	while dy < d_max:
		var frac := dy / maxf(1.0, d_max)
		var flare := _snap2(frac * 14.0)  # Battered/flared foundation widens slightly seaward as it goes deeper
		var wobble := _snap2(sin((y0 + dy) * 0.16 - _clock * 2.4 + seed) * (1.2 + 2.2 * frac) * _intensity)
		var row_a := (1.0 - frac * frac) * 0.56 * strength
		var col := SHADOW_DEEP.lerp(ABYSS_DEEP, frac)
		canvas.draw_rect(Rect2(x0 - 2.0 + wobble * 0.5, y0 + dy, w + flare + 10.0, 4.0), Color(col, row_a))
		# Softer outer abyssal halo
		canvas.draw_rect(Rect2(x0 + w + flare + 8.0 + wobble * 0.5, y0 + dy, 8.0, 4.0), Color(ABYSS_DEEP, row_a * 0.42))
		dy += 4.0

	# Pass B: 4 stepped submerged cyclopean granite courses descending beneath the waves!
	var course_heights: Array[float] = [10.0, 12.0, 14.0, 16.0]
	var cur_y := 0.0
	for c_idx in range(course_heights.size()):
		var ch := _snap2(course_heights[c_idx])
		if cur_y >= d_max - 6.0:
			break
		var frac := (cur_y + ch * 0.5) / maxf(1.0, d_max)
		var step_flare := _snap2(float(c_idx) * 3.5)
		var course_w := w + step_flare
		var stone_a := clampf((1.0 - frac * 0.92) * 0.78 * strength, 0.08, 0.78)
		var base_stone := SUB_STONE_TOP.lerp(SUB_STONE_DEEP, clampf(frac * 1.15, 0.0, 1.0))
		var hi_stone := SUB_STONE_TOP.lightened(0.16).lerp(SUB_STONE_MID, frac)

		# Individual staggered massive granite blocks inside this submerged course
		var bx := 0.0
		var b_idx := 0
		var stagger := 8.0 if (c_idx % 2 == 1) else 0.0
		while bx < course_w:
			var bw := 16.0 if ((b_idx + c_idx) % 3 != 0) else 22.0
			if bx == 0.0 and stagger > 0.0:
				bw = stagger + 8.0
			var seg_w := minf(bw, course_w - bx)
			if seg_w < 6.0:
				break
			var wobble := _snap2(sin((y0 + cur_y + float(b_idx) * 3.0) * 0.15 - _clock * 2.5 + seed) * (1.0 + 1.8 * frac) * _intensity)
			var rx := _snap2(x0 + bx + wobble)
			var ry := _snap2(y0 + cur_y)
			var block_col := base_stone if ((b_idx + c_idx) % 2 == 0) else base_stone.darkened(0.14)
			# Main submerged stone block
			canvas.draw_rect(Rect2(rx, ry, seg_w, ch), Color(block_col, stone_a))
			# Recessed underwater mortar top & vertical joint
			canvas.draw_rect(Rect2(rx, ry, seg_w, 2.0), Color(SUB_MORTAR, stone_a * 0.9))
			canvas.draw_rect(Rect2(rx, ry, 2.0, ch), Color(SUB_MORTAR, stone_a * 0.8))
			# Faint top-ledge catchlight on stepped underwater terrace (strongest near surface)
			if c_idx <= 2:
				canvas.draw_rect(Rect2(rx + 2.0, ry + 2.0, maxf(2.0, seg_w - 4.0), 2.0), Color(hi_stone, stone_a * 0.68))
			# Animated underwater caustic dapple shimmering across shallow submerged stones
			if c_idx <= 1:
				var caust_wave := sin(_clock * 3.1 + float(b_idx) * 1.7 + float(c_idx) * 2.1 + seed)
				if caust_wave > 0.25:
					var cx := _snap2(rx + 4.0 + caust_wave * 4.0)
					canvas.draw_rect(Rect2(cx, ry + 4.0, 6.0, 2.0), Color(SUB_CAUSTIC * caustic_mul, (caust_wave - 0.25) * 0.30 * strength))
			bx += seg_w
			b_idx += 1
		cur_y += ch

	# Pass C: Submerged riprap boulders scattered along the deep seabed toe
	var boulder_count := maxi(3, roundi(w / 14.0))
	for bi in range(boulder_count):
		var t := (float(bi) + 0.35) / float(boulder_count)
		var bx_off := _snap2(t * (w + 10.0) + sin(float(bi) * 2.7 + seed) * 4.0)
		var by_off := _snap2(d_max * (0.56 + 0.24 * sin(float(bi) * 1.9 + seed)))
		var bw := 10.0 if (bi % 2 == 0) else 8.0
		var bh := 6.0 if (bi % 2 == 0) else 4.0
		var wobble := _snap2(sin((y0 + by_off) * 0.14 - _clock * 2.2 + seed) * 2.0 * _intensity)
		var b_frac := clampf(by_off / maxf(1.0, d_max), 0.0, 1.0)
		var ba := (1.0 - b_frac * 0.85) * 0.52 * strength
		canvas.draw_rect(Rect2(x0 + bx_off + wobble, y0 + by_off, bw, bh), Color(SUB_STONE_DEEP, ba))
		canvas.draw_rect(Rect2(x0 + bx_off + wobble + 2.0, y0 + by_off, maxf(2.0, bw - 4.0), 2.0), Color(SUB_STONE_MID, ba * 0.72))


func _draw_seaward_submerged_shelf(
	canvas: Node2D, sections: Array[Rect2], y_start: float, y_end: float, lane: int, sy: float
) -> void:
	var depth_scale := lerpf(0.76, 1.24, float(lane) / maxf(1.0, float(_lanes.lane_count - 1)))
	var caustic_mul := _weather_tint.lerp(Color.WHITE, 0.25)
	var y := _snap2(y_start)
	var prev_edge := -999.0
	var row_idx := 0
	while y <= y_end:
		var world_y := to_global(Vector2(0.0, y)).y
		var edge_world_x := _edge_at_world_y(sections, world_y)
		var edge_x := _snap2(to_local(Vector2(edge_world_x, world_y)).x)
		if prev_edge > -900.0 and absf(edge_x - prev_edge) > 12.0:
			prev_edge = edge_x
			y += 6.0
			row_idx += 1
			continue
		prev_edge = edge_x

		# Skip top dry watchtower above sea horizon
		if world_y < _lanes.to_global(Vector2(0.0, _lanes.sea_top)).y - 2.0:
			y += 6.0
			row_idx += 1
			continue

		var ay := _world_y_to_art_y(world_y)
		# Along high dry upper bastion walls & roofs, cast ONLY a subtle wall shadow onto the distant water —
		# never draw submerged seabed boulders or surf sticking out of a dry rooftop!
		if not _is_wet_waterline_art_y(ay):
			var dry_sh_w := _snap2(10.0 * depth_scale * sy)
			canvas.draw_rect(Rect2(edge_x - 2.0, y, dry_sh_w, 6.0), Color(ABYSS_DEEP, 0.16))
			canvas.draw_rect(Rect2(edge_x + dry_sh_w - 2.0, y, 6.0, 6.0), Color(ABYSS_DEEP, 0.08))
			y += 6.0
			row_idx += 1
			continue

		var wobble := _snap2(sin(y * 0.11 - _clock * 2.4 + float(lane)) * 2.0 * _intensity)
		var shelf_w := _snap2((14.0 + 4.0 * sin(y * 0.08 + float(lane))) * depth_scale * sy)
		var abyss_w := _snap2((30.0 + 6.0 * cos(y * 0.06)) * depth_scale * sy)

		# 1. Deep seabed shadow halo hugging the fortress base out into deep sea
		canvas.draw_rect(Rect2(edge_x - 2.0, y, abyss_w, 6.0), Color(ABYSS_DEEP, 0.34))
		canvas.draw_rect(Rect2(edge_x + abyss_w - 2.0, y, _snap2(10.0 * depth_scale), 6.0), Color(ABYSS_DEEP, 0.16))

		# 2. Stepped submerged granite footing blocks jutting beneath the waves along the wall base
		var block_alt := ((row_idx / 2) % 2 == 0)
		var step1_w := _snap2(shelf_w * (0.68 if block_alt else 0.56))
		var step2_w := _snap2(shelf_w + (4.0 if not block_alt else 0.0))
		canvas.draw_rect(Rect2(edge_x - 2.0 + wobble * 0.5, y, step2_w, 6.0), Color(SUB_STONE_DEEP, 0.52))
		canvas.draw_rect(Rect2(edge_x - 2.0 + wobble * 0.5, y, step1_w, 6.0), Color(SUB_STONE_MID if block_alt else SUB_STONE_TOP, 0.62))
		if row_idx % 2 == 0:
			# Subtle horizontal submerged masonry mortar seam & terrace highlight
			canvas.draw_rect(Rect2(edge_x - 2.0 + wobble * 0.5, y, step1_w, 2.0), Color(SUB_MORTAR, 0.58))
			canvas.draw_rect(Rect2(edge_x + 2.0 + wobble * 0.5, y + 2.0, maxf(2.0, step1_w - 4.0), 2.0), Color(SUB_STONE_TOP.lightened(0.14), 0.44))

		# 3. Occasional submerged riprap boulder resting out on the shelf
		if (row_idx % 4 == 1):
			var bx := _snap2(edge_x + shelf_w + 2.0 + wobble)
			var bw := _snap2(8.0 * depth_scale)
			canvas.draw_rect(Rect2(bx, y, bw, 6.0), Color(SUB_STONE_DEEP, 0.44))
			canvas.draw_rect(Rect2(bx + 2.0, y, maxf(2.0, bw - 4.0), 2.0), Color(SUB_STONE_MID, 0.38))

		# 4. Gentle animated underwater caustic shimmer across shallow stone ledge
		var caust := sin(_clock * 2.9 + y * 0.17 + float(lane) * 1.4)
		if caust > 0.48:
			var cx := _snap2(edge_x + 4.0 + caust * 6.0)
			canvas.draw_rect(Rect2(cx, y + 2.0, 4.0, 2.0), Color(SUB_CAUSTIC * caustic_mul, (caust - 0.48) * 0.36))

		y += 6.0
		row_idx += 1


func _draw_watergate_submerged_apron(canvas: Node2D, sy: float) -> void:
	# Deep shadowed underwater stone sill & harbor trough right outside the embedded Option B water gate
	var p_top := _art_pos(152.0, 418.0)
	var p_bot := _art_pos(152.0, 456.0)
	var y := _snap2(p_top.y)
	while y <= p_bot.y:
		var frac := (y - p_top.y) / maxf(1.0, p_bot.y - p_top.y)
		var wobble := _snap2(sin(y * 0.14 - _clock * 2.3) * 2.0 * _intensity)
		var trough_w := _snap2((20.0 + 12.0 * sin(frac * PI)) * sy)
		canvas.draw_rect(Rect2(p_top.x - 4.0, y, trough_w + 10.0, 4.0), Color(ABYSS_DEEP, 0.36))
		canvas.draw_rect(Rect2(p_top.x - 2.0 + wobble * 0.5, y, _snap2(10.0 * sy), 4.0), Color(SUB_STONE_DEEP, 0.48))
		y += 4.0


func _draw() -> void:
	if _lanes == null or _fortress == null or _lanes.sea == null:
		return
	var foam_mul := _weather_tint.lerp(Color.WHITE, 0.28)
	var sea_top := to_local(_lanes.to_global(Vector2(0.0, _lanes.sea_top))).y
	var view := get_global_transform_with_canvas().affine_inverse() * get_viewport_rect()
	var sea_bottom := maxf(to_local(_lanes.to_global(Vector2(0.0, _lanes.sea_bottom))).y, view.end.y)
	var sy := _art_scale_y()

	# 1. M2: Vertical seaward pixel waterline meniscus & broken organic foam
	_draw_pixel_shoreline(sea_top, sea_bottom, foam_mul)

	# 2. M2: Horizontal south-facing waterline foam along Bastion 1, Bastion 2 (68px harbor wall!) & Bastion 3!
	_draw_horizontal_waterline(_art_pos(182.0, 224.0), 42.0 * sy, foam_mul, 1.1)
	_draw_horizontal_waterline(_art_pos(154.0, 352.0), 70.0 * sy, foam_mul, 2.5)
	_draw_horizontal_waterline(_art_pos(194.0, 608.0), 30.0 * sy, foam_mul, 4.2)

	# 3. M2: Subtle stepped pixel ripples inside the water-gate harbor channel
	_draw_gate_channel_ripples(foam_mul)

	# 4. M3: Bold 4-frame pixel-art wave crash plumes slapping each bastion's wet base
	var gate_open_frac: float = float(_fortress.get("gate_open_amount")) if _fortress != null else 0.0
	if CRASH_SHEET != null:
		var frame_w := float(CRASH_SHEET.get_width()) / float(CRASH_FRAMES)
		var frame_h := float(CRASH_SHEET.get_height())
		for cycle in _cycles:
			if cycle.active_age < 0.0:
				continue
			var gate_fade := (1.0 - clampf(gate_open_frac * 2.5, 0.0, 1.0)) if cycle.lane == 2 else 1.0
			if gate_fade <= 0.02:
				continue
			var t := clampf(cycle.active_age / maxf(cycle.duration, 0.001), 0.0, 0.999)
			var frame_idx := mini(CRASH_FRAMES - 1, floori(t * CRASH_FRAMES))
			var pt := _shore_point(cycle.lane, cycle.y_bias)
			var storm_boost := lerpf(0.95, 1.32, clampf((_intensity - 0.8) * 0.75, 0.0, 1.0))
			var w := _snap2(58.0 * cycle.scale * storm_boost)
			var h := _snap2(60.0 * cycle.scale * storm_boost)
			var alpha := clampf(sin(t * PI) * 1.18, 0.0, 0.96) * gate_fade
			var dest := Rect2(_snap2(pt.x - 8.0), _snap2(pt.y - h + 10.0), w, h)
			var src := Rect2(frame_idx * frame_w, 0.0, frame_w, frame_h)
			draw_texture_rect_region(CRASH_SHEET, dest, src, Color(foam_mul, alpha))

	# 5. Crisp 2px/4px pixel-snapped arching spray droplets
	for drop in _drops:
		if drop.life <= 0.0:
			continue
		var frac := 1.0 - drop.age / drop.life
		var base_col := FOAM_LIGHT if drop.bright else FOAM_CYAN
		var col := Color(base_col * foam_mul, clampf(frac * 1.1, 0.0, 0.92))
		draw_rect(Rect2(_snap2(drop.pos.x), _snap2(drop.pos.y), drop.size, drop.size), col)


func _draw_horizontal_waterline(start: Vector2, width: float, foam_mul: Color, seed: float) -> void:
	# Wraps dark wet water-contact meniscus + animated broken pixel foam across south-facing bastion bases!
	var x0 := _snap2(start.x)
	var y0 := _snap2(start.y)
	var w := _snap2(width)
	var x := 0.0
	while x < w:
		var surge := sin((x0 + x) * 0.14 - _clock * 2.6 + seed) * 2.0 * _intensity
		var ly := _snap2(y0 + surge * 0.65)
		# Dark meniscus right where stone plunges into the water
		draw_rect(Rect2(x0 + x, ly - 2.0, 4.0, 4.0), Color(SHADOW_DEEP, 0.42))
		# Broken organic lapping sea-foam crests hugging the horizontal masonry base
		var froth := sin((x0 + x) * 0.19 + _clock * 2.4 + seed) + 0.5 * cos((x0 + x) * 0.08 - _clock * 1.8)
		if froth > -0.25:
			draw_rect(Rect2(x0 + x, ly, 4.0, 2.0), Color(FOAM_CYAN * foam_mul, 0.50))
			if froth > 0.25:
				draw_rect(Rect2(x0 + x, ly, 2.0, 2.0), Color(FOAM_LIGHT * foam_mul, 0.78))
		if froth > 0.70:
			draw_rect(Rect2(x0 + x, ly + 4.0, 4.0, 2.0), Color(FOAM_MID * foam_mul, 0.34))
		x += 4.0


func _draw_pixel_shoreline(sea_top: float, sea_bottom: float, foam_mul: Color) -> void:
	var sections: Array[Rect2] = _fortress.hit_sections
	if sections.is_empty():
		return
	var y := _snap2(sea_top)
	var prev_edge := -999.0
	while y <= sea_bottom:
		var world_y := to_global(Vector2(0.0, y)).y
		var edge_world_x := _edge_at_world_y(sections, world_y)
		var edge_x := _snap2(to_local(Vector2(edge_world_x, world_y)).x)
		if prev_edge > -900.0 and absf(edge_x - prev_edge) > 12.0:
			prev_edge = edge_x
			y += 4.0
			continue
		prev_edge = edge_x

		# Only lap waterline foam along each bastion's TRUE wet tidal base (never on dry upper rooftops!)
		var ay := _world_y_to_art_y(world_y)
		if not _is_wet_waterline_art_y(ay):
			y += 4.0
			continue
		# When water gate is open for a passing ship, suppress foreground foam bars across the doorway mouth
		# so shoreline froth never paints across the emerging ship's hull!
		var gate_open_frac: float = float(_fortress.get("gate_open_amount")) if _fortress != null else 0.0
		if gate_open_frac > 0.12 and ay >= 416.0 and ay <= 456.0:
			y += 4.0
			continue

		var depth := clampf((y - sea_top) / maxf(1.0, sea_bottom - sea_top), 0.0, 1.0)
		var wave := sin(y * 0.055 - _clock * 2.5) * 0.65 + cos(y * 0.13 + _clock * 3.4) * 0.35
		var surge := wave * (2.5 + 2.5 * depth) * _intensity

		# Dark wet water-contact meniscus strictly at the sea edge
		var sh_w := _snap2(6.0 + maxf(0.0, surge * 0.7))
		draw_rect(Rect2(edge_x - 2.0, y, sh_w, 4.0), Color(SHADOW_DEEP, 0.40))

		# Broken organic 2px-grid pixel-art foam flecks & froth bars lapping the stone edge
		var froth_mask := sin(y * 0.092 - _clock * 2.8) + 0.55 * sin(y * 0.21 + _clock * 1.9)
		if froth_mask > -0.35:
			var foam_x := _snap2(edge_x - 2.0 + maxf(-2.0, surge * 0.55))
			var foam_w := _snap2(4.0 + clampf((froth_mask + 0.35) * 5.0 * _intensity, 2.0, 10.0))
			draw_rect(Rect2(foam_x, y, foam_w, 2.0), Color(FOAM_CYAN * foam_mul, 0.48))
			if froth_mask > 0.20:
				var crest_w := _snap2(maxf(2.0, foam_w * 0.52))
				draw_rect(Rect2(foam_x + 2.0, y, crest_w, 2.0), Color(FOAM_LIGHT * foam_mul, 0.76))
		if froth_mask > 0.65:
			var speck_x := _snap2(edge_x + 10.0 + absf(surge) * 1.4)
			draw_rect(Rect2(speck_x, y + 2.0, 4.0, 2.0), Color(FOAM_MID * foam_mul, 0.36))
		y += 4.0


func _draw_gate_channel_ripples(foam_mul: Color) -> void:
	var gate: Vector2 = to_local(_fortress.gate_entrance())
	for i in range(4):
		var phase := fposmod(_clock * 0.58 + float(i) * 0.25, 1.0)
		var rx := _snap2(lerpf(gate.x + 56.0, gate.x + 2.0, phase))
		var ry := _snap2(gate.y - 26.0 + float(i) * 11.0 + sin(_clock * 2.2 + float(i)) * 2.0)
		var rw := _snap2(lerpf(14.0, 8.0, phase))
		var alpha := sin(phase * PI) * 0.48
		draw_rect(Rect2(rx - rw * 0.5, ry, rw, 2.0), Color(FOAM_LIGHT * foam_mul, alpha))


func _edge_at_world_y(sections: Array[Rect2], world_y: float) -> float:
	var fallback := sections[-1].end.x
	for sec in sections:
		if sec.position.y <= world_y and world_y <= sec.end.y + 0.5:
			return sec.end.x
	return fallback
