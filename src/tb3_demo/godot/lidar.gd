extends Node3D
## The LiDAR, as config/lidar.json describes it: measures the distances to the
## obstacles of world.gd, and sends them in the form that the driver of the LDS-03
## gives them (https://github.com/ROBOTIS-GIT/coin_d4_driver).
##
## It turns clockwise like the real one, and needs the whole period for one round.
## Each ray starts from where the robot is at the time of that ray, so a scan is
## distorted when the robot moves. The times and the poses come from odom, with the
## time of MuJoCo, and are interpolated between two messages. The steps of Hakoniwa
## only decide when this is calculated. When the robot brakes hard, it tilts
## forward, and the LiDAR sees the ground.
##
## Like the driver, _send reverses the order, to have the angles counterclockwise.
## But time_increment stays positive, which is the wrong sign for ROS: range i was
## measured at about end of the round - (i + 1) * time_increment. The stamp is the
## time when the driver would have sent the scan.

const World := preload("res://world.gd")
const CONFIG := "../config/lidar.json"
const ROBOT := "TB3"
const ODOMETRY := "odom"

@export var simulation: HakoniwaSimNode
## Of the sensor, from base_footprint, the body of which odom gives the pose
@export var mount := Vector3(-0.032, 0, 0.182)

var _odometry = null
var _scan = null

# The last message of odom
var _time := -1  # ns
var _pose: Transform3D

# The round that is being measured
var _start := 0  # ns
var _measured := 0  # Number of rays
var _ranges := PackedFloat32Array()  # In the order of the time, NAN for nothing

# The round that is waiting for its stamp
var _finished := PackedFloat32Array()
var _stamp := 0  # ns

# From the configuration, in m, radian and ns
var _period: int
var _count: int  # Rays per round
var _frame: String
var _range_min: float
var _range_max: float
var _transfer_time: float
var _driver_time: float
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
	_period = roundi(1e9 / config["pdu_config"]["update_rate_hz"])
	_count = int(spec["RaysPerRound"])
	_frame = spec["frame_id"]
	_range_min = spec["DetectionDistance"]["Min"] / 1000.0
	_range_max = spec["DetectionDistance"]["Max"] / 1000.0
	var delay: Dictionary = spec["StampDelay"]
	_transfer_time = delay["Transfer"] * 1e6
	_driver_time = delay["Driver"] * 1e6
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


func _on_simulation_step(_simtime_usec: int, _world_time_usec: int) -> void:
	if _odometry == null or _scan == null:
		return
	var odometry: Dictionary = _odometry.recv_dict()
	if odometry.is_empty():
		return
	var stamp: Dictionary = odometry["header"]["stamp"]
	var time: int = int(stamp["sec"]) * 1_000_000_000 + int(stamp["nanosec"])
	if time <= _time:
		return
	var p: Dictionary = odometry["pose"]["pose"]["position"]
	var q: Dictionary = odometry["pose"]["pose"]["orientation"]
	var turn := Quaternion(q["x"], q["y"], q["z"], q["w"]).normalized()
	var pose := Transform3D(turn, Vector3(p["x"], p["y"], p["z"]))
	if _time < 0:
		_start = time
	else:
		_measure_until(time, pose)
	_time = time
	_pose = pose
	if not _finished.is_empty() and time >= _stamp:
		_send()
		_finished.clear()


## Measures the rays from the last message of odom to this one.
func _measure_until(time: int, pose: Transform3D) -> void:
	while true:
		@warning_ignore("integer_division")
		var ray_time := _start + _measured * _period / _count
		if ray_time > time:
			return
		var weight := float(ray_time - _time) / (time - _time)
		var sensor := _pose.interpolate_with(pose, weight).translated_local(mount)
		_ranges.append(_measure(sensor, -TAU * _measured / _count))
		_measured += 1
		if _measured == _count:
			_measured = 0
			_start += _period
			_finished = _ranges.duplicate()
			_ranges.clear()
			# The driver notices the end by the first ray of the next round. That
			# arrives after the last packet of this one.
			_stamp = _start + roundi(_transfer_time + randf() * _driver_time)


## Returns the distance, to the mm, or NAN where there is nothing. The sensor is in
## the axes of ROS.
func _measure(sensor: Transform3D, angle: float) -> float:
	var origin := World.to_godot(sensor.origin)
	var direction := World.to_godot(sensor.basis * Vector3(cos(angle), sin(angle), 0))
	var ray := PhysicsRayQueryParameters3D.create(origin, origin + direction * _range_max)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty():
		return NAN
	var distance := origin.distance_to(hit["position"])
	return NAN if distance < _range_min else snappedf(_with_noise(distance), 0.001)


## Sends the finished round, like parse_lidar_serial_data() of the driver. That
## leaves out the first ray, the one to the front, and calls the next angle 0. So
## the angles are one step less than they should be.
func _send() -> void:
	var ranges := _finished.slice(1)
	ranges.reverse()
	var intensities := PackedFloat32Array()
	intensities.resize(ranges.size())
	@warning_ignore("integer_division")
	var stamp := {"sec": _stamp / 1_000_000_000, "nanosec": _stamp % 1_000_000_000}
	var period := _period / 1e9
	var result: int = _scan.send_dict({
		"header": {"stamp": stamp, "frame_id": _frame},
		"angle_min": 0.0,
		"angle_max": TAU,
		"angle_increment": TAU / _count,
		"time_increment": period / (_count - 1),
		"scan_time": period,
		"range_min": 0.1,  # These two are fixed in the driver
		"range_max": 100.0,
		"ranges": ranges,
		"intensities": intensities,
	})
	if result != 0:
		push_error("cannot send the scan: " + simulation.get_endpoint().get_last_error_text())


func _with_noise(distance: float) -> float:
	for rule in _noise:
		if distance >= rule["min"] and distance <= rule["max"]:
			return distance + randfn(0.0, rule["fixed"] + rule["share"] * distance)
	return distance
