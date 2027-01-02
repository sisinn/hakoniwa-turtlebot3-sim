extends Node3D
## Sets the step of the simulation time and the messages to exchange, and prints
## where the robot is, for "demo.py check".
##
## Hakoniwa pauses the scene while it waits for the time. In main.tscn, only the
## robot obeys: the camera and this script go on.

const INTERVAL := 0.5  # s
const TIME := "../config/time.json"
const ENDPOINT := "../config/pdu/godot_endpoint.json"

var _last_position := Vector3.INF
var _elapsed := 0.0

@onready var _robot: Node3D = $TurtleBot3/RosToGodot
@onready var _simulation: HakoniwaSimNode = $TurtleBot3/HakoniwaSimNode


func _ready() -> void:
	# The node registers itself only after this
	var folder := ProjectSettings.globalize_path("res://")
	_simulation.shm_endpoint_config_path = folder.path_join(ENDPOINT).simplify_path()
	var path := folder.path_join(TIME).simplify_path()
	var config = JSON.parse_string(FileAccess.get_file_as_string(path))
	if config == null:
		push_error("cannot read " + path)
		return
	_simulation.auto_sync_delta_time_with_physics = false
	_simulation.delta_time_usec = int(config["step_ms"]) * 1000
	# Each tick makes one step if it is time. With twice as many as needed in real
	# time, it can catch up. Nothing here moves by the physics of Godot.
	Engine.physics_ticks_per_second = ceili(2000.0 / config["step_ms"])
	Engine.max_physics_steps_per_frame = maxi(8, ceili(Engine.physics_ticks_per_second / 30.0))


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed < INTERVAL:
		return
	_elapsed = 0.0
	if _robot.position.distance_to(_last_position) > 0.0001:
		_last_position = _robot.position
		print("TB3_GODOT_POSE position=", _last_position)
