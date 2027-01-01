extends Camera3D
## Follows the robot from behind.

@export var robot: Node3D
@export var distance := 1.2  # m, behind the robot
@export var height := 0.75  # m, above the robot
@export var ahead := 0.6  # m, the camera looks at this point before the robot
@export var turn_time := 0.6  # s, a larger value turns the camera more slowly

var _heading := Vector3.FORWARD


func _process(delta: float) -> void:
	# The x axis of ROS, which is forward
	var heading := robot.global_basis.x.slide(Vector3.UP).normalized()
	var angle := _heading.signed_angle_to(heading, Vector3.UP)
	_heading = _heading.rotated(Vector3.UP, angle * (1.0 - exp(-delta / turn_time)))
	var target := robot.global_position
	global_position = target - _heading * distance + Vector3.UP * height
	look_at(target + _heading * ahead)
