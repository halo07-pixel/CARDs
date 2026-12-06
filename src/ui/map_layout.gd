class_name MapLayout
extends RefCounted
## Tính vị trí các nút bản đồ trong một vùng chữ nhật (thuần, không node). Tầng 0 ở đáy, boss ở đỉnh;
## các cột chia đều theo chiều ngang. Mọi vị trí là TÂM của nút, nằm trong `area`.

const MARGIN_X := 90.0  ## chừa mép trái/phải
const MARGIN_Y := 50.0  ## chừa mép trên/dưới


## Tâm của `node` trong `area` (toạ độ cùng hệ với area).
static func center_of(node: MapNode, map: RunMap, area: Rect2) -> Vector2:
	var usable_x := maxf(area.size.x - MARGIN_X * 2.0, 0.0)
	var usable_y := maxf(area.size.y - MARGIN_Y * 2.0, 0.0)
	var x_step := usable_x / float(maxi(map.columns - 1, 1))
	var y_step := usable_y / float(maxi(map.floors, 1))
	return Vector2(
		area.position.x + MARGIN_X + x_step * node.column,
		area.end.y - MARGIN_Y - y_step * node.floor_index)


## Mọi cạnh (từ tâm, tới tâm) kèm id hai đầu: [{"from": id, "to": id, "a": Vector2, "b": Vector2}].
static func edges(map: RunMap, area: Rect2) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for floor_index in map.floors:
		for node in map.nodes_on_floor(floor_index):
			for next in map.next_nodes(node.id):
				result.append({
					"from": node.id, "to": next.id,
					"a": center_of(node, map, area), "b": center_of(next, map, area),
				})
	return result
