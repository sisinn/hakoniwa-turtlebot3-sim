extends Node3D
## Prints where the robot is and what the LiDAR sees, for "demo.py check".

const INTERVAL := 0.5  # s

var _last_position := Vector3.INF
var _elapsed := 0.0

@onready var _robot: Node3D = $TurtleBot3/RosToGodot
@onready var _lidar = $Lidar


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed < INTERVAL:
		return
	_elapsed = 0.0
	if _robot.position.distance_to(_last_position) > 0.0001:
		_last_position = _robot.position
		print("TB3_GODOT_POSE position=", _last_position)
	if not _lidar.points.is_empty():
		var points := []
		for p: Vector3 in _lidar.points:
			points.append([snappedf(p.x, 0.0001), snappedf(p.z, 0.0001)])
		print("TB3_GODOT_SCAN ", JSON.stringify(
				{"sensor": [_lidar.sensor.x, _lidar.sensor.y, _lidar.sensor.z], "points": points}))
