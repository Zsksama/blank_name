@tool
class_name FortWall
extends Node2D

const REFERENCE_SIZE := Vector2(112, 360)
const GATE_SILL := Vector2(77, 222)
const FOOT_ROWS := 24.0
# 原图上的海侧石壁坐标，按航道顺序从上到下排列。
const CANNON_POINTS := [
	Vector2(101, 86),
	Vector2(103, 138),
	Vector2(100, 147),
	Vector2(104, 270),
	Vector2(103, 330),
]

@export var texture: AtlasTexture:
	set(value):
		texture = value
		queue_redraw()
@export var draw_to_bottom_edge := false

var _art_scale := 2.0


func _ready() -> void:
	if draw_to_bottom_edge and not Engine.is_editor_hint():
		get_viewport().size_changed.connect(queue_redraw)


func fit_height(height: float) -> void:
	_art_scale = height / REFERENCE_SIZE.y
	queue_redraw()


func art_rect() -> Rect2:
	return Rect2(Vector2.ZERO, REFERENCE_SIZE * _art_scale)


func art_point(point: Vector2) -> Vector2:
	return point * _art_scale


func _draw() -> void:
	if texture == null or texture.atlas == null:
		return
	var bounds := art_rect()
	draw_texture_rect_region(texture.atlas, bounds, texture.region)
	if draw_to_bottom_edge and not Engine.is_editor_hint():
		var view := get_global_transform_with_canvas().affine_inverse() * get_viewport_rect()
		if view.end.y > bounds.end.y:
			_draw_foot(bounds, view.end.y)


func _draw_foot(bounds: Rect2, view_bottom: float) -> void:
	# 镜像交替铺最后一段石墙，避免接缝。炮位和受击轮廓继续用原画幅。
	var source := texture.region
	var source_height := roundf(source.size.y * FOOT_ROWS / REFERENCE_SIZE.y)
	source.position.y = source.end.y - source_height
	source.size.y = source_height
	var strip_height := source_height * bounds.size.y / texture.region.size.y
	var strip := Rect2(0.0, 0.0, bounds.size.x, strip_height)
	var top := bounds.end.y
	var flipped := true
	while top < view_bottom:
		var origin_y := top + strip_height if flipped else top
		draw_set_transform(Vector2(0.0, origin_y), 0.0, Vector2(1.0, -1.0 if flipped else 1.0))
		draw_texture_rect_region(texture.atlas, strip, source)
		top += strip_height
		flipped = not flipped
	draw_set_transform(Vector2.ZERO)


## 城墙从画面左缘连续铺到海侧。合并轮廓宽度相同的行，保留水门的内凹。
func hit_sections() -> Array[Rect2]:
	var sections: Array[Rect2] = []
	if texture == null or texture.atlas == null:
		return sections
	var image := texture.atlas.get_image()
	var source := Rect2i(texture.region)
	var source_per_pixel := Vector2(source.size) / REFERENCE_SIZE
	for row in range(int(REFERENCE_SIZE.y)):
		var source_y := source.position.y + floori((row + 0.5) * source_per_pixel.y)
		var edge := source.end.x
		while edge > source.position.x and image.get_pixel(edge - 1, source_y).a < 0.5:
			edge -= 1
		var width := (edge - source.position.x) * _art_scale / source_per_pixel.x
		if width <= 0.0:
			continue
		var top := row * _art_scale
		if not sections.is_empty() and is_equal_approx(sections[-1].size.x, width) and is_equal_approx(sections[-1].end.y, top):
			sections[-1].size.y += _art_scale
		else:
			sections.append(Rect2(0.0, top, width, _art_scale))
	for index in range(sections.size()):
		sections[index] = global_transform * sections[index]
	return sections
