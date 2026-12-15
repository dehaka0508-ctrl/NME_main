class_name CameraController
extends Camera2D
## 고정 각도 탑뷰 카메라.
## 마우스를 화면 가장자리·귀퉁이로 옮기면 그 방향으로 이동(RTS식 가장자리 스크롤).
## 휠: 줌 · 가운데 버튼 드래그: 이동 · Space: 선택 대원에게 이동 · Y: 선택 대원 따라가기.
## 줌 1.0 = 화면에 가로 40칸. 기획서의 상황별 시야(초반 24×14, 마을 32×18)는 이벤트에서 target_zoom으로 바꾼다.

const ZOOM_MIN := 0.6
const ZOOM_MAX := 2.4
const EDGE_MARGIN := 10.0  # 가장자리로 인식하는 두께(화면 픽셀)

var input_enabled := true
var edge_scroll_enabled := true
var target_zoom := 1.6
var pan_speed := 900.0
var _map_px := Vector2(4096, 4096)
var _focus = null
var _mid_drag := false
var _mouse_inside := true
var _window_focused := true
var _follow: Array = []


func _ready() -> void:
	# 스타크래프트처럼 커서를 창 안에 가둬서 가장자리 스크롤이 자연스럽게 되도록 한다.
	Input.mouse_mode = Input.MOUSE_MODE_CONFINED


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_MOUSE_EXIT:
			_mouse_inside = false
		NOTIFICATION_WM_MOUSE_ENTER:
			_mouse_inside = true
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			_window_focused = false
		NOTIFICATION_APPLICATION_FOCUS_IN:
			_window_focused = true
			Input.mouse_mode = Input.MOUSE_MODE_CONFINED


func set_map_size(px: Vector2) -> void:
	_map_px = px


func set_zoom_now(z: float) -> void:
	target_zoom = clampf(z, ZOOM_MIN, ZOOM_MAX)
	zoom = Vector2(target_zoom, target_zoom)


func focus_on(pos: Vector2, instant: bool = false) -> void:
	_follow.clear()
	if instant:
		position = pos
		_focus = null
		_clamp()
	else:
		_focus = pos


## 지정한 유닛들의 중심을 계속 따라간다. 수동으로 화면을 움직이면 해제된다.
func follow(units: Array) -> void:
	_follow = units.duplicate()
	_focus = null


func stop_follow() -> void:
	_follow.clear()


func is_following() -> bool:
	return not _follow.is_empty()


func _process(delta: float) -> void:
	var dir := _edge_direction() if input_enabled else Vector2.ZERO
	if dir != Vector2.ZERO:
		_focus = null
		_follow.clear()
		position += dir.normalized() * pan_speed * delta / zoom.x
	elif not _follow.is_empty():
		_follow = _follow.filter(func(u): return is_instance_valid(u))
		if not _follow.is_empty():
			var sum := Vector2.ZERO
			for u in _follow:
				sum += u.position
			position = position.lerp(sum / _follow.size(), 1.0 - exp(-8.0 * delta))
	elif _focus != null:
		var fp: Vector2 = _focus
		position = position.lerp(fp, 1.0 - exp(-7.0 * delta))
		if position.distance_to(fp) < 0.5:
			_focus = null
	var z := lerpf(zoom.x, target_zoom, 1.0 - exp(-12.0 * delta))
	zoom = Vector2(z, z)
	_clamp()


## 마우스가 화면 가장자리에 닿아 있으면 그 방향(귀퉁이는 대각선).
func _edge_direction() -> Vector2:
	if not edge_scroll_enabled or not _mouse_inside or not _window_focused or _mid_drag:
		return Vector2.ZERO
	var vp := get_viewport()
	var m := vp.get_mouse_position()
	var size := vp.get_visible_rect().size
	var dir := Vector2.ZERO
	if m.x <= EDGE_MARGIN:
		dir.x = -1
	elif m.x >= size.x - EDGE_MARGIN:
		dir.x = 1
	if m.y <= EDGE_MARGIN:
		dir.y = -1
	elif m.y >= size.y - EDGE_MARGIN:
		dir.y = 1
	return dir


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
		_follow.clear()
		position -= mm.relative / zoom.x


## 맵 밖이 보이지 않도록 카메라 위치를 제한한다.
func _clamp() -> void:
	var half := get_viewport_rect().size / zoom * 0.5
	for axis in 2:
		if _map_px[axis] <= half[axis] * 2.0:
			position[axis] = _map_px[axis] * 0.5
		else:
			position[axis] = clampf(position[axis], half[axis], _map_px[axis] - half[axis])
