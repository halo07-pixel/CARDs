extends "res://tests/test_case.gd"
## MapLayout: vị trí nút bản đồ trong một vùng (thuần).

const AREA := Rect2(0, 0, 1920, 970)


func _map(seed_value: int = 3) -> RunMap:
	return MapGenerator.generate(seed_value)


func test_every_node_center_lies_inside_the_area() -> void:
	var map := _map()
	for floor_index in map.floors + 1:
		for node in map.nodes_on_floor(floor_index):
			assert_true(AREA.has_point(MapLayout.center_of(node, map, AREA)), "nút %d" % node.id)


func test_floors_rise_upwards_with_the_boss_on_top() -> void:
	var map := _map()
	var first := MapLayout.center_of(map.nodes_on_floor(0)[0], map, AREA)
	var boss := MapLayout.center_of(map.get_node_by_id(map.boss_id()), map, AREA)
	assert_true(boss.y < first.y, "boss ở trên, tầng 0 ở dưới")
	for floor_index in range(1, map.floors + 1):
		var below := MapLayout.center_of(map.nodes_on_floor(floor_index - 1)[0], map, AREA)
		var above := MapLayout.center_of(map.nodes_on_floor(floor_index)[0], map, AREA)
		assert_true(above.y < below.y, "tầng %d cao hơn tầng trước" % floor_index)


func test_same_floor_shares_y_and_columns_go_left_to_right() -> void:
	var map := _map()
	for floor_index in map.floors + 1:
		var nodes := map.nodes_on_floor(floor_index)
		for i in nodes.size():
			var a := MapLayout.center_of(nodes[i], map, AREA)
			assert_almost_eq(a.y, MapLayout.center_of(nodes[0], map, AREA).y)
			if i > 0:
				assert_true(nodes[i].column > nodes[i - 1].column)
				assert_true(a.x > MapLayout.center_of(nodes[i - 1], map, AREA).x)


func test_edges_match_the_map_and_end_on_node_centers() -> void:
	var map := _map()
	var expected := 0
	for floor_index in map.floors:
		for node in map.nodes_on_floor(floor_index):
			expected += map.next_nodes(node.id).size()
	var edges := MapLayout.edges(map, AREA)
	assert_eq(edges.size(), expected)
	for edge in edges:
		assert_eq(edge["a"], MapLayout.center_of(map.get_node_by_id(edge["from"]), map, AREA))
		assert_eq(edge["b"], MapLayout.center_of(map.get_node_by_id(edge["to"]), map, AREA))
		assert_true(map.next_nodes(edge["from"]).any(func(n: MapNode) -> bool: return n.id == edge["to"]))


func test_layout_scales_with_the_area_and_is_deterministic() -> void:
	var map := _map()
	var node := map.nodes_on_floor(4)[0]
	assert_eq(MapLayout.center_of(node, map, AREA), MapLayout.center_of(node, map, AREA))
	var small := Rect2(0, 0, 960, 485)
	assert_true(small.has_point(MapLayout.center_of(node, map, small)))
	assert_ne(MapLayout.center_of(node, map, small), MapLayout.center_of(node, map, AREA))
