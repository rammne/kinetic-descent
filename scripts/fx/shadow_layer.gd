class_name ShadowLayer
extends Node2D
## Hard offset shadows for everything standing on the floor, drawn as one batch.

const SHADOW_COLOR: Color = Color(0.0, 0.0, 0.0, 0.42)
const BODY_OFFSET: Vector2 = Vector2(6.0, 9.0)
const COVER_OFFSET: Vector2 = Vector2(13.0, 19.0)
const BODY_PATHS: Array[NodePath] = [^"BodyPolygon", ^"Visual/Body", ^"Visual", ^"VisualRoot/BasePolygon", ^"VisualRoot/OuterDiamond"]

const CACHE_LIMIT: int = 256

var _points: PackedVector2Array = PackedVector2Array()
var _indices: PackedInt32Array = PackedInt32Array()
# Instance id -> body polygon, so the node lookup happens once per body instead of every frame.
var _bodies: Dictionary[int, Polygon2D] = {}


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	_points.clear()
	_indices.clear()
	if _bodies.size() > CACHE_LIMIT:
		_bodies.clear()
	for group: StringName in [Player.GROUP_NAME, EnemyBase.GROUP_NAME]:
		for node: Node in get_tree().get_nodes_in_group(group):
			_add_body(node, BODY_OFFSET)
	for node: Node in get_tree().get_nodes_in_group(DestructibleCover.GROUP_NAME):
		_add_body(node, COVER_OFFSET)
	if _points.is_empty():
		return
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _indices, _points, PackedColorArray([SHADOW_COLOR]))


func _add_body(node: Node, offset: Vector2) -> void:
	if node.is_queued_for_deletion() or not (node as CanvasItem).visible:
		return
	var id: int = node.get_instance_id()
	if not _bodies.has(id):
		_bodies[id] = _find_body(node)
	var body: Polygon2D = _bodies[id]
	if body == null:
		return
	var xform: Transform2D = body.global_transform
	xform.origin += offset
	var center: int = _points.size()
	_points.append(xform.origin)
	_points.append_array(xform * body.polygon)
	var last: int = _points.size() - 1
	var previous: int = last
	for i: int in range(center + 1, last + 1):
		_indices.append(center)
		_indices.append(previous)
		_indices.append(i)
		previous = i


func _find_body(node: Node) -> Polygon2D:
	for path: NodePath in BODY_PATHS:
		var body := node.get_node_or_null(path) as Polygon2D
		if body != null:
			return body
	return null
