class_name TheatreNav
extends RefCounted
## Маршрутная сеть театра на AStar3D. Никакой телепортации: все перемещения —
## последовательное прохождение точек с плавным сглаживанием поворотов.

var astar := AStar3D.new()
var names: Array = []
var _ids: Dictionary = {}
var _pos: Dictionary = {}


func add(point_name: String, pos: Vector3) -> void:
	if _ids.has(point_name):
		return
	var id := astar.get_available_point_id()
	astar.add_point(id, pos)
	_ids[point_name] = id
	_pos[point_name] = pos
	names.append(point_name)


func link(a: String, b: String) -> void:
	if not _ids.has(a) or not _ids.has(b):
		push_warning("TheatreNav: нет точки %s или %s" % [a, b])
		return
	var ia: int = _ids[a]
	var ib: int = _ids[b]
	if not astar.are_points_connected(ia, ib):
		astar.connect_points(ia, ib, true)


func chain(a: String, b: String) -> void:
	link(a, b)


func id_of(point_name: String) -> int:
	return int(_ids.get(point_name, -1))


func has(point_name: String) -> bool:
	return _ids.has(point_name)


func pos_of(point_name: String) -> Vector3:
	return _pos.get(point_name, Vector3.ZERO)


func path(from: String, to: String) -> PackedVector3Array:
	var out := PackedVector3Array()
	if not _ids.has(from) or not _ids.has(to):
		return out
	if from == to:
		out.append(pos_of(to))
		return out
	out = astar.get_point_path(id_of(from), id_of(to))
	if out.size() > 1:
		out.remove_at(0)
	return out


func nearest_name(world_pos: Vector3) -> String:
	var best := ""
	var best_d := INF
	for point_name in names:
		var d: float = (pos_of(point_name) as Vector3).distance_squared_to(world_pos)
		if d < best_d:
			best_d = d
			best = point_name
	return best


func neighbors(point_name: String) -> Array:
	var out: Array = []
	if not _ids.has(point_name):
		return out
	for other in names:
		if other == point_name:
			continue
		if astar.are_points_connected(id_of(point_name), id_of(other)):
			out.append(other)
	return out


func random_neighbor(point_name: String, rng: RandomNumberGenerator) -> String:
	var list := neighbors(point_name)
	if list.is_empty():
		return point_name
	return list[rng.randi_range(0, list.size() - 1)]
