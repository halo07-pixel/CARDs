class_name MapView
extends Control
## Vẽ bản đồ lượt chạy: cạnh nối + một nút bấm cho mỗi phòng. Chỉ hiển thị: bấm nút đi được thì báo `node_chosen(id)`,
## luật đi đường do RunController quyết định.

signal node_chosen(node_id: int)

const VIEW_SIZE := Vector2(1920, 970)
const NODE_SIZE := 46.0
const BOSS_NODE_SIZE := 78.0
const NODE_FONT_SIZE := 24
const EDGE_COLOR := Color("4a5068")
const EDGE_WIDTH := 3.0
const PATH_EDGE_COLOR := Color("ffd27a")
const REACHABLE_EDGE_COLOR := Color("cfd6ea")
const PATH_EDGE_WIDTH := 6.0
const UNREACHABLE_ALPHA := 0.45
const VISITED_COLOR := Color("2b2f40")
const REACHABLE_BORDER := Color("ffffff")
const REACHABLE_BORDER_WIDTH := 5
const KIND_COLORS := {
	RoomType.Kind.MONSTER: Color("8d6e6e"),
	RoomType.Kind.ELITE: Color("e53935"),
	RoomType.Kind.CAMPFIRE: Color("fb8c00"),
	RoomType.Kind.SHOP: Color("fdd835"),
	RoomType.Kind.EVENT: Color("1e88e5"),
	RoomType.Kind.TREASURE: Color("43a047"),
	RoomType.Kind.BOSS: Color("8e24aa"),
}

var buttons: Dictionary = {}  ## id nút -> Button
var _edges: Array[Dictionary] = []
var _path: Array[int] = []
var _reachable: Array[int] = []


func _init() -> void:
	custom_minimum_size = VIEW_SIZE
	size = VIEW_SIZE


## Dựng lại toàn bộ: `reachable` = các nút đi được lúc này, `path` = các nút đã đi (theo thứ tự).
func show_map(map: RunMap, reachable: Array[int], path: Array[int]) -> void:
	_clear()
	_path = path.duplicate()
	_reachable = reachable.duplicate()
	var area := Rect2(Vector2.ZERO, size)
	_edges = MapLayout.edges(map, area)
	for floor_index in range(map.floors + 1):
		for node in map.nodes_on_floor(floor_index):
			_add_button(node, MapLayout.center_of(node, map, area))
	queue_redraw()


func _clear() -> void:
	for button: Button in buttons.values():
		remove_child(button)
		button.free()
	buttons.clear()


func _add_button(node: MapNode, center: Vector2) -> void:
	var side := BOSS_NODE_SIZE if node.kind == RoomType.Kind.BOSS else NODE_SIZE
	var button := Button.new()
	button.text = RoomType.symbol_of(node.kind)
	button.tooltip_text = RoomType.name_of(node.kind)
	button.custom_minimum_size = Vector2(side, side)
	button.size = Vector2(side, side)
	button.position = center - Vector2(side, side) / 2.0
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", NODE_FONT_SIZE)
	_style(button, node)
	button.pressed.connect(node_chosen.emit.bind(node.id))
	add_child(button)
	buttons[node.id] = button


func _style(button: Button, node: MapNode) -> void:
	var visited := _path.has(node.id)
	var reachable := _reachable.has(node.id)
	var fill: Color = VISITED_COLOR if visited else KIND_COLORS[node.kind]
	if not visited and not reachable:
		fill.a = UNREACHABLE_ALPHA
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.set_corner_radius_all(int(button.size.x / 2.0))
	if reachable:
		box.border_color = REACHABLE_BORDER
		box.set_border_width_all(REACHABLE_BORDER_WIDTH)
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		button.add_theme_stylebox_override(state, box)
	button.disabled = not reachable
	if not reachable:
		button.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.6 if visited else UNREACHABLE_ALPHA))


func _draw() -> void:
	for edge in _edges:
		var on_path: bool = _path.has(edge["from"]) and _path.has(edge["to"])
		var from_current: bool = not _path.is_empty() and edge["from"] == _path.back() and _reachable.has(edge["to"])
		var color := EDGE_COLOR
		var width := EDGE_WIDTH
		if on_path:
			color = PATH_EDGE_COLOR
			width = PATH_EDGE_WIDTH
		elif from_current:
			color = REACHABLE_EDGE_COLOR
		draw_line(edge["a"], edge["b"], color, width, true)
