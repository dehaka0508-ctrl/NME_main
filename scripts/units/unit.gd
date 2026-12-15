class_name Unit
extends Node2D
## 분대원·NPC 공통 유닛. 1명이든 15명이든 같은 구조로 움직인다.
## 위치(position)는 발밑 기준. 지금은 사각형 임시 그래픽이며 스프라이트로 바꿀 때 _draw만 교체하면 된다.

signal arrived(unit: Unit)

const UI_FONT := preload("res://assets/fonts/ui_font.tres")
const SELECT_COLOR := Color("#8cff5a")

var unit_id := ""
var display_name := ""
var label := ""
var body_color := Color.WHITE
var body_scale := 1.0
var speed := 100.0
var world: WorldMap
var is_party := false
var downed := false:
	set(v):
		downed = v
		queue_redraw()
var selected := false:
	set(v):
		selected = v
		queue_redraw()

var path := PackedVector2Array()
var path_index := 0
var dest_cell := Vector2i(-1, -1)
var facing := Vector2.DOWN


func setup(id: String, name_text: String, short_label: String, color: Color, move_speed: float, map: WorldMap) -> void:
	unit_id = id
	display_name = name_text
	label = short_label
	body_color = color
	speed = move_speed
	world = map


func move_to(target: Vector2) -> void:
	if downed or world == null:
		return
	path = world.find_path(position, target)
	# 첫 점은 지금 서 있는 칸이므로 건너뛴다.
	path_index = 1 if path.size() > 1 else 0
	if path.size() > 0:
		dest_cell = world.world_to_cell(path[path.size() - 1])


func stop() -> void:
	path = PackedVector2Array()
	path_index = 0
	if world:
		dest_cell = world.world_to_cell(position)


func is_moving() -> bool:
	return path_index < path.size()


func _process(delta: float) -> void:
	_step_path(delta)


func _step_path(delta: float) -> void:
	if path_index >= path.size():
		return
	var target := path[path_index]
	var to := target - position
	var step := speed * delta
	if to.length() <= step:
		position = target
		path_index += 1
		if path_index >= path.size():
			path = PackedVector2Array()
			path_index = 0
			arrived.emit(self)
	else:
		var f := to.normalized()
		if f.distance_to(facing) > 0.05:
			facing = f
			queue_redraw()
		position += f * step


## 클릭 판정용 사각형(월드 좌표).
func hit_rect() -> Rect2:
	if downed:
		return Rect2(position + Vector2(-17, -16), Vector2(34, 18))
	var h := 38.0 * body_scale
	return Rect2(position + Vector2(-13, -h), Vector2(26, h + 4))


func _draw() -> void:
	# 그림자 + 선택 표시 (납작한 타원)
	draw_set_transform(Vector2(0, -1), 0.0, Vector2(1.0, 0.45))
	draw_circle(Vector2.ZERO, 13.0, Color(0, 0, 0, 0.3))
	if selected:
		draw_arc(Vector2.ZERO, 16.0, 0.0, TAU, 32, SELECT_COLOR, 3.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	var outline := Color(0, 0, 0, 0.7)
	if downed:
		# 쓰러져 있음: 가로로 누운 몸
		var body := Rect2(-15, -11, 24, 10)
		draw_rect(body, body_color.darkened(0.25))
		draw_rect(body, outline, false, 1.0)
		draw_rect(Rect2(9, -12, 8, 9), Color("#d8b08c"))
		draw_string(UI_FONT, Vector2(-30, -16), "...", HORIZONTAL_ALIGNMENT_CENTER, 60, 12, Color(1, 1, 1, 0.8))
		return

	var s := body_scale
	var body := Rect2(-9 * s, -26 * s, 18 * s, 24 * s)
	draw_rect(body, body_color)
	draw_rect(body, outline, false, 1.0)
	var head := Rect2(-6 * s, -36 * s, 12 * s, 10 * s)
	draw_rect(head, Color("#d8b08c"))
	draw_rect(head, outline, false, 1.0)
	# 바라보는 방향 표시
	draw_circle(Vector2(facing.x * 4.0 * s, -31 * s + facing.y * 2.0 * s), 1.6 * s, Color(0.1, 0.1, 0.1))
	if label != "":
		draw_string_outline(UI_FONT, Vector2(-40, -40 * s), label, HORIZONTAL_ALIGNMENT_CENTER, 80, 12, 4, Color(0, 0, 0, 0.8))
		draw_string(UI_FONT, Vector2(-40, -40 * s), label, HORIZONTAL_ALIGNMENT_CENTER, 80, 12, Color.WHITE)
