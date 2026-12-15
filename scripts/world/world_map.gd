class_name WorldMap
extends Node2D
## 타일 기반 월드 맵.
## 지형·충돌 데이터(tiles, astar)와 그래픽(_draw)을 분리했다. 지금은 사각형 임시 그래픽이고,
## 나중에 실제 타일셋으로 바꿔도 길찾기·이벤트 코드는 그대로 쓸 수 있다.

const TILE := 32

enum T { GRASS, TREE, PATH, ROCK, WATER, HOUSE, WELL, FENCE, FIELD, WOODPILE, GROUND }

const SOLID_TYPES := [T.TREE, T.ROCK, T.WATER, T.HOUSE, T.WELL, T.FENCE, T.WOODPILE]
const TYPE_BY_NAME := {
	"grass": T.GRASS, "path": T.PATH, "rock": T.ROCK, "water": T.WATER, "house": T.HOUSE,
	"well": T.WELL, "fence": T.FENCE, "field": T.FIELD, "woodpile": T.WOODPILE, "ground": T.GROUND,
}
const COLORS := {
	T.GRASS: Color("#557a3c"),
	T.TREE: Color("#2e5a2c"),
	T.PATH: Color("#9b7f55"),
	T.ROCK: Color("#7d7d78"),
	T.WATER: Color("#3f6f9a"),
	T.HOUSE: Color("#6b4f36"),
	T.WELL: Color("#8a8a8a"),
	T.FENCE: Color("#7a5a32"),
	T.FIELD: Color("#7d6a3a"),
	T.WOODPILE: Color("#8b5e34"),
	T.GROUND: Color("#6e7b46"),
}

var map_size := Vector2i.ZERO
var tiles := PackedByteArray()
var astar := AStarGrid2D.new()
var houses: Array[Rect2i] = []


func build(spec: Dictionary) -> void:
	map_size = _v2i(spec.get("size", [64, 36]))
	tiles = PackedByteArray()
	tiles.resize(map_size.x * map_size.y)
	tiles.fill(T.GRASS)
	houses.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = int(spec.get("seed", 1))

	# 숲: 노이즈로 나무 군락을 만들고 드문드문 나무·바위를 흩뿌린다.
	var forest: Dictionary = spec.get("forest", {})
	if not forest.is_empty():
		var noise := FastNoiseLite.new()
		noise.seed = rng.randi()
		noise.frequency = float(forest.get("noise_frequency", 0.09))
		var threshold := float(forest.get("threshold", 0.0))
		var sparse := float(forest.get("sparse", 0.05))
		var rock_chance := float(forest.get("rock_chance", 0.015))
		var fr := _rect(forest.get("rect", [0, 0, map_size.x, map_size.y]))
		for y in range(fr.position.y, fr.end.y):
			for x in range(fr.position.x, fr.end.x):
				var c := Vector2i(x, y)
				if noise.get_noise_2d(x, y) > threshold or rng.randf() < sparse:
					_set_tile(c, T.TREE)
				elif rng.randf() < rock_chance:
					_set_tile(c, T.ROCK)

	for g in spec.get("grounds", []):
		_fill_rect(_rect(g["rect"]), T.GROUND)
	for c in spec.get("clearings", []):
		_fill_circle(_v2i(c["center"]), float(c["radius"]), T.GRASS)
	for p in spec.get("ponds", []):
		_fill_circle(_v2i(p["center"]), float(p["radius"]), T.WATER)
	for p in spec.get("paths", []):
		var pts: Array = p["points"]
		var w := int(p.get("width", 1))
		for i in range(pts.size() - 1):
			_carve_line(_v2i(pts[i]), _v2i(pts[i + 1]), w)
	for s in spec.get("structures", []):
		var t: int = TYPE_BY_NAME.get(str(s["type"]), T.GRASS)
		var r := _rect(s["rect"])
		_fill_rect(r, t)
		if t == T.HOUSE:
			houses.append(r)

	var border := int(spec.get("border", 2))
	for y in map_size.y:
		for x in map_size.x:
			if x < border or y < border or x >= map_size.x - border or y >= map_size.y - border:
				_set_tile(Vector2i(x, y), T.TREE)

	_build_astar()
	queue_redraw()


