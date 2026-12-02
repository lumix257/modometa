extends Node3D

const SHIRTS := [
	Color("#168bd2"), Color("#d74b36"), Color("#e4b83e"),
	Color("#4d9b63"), Color("#7654b8"), Color("#272f42"),
	Color("#df7c36"), Color("#45a7a0"), Color("#b84b80")
]
const PANTS := [
	Color("#34475d"), Color("#3a414d"), Color("#56452f"),
	Color("#303d39"), Color("#36324e"), Color("#242936"),
	Color("#4d4638"), Color("#344a50"), Color("#463344")
]
const SKIN := [
	Color("#e0ad88"), Color("#8e5b43"), Color("#d69a72"),
	Color("#c88965"), Color("#f0c39b"), Color("#a66d50"),
	Color("#edb38d"), Color("#bc805f"), Color("#dba27d")
]

var skin_id := 0
var motion := "idle"
var phase := 0.0
var left_arm: Node3D
var right_arm: Node3D
var left_leg: Node3D
var right_leg: Node3D
var torso: MeshInstance3D
var shirt_material: StandardMaterial3D
var pants_material: StandardMaterial3D

func _ready() -> void:
	_build()

func set_skin(index: int) -> void:
	skin_id = posmod(index, SHIRTS.size())
	if is_inside_tree():
		for child in get_children():
			child.queue_free()
		_build()

func set_motion(value: String) -> void:
	motion = value

func _mat(color: Color, roughness: float = 0.92) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	return material

func _mesh_part(parent: Node3D, mesh: Mesh, part_name: String, pos: Vector3, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = part_name
	instance.mesh = mesh
	instance.position = pos
	instance.material_override = material
	parent.add_child(instance)
	return instance

func _box(parent: Node3D, part_name: String, size: Vector3, pos: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _mesh_part(parent, mesh, part_name, pos, material)

func _capsule(parent: Node3D, part_name: String, radius: float, height: float, pos: Vector3, material: Material) -> MeshInstance3D:
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = 8
	mesh.rings = 4
	return _mesh_part(parent, mesh, part_name, pos, material)

func _build() -> void:
	var shirt := SHIRTS[skin_id]
	var pants := PANTS[skin_id]
	var skin := SKIN[skin_id]
	shirt_material = _mat(shirt)
	pants_material = _mat(pants)
	var skin_material := _mat(skin)
	var dark := _mat(Color("#202a36"))
	var boot_material := _mat(Color("#252a32"))
	var belt_material := _mat(Color("#a47b43"))
	var accent := _mat(Color("#f2c94c"))

	# Fortnite-inspired, deliberately chunky recruit silhouette.
	_box(self, "Torso", Vector3(0.68, 0.73, 0.38), Vector3(0, 1.19, 0), shirt_material)
	_box(self, "Jacket hem", Vector3(0.70, 0.16, 0.39), Vector3(0, 0.85, 0), shirt_material)
	_box(self, "Belt", Vector3(0.49, 0.12, 0.41), Vector3(0, 0.78, 0), belt_material)
	_box(self, "Belt buckle", Vector3(0.13, 0.13, 0.04), Vector3(0, 0.78, -0.22), accent)
	_box(self, "Backpack", Vector3(0.46, 0.58, 0.22), Vector3(0, 1.22, 0.29), dark)
	_box(self, "Backpack flap", Vector3(0.38, 0.12, 0.035), Vector3(0, 1.39, 0.415), belt_material)

	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.245
	head_mesh.height = 0.49
	head_mesh.radial_segments = 12
	head_mesh.rings = 6
	_mesh_part(self, head_mesh, "Head", Vector3(0, 1.83, 0), skin_material)
	var hair_mesh := SphereMesh.new()
	hair_mesh.radius = 0.25
	hair_mesh.height = 0.19
	hair_mesh.radial_segments = 10
	hair_mesh.rings = 4
	_mesh_part(self, hair_mesh, "Hair", Vector3(0, 1.99, 0.015), dark)
	_box(self, "Face band", Vector3(0.39, 0.075, 0.045), Vector3(0, 1.82, -0.213), accent)
	for side in [-1.0, 1.0]:
		var eye := SphereMesh.new()
		eye.radius = 0.027
		eye.height = 0.054
		_mesh_part(self, eye, "Eye", Vector3(side * 0.083, 1.84, -0.226), dark)

	left_arm = _make_arm(-1.0, shirt_material, skin_material, dark)
	right_arm = _make_arm(1.0, shirt_material, skin_material, dark)
	left_leg = _make_leg(-1.0, pants_material, boot_material)
	right_leg = _make_leg(1.0, pants_material, boot_material)
	_box(self, "Shoulder patch", Vector3(0.20, 0.16, 0.035), Vector3(-0.25, 1.43, -0.205), accent)
	_box(self, "Chest pocket", Vector3(0.19, 0.20, 0.035), Vector3(0.16, 1.28, -0.205), dark)

func _make_arm(side: float, sleeve_mat: Material, skin_mat: Material, glove_mat: Material) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = "ArmPivot"
	pivot.position = Vector3(side * 0.39, 1.49, 0)
	add_child(pivot)
	_capsule(pivot, "Sleeve", 0.135, 0.48, Vector3(0, -0.25, 0), sleeve_mat)
	_box(pivot, "Sleeve cuff", Vector3(0.25, 0.12, 0.25), Vector3(0, -0.46, 0), glove_mat)
	var forearm := Node3D.new()
	forearm.position = Vector3(0, -0.48, 0)
	pivot.add_child(forearm)
	_capsule(forearm, "Forearm", 0.105, 0.43, Vector3(0, -0.21, 0), skin_mat)
	_capsule(forearm, "Glove", 0.11, 0.19, Vector3(0, -0.42, 0), glove_mat)
	return pivot

func _make_leg(side: float, leg_mat: Material, boot_mat: Material) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = "LegPivot"
	pivot.position = Vector3(side * 0.18, 0.78, 0)
	add_child(pivot)
	_capsule(pivot, "Thigh", 0.15, 0.50, Vector3(0, -0.24, 0), leg_mat)
	var shin := Node3D.new()
	shin.position = Vector3(0, -0.47, 0)
	pivot.add_child(shin)
	_capsule(shin, "Shin", 0.125, 0.45, Vector3(0, -0.22, 0), leg_mat)
	_box(shin, "Boot", Vector3(0.27, 0.17, 0.39), Vector3(0, -0.45, -0.055), boot_mat)
	return pivot

func _process(delta: float) -> void:
	phase += delta * (10.0 if motion == "run" else 7.0 if motion == "walk" else 2.0)
	var swing := 0.0
	if motion == "run":
		swing = sin(phase) * 0.86
	elif motion == "walk":
		swing = sin(phase) * 0.48
	left_leg.rotation.x = swing
	right_leg.rotation.x = -swing
	left_arm.rotation.x = -swing * 0.78
	right_arm.rotation.x = swing * 0.78
	if motion == "aim" or motion == "attack":
		right_arm.rotation.x = -1.05
		right_arm.rotation.z = -0.28
	else:
		right_arm.rotation.z = 0.0
	if motion == "jump":
		left_arm.rotation.x = -1.25
		right_arm.rotation.x = -1.25
	if motion == "idle":
		position.y = sin(phase * 0.5) * 0.012
	else:
		position.y = 0.0
