extends MultiMeshInstance3D
## Draws the points that the LiDAR measured, where they are in the world. The
## points are not hidden by the obstacles that they lie on.

const World := preload("res://world.gd")
const ROBOT := "TB3"
const SCAN := "laser_scan"
const POSE := "base_scan_pos"  # Of the sensor. Sent together with every scan

@export var simulation: HakoniwaSimNode
@export var point_size := 0.02  # m

## For "demo.py check"
var sensor := Vector3.ZERO
var points := PackedVector3Array()

var _scan = null
var _pose = null


func _ready() -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(1.0, 0.1, 0.6)
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.no_depth_test = true
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = BoxMesh.new()
	multimesh.mesh.size = Vector3.ONE * point_size
	multimesh.mesh.material = material
	# The points move, and Godot would keep the first bounds
	custom_aabb = AABB(Vector3(-20, -1, -20), Vector3(40, 4, 40))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	simulation.simulation_ready.connect(_on_simulation_ready)
	simulation.simulation_step.connect(_on_simulation_step)


func _on_simulation_ready() -> void:
	var endpoint = simulation.get_endpoint()
	for pdu in [SCAN, POSE]:
		if endpoint.create_pdu_lchannel(ROBOT, pdu) != 0:
			push_error(endpoint.get_last_error_text())
			return
	_scan = simulation.get_typed_endpoint(ROBOT, SCAN)
	_pose = simulation.get_typed_endpoint(ROBOT, POSE)


func _on_simulation_step(_simtime_usec: int, _world_time_usec: int) -> void:
	if _scan == null or _pose == null:
		return
	var scan: Dictionary = _scan.recv_dict()
	var pose: Dictionary = _pose.recv_dict()
	if scan.is_empty() or pose.is_empty():
		return
	var p: Dictionary = pose["linear"]
	var yaw: float = pose["angular"]["z"]
	var origin := Vector3(p["x"], p["y"], p["z"])
	sensor = World.to_godot(origin)
	points.clear()
	var ranges: PackedFloat32Array = scan["ranges"]
	for i in ranges.size():
		var distance := ranges[i]
		# The simulator gives range_max where there is nothing
		if distance < scan["range_min"] or distance >= scan["range_max"]:
			continue
		var angle: float = yaw + scan["angle_min"] + i * scan["angle_increment"]
		points.append(World.to_godot(origin + distance * Vector3(cos(angle), sin(angle), 0)))
	if multimesh.instance_count < ranges.size():
		multimesh.instance_count = ranges.size()
	multimesh.visible_instance_count = points.size()
	for i in points.size():
		multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, points[i]))
