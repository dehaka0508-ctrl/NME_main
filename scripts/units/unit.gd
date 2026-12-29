class_name Unit
extends Node2D
## 분대원·NPC 공통 유닛. 1명이든 15명이든 같은 구조로 움직인다.
## 위치(position)는 발밑 기준. 스프라이트가 없는 유닛은 사각형 임시 그래픽을 유지한다.

signal arrived(unit: Unit)

const UI_FONT := preload("res://assets/fonts/ui_font.tres")
const SELECT_COLOR := Color("#8cff5a")
# 64×64 native tiles: rows right/left/down/up/fallen; columns idle + 6 walk frames.
const CHARACTER_ART := {"walker": preload("res://assets/characters/walker.png")}
const ART_CELL := 64
const WALK_FRAME_DISTANCE := 8.0  # 이동 거리에 비례해 프레임이 진행되므로 속도 변화에도 대응.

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
var walk_frame := 0
var _walk_distance := 0.0


func has_character_art() -> bool:
	return CHARACTER_ART.has(unit_id)


func character_portrait() -> Texture2D:
	if not has_character_art():
		return null
	var portrait := AtlasTexture.new()
	portrait.atlas = CHARACTER_ART[unit_id]
	portrait.region = Rect2(16, 2 * ART_CELL, 32, 32) # 정면 얼굴
	portrait.filter_clip = true
	return portrait


func character_art_region() -> Rect2:
	if downed:
		return Rect2(0, 4 * ART_CELL, ART_CELL, ART_CELL)
	var row: int
	if absf(facing.x) >= absf(facing.y):
		row = 0 if facing.x >= 0.0 else 1
	else:
		row = 2 if facing.y >= 0.0 else 3
	return Rect2(walk_frame * ART_CELL, row * ART_CELL, ART_CELL, ART_CELL)


func _reset_walk_animation() -> void:
	_walk_distance = 0.0
	if walk_frame != 0:
		walk_frame = 0
		queue_redraw()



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
	_reset_walk_animation()
	path = PackedVector2Array()
	path_index = 0
	if world:
		dest_cell = world.world_to_cell(position)


func is_moving() -> bool:
	return path_index < path.size()


func _process(delta: float) -> void:
	var old_position := position
	_step_path(delta)
	if not has_character_art():
		return
	var travelled := old_position.distance_to(position)
	if downed or not is_moving():
		_reset_walk_animation()
	elif travelled > 0.0:
		_walk_distance = fmod(_walk_distance + travelled, WALK_FRAME_DISTANCE * 6.0)
		var next_frame := 1 + int(_walk_distance / WALK_FRAME_DISTANCE)
		if next_frame != walk_frame:
			walk_frame = next_frame
			queue_redraw()


func _step_path(delta: float) -> void:
	if path_index >= path.size():
		return
	var target := path[path_index]
	var to := target - position
	var step := speed * delta
	if to.length_squared() > 0.0001:
		var f := to.normalized()
		if f.distance_to(facing) > 0.05:
			facing = f
			queue_redraw()
	if to.length() <= step:
		position = target
		path_index += 1
		if path_index >= path.size():
			path = PackedVector2Array()
			path_index = 0
			arrived.emit(self)
	else:
		position += to.normalized() * step


## 클릭 판정용 사각형(월드 좌표).
func hit_rect() -> Rect2:
	if has_character_art():
		if downed:
			return Rect2(position + Vector2(-31, -29), Vector2(62, 33))
		return Rect2(position + Vector2(-18, -62), Vector2(36, 66))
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

	if has_character_art():
		# 그림의 발밑 기준점(32, 62)을 유닛 위치와 일치시킨다.
		draw_texture_rect_region(CHARACTER_ART[unit_id],
			Rect2(-32, -62, ART_CELL, ART_CELL), character_art_region())
		if downed:
			draw_string_outline(UI_FONT, Vector2(-40, -33), "...", HORIZONTAL_ALIGNMENT_CENTER, 80, 12, 4, Color(0, 0, 0, 0.8))
			draw_string(UI_FONT, Vector2(-40, -33), "...", HORIZONTAL_ALIGNMENT_CENTER, 80, 12, Color.WHITE)
		elif label != "":
			draw_string_outline(UI_FONT, Vector2(-40, -66), label, HORIZONTAL_ALIGNMENT_CENTER, 80, 12, 4, Color(0, 0, 0, 0.8))
			draw_string(UI_FONT, Vector2(-40, -66), label, HORIZONTAL_ALIGNMENT_CENTER, 80, 12, Color.WHITE)
		return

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
