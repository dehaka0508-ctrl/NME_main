extends Node
## 게임 데이터(JSON) 로더.
## 대사·캐릭터·이벤트·맵은 코드에 하드코딩하지 않고 data/ 폴더의 JSON에서 읽는다.

var characters: Dictionary = {}
var stat_groups: Array = []
var stat_labels: Dictionary = {}
var dialogues: Dictionary = {}
var speakers: Dictionary = {}
var scenario: Dictionary = {}
var maps: Dictionary = {}


func _ready() -> void:
	reload()


func reload() -> void:
	var c := load_json("res://data/characters.json")
	characters = c.get("characters", {})
	stat_groups = c.get("stat_groups", [])
	stat_labels = c.get("stat_labels", {})

	var d := load_json("res://data/dialogue.json")
	dialogues = d.get("dialogues", {})
	speakers = d.get("speakers", {})

	scenario = load_json("res://data/scenario_opening.json")
	var map_name: String = scenario.get("map", "opening")
	maps[map_name] = load_json("res://data/maps/%s.json" % map_name)


func load_json(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("데이터 파일을 열 수 없음: %s" % path)
		return {}
	var parsed = JSON.parse_string(f.get_as_text())
	if not parsed is Dictionary:
		push_error("JSON 형식 오류: %s" % path)
		return {}
	return parsed


## 화자 id → 이름·색. 분대원은 characters.json, 그 외는 dialogue.json의 speakers.
func speaker_info(id: String) -> Dictionary:
	if characters.has(id):
		var ch: Dictionary = characters[id]
		return {"name": ch.get("short_name", id), "color": Color(str(ch.get("color", "#ffffff")))}
	if speakers.has(id):
		var sp: Dictionary = speakers[id]
		return {"name": sp.get("name", id), "color": Color(str(sp.get("color", "#ffffff")))}
	return {"name": id, "color": Color.WHITE}
