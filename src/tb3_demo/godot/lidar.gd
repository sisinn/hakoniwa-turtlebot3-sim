extends Node3D
## The LiDAR, as config/lidar.json describes it: measures the distances to the
## obstacles of world.gd, and sends them.
##
## It measures from where MuJoCo last said that the robot is, in odom, and gives
## the scan the time of that message. So whoever looks up the pose of the robot at
## the time of the scan gets exactly the pose that the scan was made from. When
## the robot brakes hard, it tilts forward, and the LiDAR sees the ground.

const World := preload("res://world.gd")
const CONFIG := "../config/lidar.json"
const ROBOT := "TB3"
const ODOMETRY := "odom"

@export var simulation: HakoniwaSimNode
## Of the sensor, from base_footprint, the body of which odom gives the pose
@export var mount := Vector3(-0.032, 0, 0.182)

var _odometry = null
var _scan = null
var _next_usec := 0

# From the configuration, in m and radian
var _period_usec: int
var _frame: String
var _range_min: float
var _range_max: float
var _angle_min: float
var _angle_step: float
var _count: int
var _noise: Array[Dictionary] = []


func _ready() -> void:
	var path := ProjectSettings.globalize_path("res://").path_join(CONFIG).simplify_path()
	var config = JSON.parse_string(FileAccess.get_file_as_string(path))
	if config == null:
		push_error("cannot read " + path)
		return
	_configure(config)
	simulation.simulation_ready.connect(_on_simulation_ready.bind(config["pdu_config"]["pdu_name"]))
	simulation.simulation_step.connect(_on_simulation_step)


func _configure(config: Dictionary) -> void:
	var spec: Dictionary = config["spec"]
	var angles: Dictionary = spec["AngleRange"]
	_period_usec = roundi(1e6 / config["pdu_config"]["update_rate_hz"])
	_frame = spec["frame_id"]
	_range_min = spec["DetectionDistance"]["Min"] / 1000.0
	_range_max = spec["DetectionDistance"]["Max"] / 1000.0
	_angle_min = deg_to_rad(angles["Min"])
	_angle_step = deg_to_rad(angles["Resolution"])
	_count = ceili((angles["Max"] - angles["Min"]) / angles["Resolution"])
	for rule: Dictionary in spec.get("DistanceAccuracy", []):
		var fixed: Dictionary = rule.get("DistanceIndependentAccuracy", {})
		var share: Dictionary = rule.get("DistanceDependentAccuracy", {})
		_noise.append({
			"min": rule["Range"]["Min"] / 1000.0,
			"max": rule["Range"]["Max"] / 1000.0,
			"fixed": fixed.get("StdDev", 0.0),  # m
			"share": share.get("Percentage", 0.0) / 100.0,  # Of the distance
		})


func _on_simulation_ready(scan_name: String) -> void:
	var endpoint = simulation.get_endpoint()
	for pdu in [ODOMETRY, scan_name]:
		if endpoint.create_pdu_lchannel(ROBOT, pdu) != 0:
			push_error(endpoint.get_last_error_text())
			return
	_odometry = simulation.get_typed_endpoint(ROBOT, ODOMETRY)
	_scan = simulation.get_typed_endpoint(ROBOT, scan_name)


func _on_simulation_step(simtime_usec: int, _world_time_usec: int) -> void:
	if _odometry == null or _scan == null or simtime_usec < _next_usec:
		return
	var odometry: Dictionary = _odometry.recv_dict()
	if odometry.is_empty():
		return
	_next_usec += _period_usec
	var p: Dictionary = odometry["pose"]["pose"]["position"]
	var q: Dictionary = odometry["pose"]["pose"]["orientation"]
	var turn := Quaternion(q["x"], q["y"], q["z"], q["w"]).normalized()
	var ranges := _measure(Transform3D(turn, Vector3(p["x"], p["y"], p["z"])).translated_local(mount))
	var intensities := PackedFloat32Array()
	intensities.resize(_count)
	var period := _period_usec / 1e6
	var result: int = _scan.send_dict({
		"header": {"stamp": odometry["header"]["stamp"], "frame_id": _frame},
		"angle_min": _angle_min,
		"angle_max": _angle_min + (_count - 1) * _angle_step,
		"angle_increment": _angle_step,
		"time_increment": 0.0,  # All at the same time, unlike the real one
		"scan_time": period,
		"range_min": _range_min,
		"range_max": _range_max,
		"ranges": ranges,
		"intensities": intensities,
	})
	if result != 0:
		push_error("cannot send the scan: " + simulation.get_endpoint().get_last_error_text())


## Returns the distances, and range_max where there is nothing. The sensor is in
## the axes of ROS.
func _measure(sensor: Transform3D) -> PackedFloat32Array:
	var space := get_world_3d().direct_space_state
	var origin := World.to_godot(sensor.origin)
	var ray := PhysicsRayQueryParameters3D.new()
	ray.from = origin
	var ranges := PackedFloat32Array()
	for i in _count:
		var angle := _angle_min + i * _angle_step
		var direction := World.to_godot(sensor.basis * Vector3(cos(angle), sin(angle), 0))
		ray.to = origin + direction * _range_max
		var hit := space.intersect_ray(ray)
		var distance := _range_max
		if not hit.is_empty() and origin.distance_to(hit["position"]) >= _range_min:
			distance = minf(_with_noise(origin.distance_to(hit["position"])), _range_max)
		ranges.append(distance)
	return ranges


func _with_noise(distance: float) -> float:
	for rule in _noise:
		if distance >= rule["min"] and distance <= rule["max"]:
			return distance + randfn(0.0, rule["fixed"] + rule["share"] * distance)
	return distance
