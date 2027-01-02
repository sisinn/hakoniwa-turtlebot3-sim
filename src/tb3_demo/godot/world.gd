extends Node3D
## Makes the ground and the obstacles of config/world.xml, the file that MuJoCo
## simulates: to be seen, and to be hit by the rays of the LiDAR. This node is the
## origin of the simulation.

const WORLD := "../config/world.xml"
const TILE := 0.25  # m, as in world.xml
## From the axes of ROS and MuJoCo to those of Godot, as to_godot()
const AXES := Transform3D(Vector3(0, 0, -1), Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3.ZERO)


## ROS and MuJoCo: x is forward, y is left, z is up.
## Godot: x is right, y is up, z is back.
static func to_godot(v: Vector3) -> Vector3:
	return Vector3(-v.y, v.z, -v.x)


func _ready() -> void:
	var path := ProjectSettings.globalize_path("res://").path_join(WORLD).simplify_path()
	var xml := XMLParser.new()
	if xml.open(path) != OK:
		push_error("cannot read " + path)
		return
	while xml.read() == OK:
		if xml.get_node_type() == XMLParser.NODE_ELEMENT and xml.get_node_name() == "geom":
			_add(xml)


func _add(xml: XMLParser) -> void:
	var geom_name := xml.get_named_attribute_value_safe("name")
	var size := _numbers(xml, "size", [])
	var yaw: float = _numbers(xml, "euler", [0, 0, 0])[2]
	var node := MeshInstance3D.new()
	var material := StandardMaterial3D.new()
	var shape := CollisionShape3D.new()
	match xml.get_named_attribute_value_safe("type"):
		"plane":
			node.mesh = PlaneMesh.new()
			node.mesh.size = Vector2(size[1], size[0]) * 2
			_add_tiles(material)
			shape.shape = WorldBoundaryShape3D.new()
		"box":
			node.mesh = BoxMesh.new()
			node.mesh.size = Vector3(size[1], size[2], size[0]) * 2
			shape.shape = BoxShape3D.new()
			shape.shape.size = node.mesh.size
		"cylinder":
			node.mesh = CylinderMesh.new()
			node.mesh.top_radius = size[0]
			node.mesh.bottom_radius = size[0]
			node.mesh.height = size[1] * 2
			shape.shape = CylinderShape3D.new()
			shape.shape.radius = size[0]
			shape.shape.height = size[1] * 2
		_:
			push_error("world.xml: only a plane, box or cylinder can be drawn: " + geom_name)
			node.free()
			shape.free()
			return
	if xml.has_attribute("rgba"):
		var c := _numbers(xml, "rgba", [])
		material.albedo_color = Color(c[0], c[1], c[2])
	node.name = geom_name
	node.material_override = material
	var pos := _numbers(xml, "pos", [0, 0, 0])
	node.position = to_godot(Vector3(pos[0], pos[1], pos[2]))
	node.rotation.y = yaw
	var body := StaticBody3D.new()
	body.add_child(shape)
	node.add_child(body)
	add_child(node)


func _add_tiles(material: StandardMaterial3D) -> void:
	var image := Image.create(2, 2, false, Image.FORMAT_RGB8)
	for x in 2:
		for y in 2:
			image.set_pixel(x, y, Color.from_hsv(0, 0, 0.52 if x == y else 0.42))
	image.generate_mipmaps()
	material.albedo_texture = ImageTexture.create_from_image(image)
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS_ANISOTROPIC
	material.uv1_triplanar = true
	material.uv1_world_triplanar = true
	material.uv1_scale = Vector3.ONE / (2 * TILE)


func _numbers(xml: XMLParser, attribute: String, default: Array) -> Array:
	if not xml.has_attribute(attribute):
		return default
	return Array(xml.get_named_attribute_value(attribute).split_floats(" ", false))
