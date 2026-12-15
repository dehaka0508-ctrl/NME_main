class_name NpcUnit
extends Unit
## 주민·아이 등 NPC. 행동: idle(제자리), wander(집 주변 배회), guide(일행을 안내).

signal guide_finished(npc: NpcUnit)

const WAIT_DISTANCE := 7.0 * 32.0  # 일행이 이보다 멀면 안내를 멈추고 기다린다.

var speaker := ""
var talk_options: Array = []
var behavior := "idle"
var home_cell := Vector2i.ZERO
var wander_radius := 3
var guide_cells: Array[Vector2i] = []
var guide_index := 0
var guide_flag := ""
var party_provider: Callable
var waiting := false:
	set(v):
		if waiting != v:
			waiting = v
			queue_redraw()

var _wander_timer := 0.0


func _ready() -> void:
	_wander_timer = randf_range(1.0, 4.0)


func start_guide(cells: Array, flag: String, start_index: int = 0) -> void:
	guide_cells.clear()
	for c in cells:
		guide_cells.append(Vector2i(int(c[0]), int(c[1])))
	guide_index = start_index
	guide_flag = flag
	behavior = "guide"


func _process(delta: float) -> void:
	super(delta)
	match behavior:
		"wander":
			_update_wander(delta)
		"guide":
			_update_guide()


func _update_wander(delta: float) -> void:
	if is_moving():
		return
	_wander_timer -= delta
	if _wander_timer > 0.0:
		return
	_wander_timer = randf_range(2.5, 6.0)
	var offset := Vector2i(randi_range(-wander_radius, wander_radius), randi_range(-wander_radius, wander_radius))
	var c := home_cell + offset
	if world.is_walkable(c):
		move_to(world.cell_to_world(c))


func _update_guide() -> void:
	if guide_index >= guide_cells.size():
		return
	var nearest := INF
	if party_provider.is_valid():
		for u in party_provider.call():
			nearest = minf(nearest, position.distance_to(u.position))
	if nearest > WAIT_DISTANCE:
		if is_moving():
			stop()
		waiting = true
		return
	waiting = false
	if is_moving():
		return
	var target := world.cell_to_world(guide_cells[guide_index])
	if position.distance_to(target) < 4.0:
		guide_index += 1
		if guide_index >= guide_cells.size():
			behavior = "idle"
			guide_finished.emit(self)
			return
		target = world.cell_to_world(guide_cells[guide_index])
	move_to(target)


## 현재 플래그에 맞는 대화 id (조건을 만족하는 마지막 항목).
func current_talk() -> String:
	var chosen := ""
	for opt in talk_options:
		if GameState.flags_all(opt.get("require", [])):
			chosen = str(opt.get("dialogue", ""))
	return chosen


func _draw() -> void:
	super()
	if waiting and not downed:
		draw_string_outline(UI_FONT, Vector2(-40, -56 * body_scale), "이쪽이에요!", HORIZONTAL_ALIGNMENT_CENTER, 80, 12, 4, Color(0, 0, 0, 0.8))
		draw_string(UI_FONT, Vector2(-40, -56 * body_scale), "이쪽이에요!", HORIZONTAL_ALIGNMENT_CENTER, 80, 12, Color("#ffe08a"))
