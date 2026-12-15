class_name CameraController
extends Camera2D
## 고정 각도 탑뷰 카메라.
## WASD/방향키: 이동 · 휠: 줌 · 가운데 버튼 드래그: 이동 · Space: 선택 대원에게 이동.
## 줌 1.0 = 화면에 가로 40칸. 기획서의 상황별 시야(초반 24×14, 마을 32×18)는 이벤트에서 target_zoom으로 바꾼다.

const ZOOM_MIN := 0.6
const ZOOM_MAX := 2.4

var input_enabled := true
var target_zoom := 1.6
var pan_speed := 800.0
var _map_px := Vector2(4096, 4096)
var _focus = null
var _mid_drag := false


func set_map_size(px: Vector2) -> void:
	_map_px = px


func set_zoom_now(z: float) -> void:
	target_zoom = clampf(z, ZOOM_MIN, ZOOM_MAX)
	zoom = Vector2(target_zoom, target_zoom)


func focus_on(pos: Vector2, instant: bool = false) -> void:
	if instant:
		position = pos
		_focus = null
		_clamp()
	else:
		_focus = pos


func _process(delta: float) -> void:
	var dir := Vector2.ZERO
	if input_enabled and not Input.is_key_pressed(KEY_CTRL):
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
			dir.x -= 1
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
			dir.x += 1
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
			dir.y -= 1
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
			dir.y += 1
	if dir != Vector2.ZERO:
		_focus = null
		position += dir.normalized() * pan_speed * delta / zoom.x
	elif _focus != null:
		var fp: Vector2 = _focus
		position = position.lerp(fp, 1.0 - exp(-7.0 * delta))
		if position.distance_to(fp) < 0.5:
			_focus = null
	var z := lerpf(zoom.x, target_zoom, 1.0 - exp(-12.0 * delta))
	zoom = Vector2(z, z)
	_clamp()


func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			target_zoom = clampf(target_zoom * 1.12, ZOOM_MIN, ZOOM_MAX)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			target_zoom = clampf(target_zoom / 1.12, ZOOM_MIN, ZOOM_MAX)
		elif mb.button_index == MOUSE_BUTTON_MIDDLE:
			_mid_drag = mb.pressed
	elif event is InputEventMouseMotion and _mid_drag:
		var mm := event as InputEventMouseMotion
		_focus = null
		position -= mm.relative / zoom.x


## 맵 밖이 보이지 않도록 카메라 위치를 제한한다.
func _clamp() -> void:
	var half := get_viewport_rect().size / zoom * 0.5
	for axis in 2:
		if _map_px[axis] <= half[axis] * 2.0:
			position[axis] = _map_px[axis] * 0.5
		else:
			position[axis] = clampf(position[axis], half[axis], _map_px[axis] - half[axis])