func _build_astar() -> void:
	astar = AStarGrid2D.new()
	astar.region = Rect2i(Vector2i.ZERO, map_size)
	astar.cell_size = Vector2(TILE, TILE)
	astar.offset = Vector2(TILE, TILE) * 0.5
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.update()
	for y in map_size.y:
		for x in map_size.x:
			var c := Vector2i(x, y)
			var t := get_tile(c)
			if t in SOLID_TYPES:
				astar.set_point_solid(c, true)
			elif t == T.PATH:
				astar.set_point_weight_scale(c, 0.6)  # 길을 조금 더 선호


# ── 조회 ──────────────────────────────────────────────

func in_bounds(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < map_size.x and c.y < map_size.y


func get_tile(c: Vector2i) -> int:
	if not in_bounds(c):
		return T.TREE
	return tiles[c.y * map_size.x + c.x]


func is_walkable(c: Vector2i) -> bool:
	return in_bounds(c) and not astar.is_point_solid(c)


func world_to_cell(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / TILE), floori(p.y / TILE))


func cell_to_world(c: Vector2i) -> Vector2:
	return Vector2(c) * TILE + Vector2(TILE, TILE) * 0.5


func pixel_size() -> Vector2:
	return Vector2(map_size) * TILE


func find_path(from_pos: Vector2, to_pos: Vector2) -> PackedVector2Array:
	var a := nearest_walkable(world_to_cell(from_pos))
	var b := nearest_walkable(world_to_cell(to_pos))
	if a.x < 0 or b.x < 0:
		return PackedVector2Array()
	return astar.get_point_path(a, b, true)


## 막힌 칸을 찍었을 때 가장 가까운 걸을 수 있는 칸.
func nearest_walkable(cell: Vector2i, max_r: int = 12) -> Vector2i:
	cell = cell.clamp(Vector2i.ZERO, map_size - Vector2i.ONE)
	if is_walkable(cell):
		return cell
	for r in range(1, max_r + 1):
		var best := Vector2i(-1, -1)
		var best_d := INF
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var c := cell + Vector2i(dx, dy)
				if is_walkable(c):
					var d := Vector2(dx, dy).length()
					if d < best_d:
						best_d = d
						best = c
		if best.x >= 0:
			return best
	return Vector2i(-1, -1)


## 집단 이동 시 목적지를 겹치지 않게 나눠 주기 위한 빈 칸 목록 (가까운 순).
func free_cells_near(center: Vector2i, count: int, blocked: Dictionary) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var start := nearest_walkable(center)
	if start.x < 0:
		return result
	var queue: Array[Vector2i] = [start]
	var seen := {start: true}
	var head := 0
	while head < queue.size() and result.size() < count and head < 600:
		var c := queue[head]
		head += 1
		if not blocked.has(c):
			result.append(c)
		for d in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
			var n: Vector2i = c + d
			if not seen.has(n) and is_walkable(n):
				seen[n] = true
				queue.append(n)
	return result


# ── 생성 도우미 ───────────────────────────────────────

func _set_tile(c: Vector2i, t: int) -> void:
	if in_bounds(c):
		tiles[c.y * map_size.x + c.x] = t


func _fill_rect(r: Rect2i, t: int) -> void:
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			_set_tile(Vector2i(x, y), t)


func _fill_circle(center: Vector2i, radius: float, t: int) -> void:
	var ri := ceili(radius)
	for dy in range(-ri, ri + 1):
		for dx in range(-ri, ri + 1):
			if Vector2(dx, dy).length() <= radius + 0.25:
				_set_tile(center + Vector2i(dx, dy), t)


