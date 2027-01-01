extends Node3D
## Prints where the robot is, for "demo.py check".

var _last_position := Vector3.INF
var _elapsed := 0.0

@onready var _robot: Node3D = $TurtleBot3/RosToGodot


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed < 0.5:
		return
	_elapsed = 0.0
	if _robot.position.distance_to(_last_position) > 0.0001:
		_last_position = _robot.position
		print("TB3_GODOT_POSE position=", _last_position)
