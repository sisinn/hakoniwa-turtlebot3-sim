extends Node
## Simulates the robot with MuJoCo, inside of Godot (native/), and shows it.
##
## Each step of Hakoniwa takes the newest command, simulates the same time in the
## steps of MuJoCo, and sends the newest message of every sensor. The sensors of
## Godot get the pose at every step of MuJoCo through moved, without Hakoniwa.

## The times (ns) and the poses of the body of odom, in the axes of ROS
signal moved(times: PackedInt64Array, poses: Array[Transform3D])

const World := preload("res://world.gd")
const MANIFEST := "../config/burger.json"
const ROBOT := "TB3"
const COMMAND := "hako_cmd_game"
const BASE := "base_link"
const WHEELS: Array[String] = ["wheel_left_link", "wheel_right_link"]

@export var simulation: HakoniwaSimNode
## Has the parts of the robot below Visuals, in the axes of ROS
@export var model: Node3D

var _mujoco := Tb3Mujoco.new()
var _endpoint = null


func _ready() -> void:
	var path := ProjectSettings.globalize_path("res://").path_join(MANIFEST).simplify_path()
	var error := _mujoco.load(path)
	if not error.is_empty():
		push_error("cannot simulate the robot: " + error)
		get_tree().quit(1)  # The launcher then ends the others
		return
	_show()
	simulation.simulation_ready.connect(_on_simulation_ready)
	simulation.simulation_step.connect(_on_simulation_step)


func _on_simulation_ready() -> void:
	var endpoint = simulation.get_endpoint()
	for pdu in [COMMAND] + Array(_mujoco.get_pdu_names()):
		if endpoint.create_pdu_lchannel(ROBOT, pdu) != 0:
			push_error(endpoint.get_last_error_text())
			return
	_endpoint = endpoint


func _on_simulation_step(simtime_usec: int, _world_time_usec: int) -> void:
	if _endpoint == null:
		return
	var record: Dictionary = _endpoint.recv_raw(ROBOT, COMMAND)
	if not record.is_empty():
		_mujoco.command(record["payload"])
	_mujoco.step_until(simtime_usec)
	var messages := _mujoco.take_messages()
	for pdu in messages:
		if _endpoint.send_raw(ROBOT, pdu, messages[pdu]) != 0:
			push_error("cannot send %s: %s" % [pdu, _endpoint.get_last_error_text()])
	_show()
	moved.emit(_mujoco.get_times(), _mujoco.get_poses())


func _show() -> void:
	var base := _mujoco.get_body_pose(BASE)
	model.transform = World.AXES * base
	for wheel in WHEELS:
		var node: Node3D = model.get_node("Visuals/%s/%s" % [BASE, wheel])
		node.transform = base.affine_inverse() * _mujoco.get_body_pose(wheel)