func _carve_line(a: Vector2i, b: Vector2i, w: int) -> void:
	var steps := maxi(absi(b.x - a.x), absi(b.y - a.y))
	for i in range(steps + 1):
		var t := 0.0 if steps == 0 else float(i) / float(steps)
		var c := Vector2i(roundi(lerpf(a.x, b.x, t)), roundi(lerpf(a.y, b.y, t)))
		for dy in range(-w, w + 1):
			for dx in range(-w, w + 1):
				_set_tile(c + Vector2i(dx, dy), T.PATH)


func _v2i(v) -> Vector2i:
	return Vector2i(int(v[0]), int(v[1]))


func _rect(v) -> Rect2i:
	return Rect2i(int(v[0]), int(v[1]), int(v[2]), int(v[3]))


func _hash01(x: int, y: int) -> float:
	return float(((x * 73856093) ^ (y * 19349663)) & 0xFFFF) / 65535.0


# ── 임시 그래픽 ───────────────────────────────────────

func _draw() -> void:
	var grass: Color = COLORS[T.GRASS]
	var ground: Color = COLORS[T.GROUND]
	for y in map_size.y:
		for x in map_size.x:
			var t := int(tiles[y * map_size.x + x])
			var r := Rect2(x * TILE, y * TILE, TILE, TILE)
			var h := _hash01(x, y)
			match t:
				T.TREE:
					draw_rect(r, grass.darkened(0.18))
					draw_rect(Rect2(r.position + Vector2(13, 18), Vector2(6, 12)), Color("#4a3320"))
					var leaf: Color = COLORS[T.TREE]
					draw_circle(r.position + Vector2(16, 13), 13.0 + h * 3.0, leaf.lightened(h * 0.15))
				T.ROCK:
					draw_rect(r, grass)
					var rock: Color = COLORS[T.ROCK]
					draw_circle(r.get_center() + Vector2(0, 3), 11.0, rock.lightened(h * 0.1))
				T.HOUSE:
					draw_rect(r, ground.darkened(0.15))
				T.WELL:
					draw_rect(r, ground)
					draw_circle(r.get_center(), 12.0, Color("#8a8a8a"))
					draw_circle(r.get_center(), 7.0, Color("#1f2a33"))
				T.WOODPILE:
					draw_rect(r, grass.lerp(ground, 0.5))
					for i in 3:
						draw_rect(Rect2(r.position + Vector2(4, 8 + i * 7), Vector2(24, 6)), Color("#8b5e34").darkened(i * 0.12))
				T.FENCE:
					draw_rect(r, ground)
					draw_rect(Rect2(r.position + Vector2(0, 12), Vector2(TILE, 5)), COLORS[T.FENCE])
					draw_rect(Rect2(r.position + Vector2(2, 6), Vector2(4, 18)), COLORS[T.FENCE])
				T.FIELD:
					draw_rect(r, COLORS[T.FIELD])
					for i in 4:
						draw_line(r.position + Vector2(2, 4 + i * 8), r.position + Vector2(30, 4 + i * 8), Color("#5f7a2c"), 2.0)
				_:
					var base: Color = COLORS.get(t, grass)
					draw_rect(r, base.lightened((h - 0.5) * 0.08))
	# 집은 칸 단위가 아니라 건물 하나로 그린다.
	for hr in houses:
		var r := Rect2(Vector2(hr.position) * TILE, Vector2(hr.size) * TILE).grow(-2)
		draw_rect(r, COLORS[T.HOUSE])
		draw_rect(Rect2(r.position, Vector2(r.size.x, r.size.y * 0.55)), Color("#8c3b2b"))
		draw_rect(Rect2(r.position + Vector2(r.size.x * 0.5 - 8, r.size.y - 22), Vector2(16, 22)), Color("#3a2a1a"))
		draw_rect(r, Color(0, 0, 0, 0.5), false, 2.0)
