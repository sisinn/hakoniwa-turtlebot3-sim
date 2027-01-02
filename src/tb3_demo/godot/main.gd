extends Node3D
## Sets the step of the simulation time and the messages to exchange, keeps the
## simulation from running faster than the speed in time.json, and prints where
## the robot is, for "demo.py check".
##
## Hakoniwa pauses the scene while it waits for the time. In main.tscn, only the
## robot obeys: the camera and this script go on.

const INTERVAL := 0.5  # s
const TIME := "../config/time.json"
const MAX_LATE := 0.1  # s, that the simulation may catch up
const ENDPOINT := "../config/pdu/godot_endpoint.json"

var _last_position := Vector3.INF
var _elapsed := 0.0
var _next_step := 0.0  # s, the real time of the next step
var _step_time := 0.0  # s, the real time that one step takes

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
	_simulation.simulation_step.connect(_on_simulation_step)
	_simulation.auto_sync_delta_time_with_physics = false
	_simulation.delta_time_usec = int(config["step_ms"]) * 1000
	_step_time = config["step_ms"] / 1000.0 / config.get("speed", 1.0)
	# Each tick makes one step if it is time. With twice as many as needed in real
	# time, it can catch up, and _physics_process slows it down. Nothing here moves
	# by the physics of Godot.
	Engine.physics_ticks_per_second = ceili(2000.0 / config["step_ms"])
	Engine.max_physics_steps_per_frame = maxi(8, ceili(Engine.physics_ticks_per_second / 30.0))


func _on_simulation_step(_simtime_usec: int, _world_time_usec: int) -> void:
	var now := Time.get_ticks_usec() / 1e6
	_next_step = maxf(_next_step, now - MAX_LATE) + _step_time
	_simulation.set_physics_process(now >= _next_step)


func _physics_process(_delta: float) -> void:
	if Time.get_ticks_usec() / 1e6 >= _next_step:
		_simulation.set_physics_process(true)


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed < INTERVAL:
		return
	_elapsed = 0.0
	if _robot.position.distance_to(_last_position) > 0.0001:
		_last_position = _robot.position
		print("TB3_GODOT_POSE position=", _last_position)
