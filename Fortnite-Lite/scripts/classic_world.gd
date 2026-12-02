extends Node3D

const WORLD_SIZE := 600.0
const GRID := 96
const TREE_COUNT := 120
var terrain_noise := FastNoiseLite.new()
var height_image: Image
var poi_positions: Array[Vector3] = []

func _ready() -> void:
	terrain_noise.seed = 74192
	terrain_noise.frequency = 0.018
	terrain_noise.fractal_octaves = 3
	_load_classic_heightmap()
	_make_sky()
	_make_ocean()
	_make_terrain()
	_make_roads()
	_make_classic_pois()
	_scatter_trees()
	_make_distant_hills()

func _load_classic_heightmap() -> void:
	var source := load("res://assets/ch1_7_40_height.png") as Texture2D
	if source:
		height_image = source.get_image()
		if height_image and height_image.is_compressed():
			height_image.decompress()

func height_at(x: float, z: float) -> float:
	if height_image:
		var u := clampf((x / WORLD_SIZE) + 0.5, 0.0, 1.0)
		var v := clampf(0.5 - (z / WORLD_SIZE), 0.0, 1.0)
		var px := clampi(int(u * float(height_image.get_width() - 1)), 0, height_image.get_width() - 1)
		var py := clampi(int(v * float(height_image.get_height() - 1)), 0, height_image.get_height() - 1)
		var height_value := height_image.get_pixel(px, py).r
		return height_value * 50.0 - 6.0
	var distance := Vector2(x, z).length()
	var falloff := clampf((278.0 - distance) / 48.0, 0.0, 1.0)
	var broad := sin(x * 0.011) * cos(z * 0.013) * 2.0
	return (terrain_noise.get_noise_2d(x, z) * 5.0 + broad) * falloff - 5.5 * (1.0 - falloff)

func _make_sky() -> void:
	var env_node := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("#2876c9")
	sky_mat.sky_horizon_color = Color("#b9d9eb")
	sky_mat.ground_bottom_color = Color("#596e79")
	sky_mat.ground_horizon_color = Color("#b6c9cb")
	sky.sky_material = sky_mat
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#d6e8f5")
	environment.ambient_light_energy = 0.72
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env_node.environment = environment
	add_child(env_node)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -32, 0)
	sun.light_energy = 1.0
	sun.shadow_enabled = false
	add_child(sun)

func _make_ocean() -> void:
	var water := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(1100, 1100)
	water.mesh = plane
	water.position.y = -6.2
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#176c9c")
	material.roughness = 0.35
	material.metallic = 0.08
	water.material_override = material
	add_child(water)

func _make_terrain() -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	var step := WORLD_SIZE / float(GRID)
	for z in range(GRID):
		for x in range(GRID):
			var x0 := -WORLD_SIZE * 0.5 + float(x) * step
			var z0 := -WORLD_SIZE * 0.5 + float(z) * step
			var a := Vector3(x0, height_at(x0, z0), z0)
			var b := Vector3(x0 + step, height_at(x0 + step, z0), z0)
			var c := Vector3(x0, height_at(x0, z0 + step), z0 + step)
			var d := Vector3(x0 + step, height_at(x0 + step, z0 + step), z0 + step)
			_add_terrain_vertex(surface, faces, a)
			_add_terrain_vertex(surface, faces, c)
			_add_terrain_vertex(surface, faces, b)
			_add_terrain_vertex(surface, faces, b)
			_add_terrain_vertex(surface, faces, c)
			_add_terrain_vertex(surface, faces, d)
	surface.generate_normals()
	var terrain_mesh := surface.commit()
	var visual := MeshInstance3D.new()
	visual.mesh = terrain_mesh
	var terrain_material := StandardMaterial3D.new()
	terrain_material.vertex_color_use_as_albedo = true
	terrain_material.roughness = 1.0
	visual.material_override = terrain_material
	add_child(visual)

	var body := StaticBody3D.new()
	body.name = "ClassicIslandCollision"
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	add_child(body)

func _add_terrain_vertex(surface: SurfaceTool, faces: PackedVector3Array, p: Vector3) -> void:
	var color := Color("#6c9b48")
	# The v7.40 island had snow in the southwest and desert in the southeast.
	if p.x < -92.0 and p.z > 12.0:
		color = Color("#e1e6e8")
	elif p.x > 118.0 and p.z > 64.0:
		color = Color("#c9ad70")
	elif p.y > 17.0:
		color = Color("#829b72")
	else:
		var variation := terrain_noise.get_noise_2d(p.x * 2.3, p.z * 2.3) * 0.035
		color = Color(0.32 + variation, 0.49 + variation, 0.20 + variation)
	surface.set_color(color)
	surface.set_uv(Vector2(p.x / 24.0, p.z / 24.0))
	surface.add_vertex(p)
	faces.append(p)

func _make_roads() -> void:
	# Main routes between the classic Chapter 1 Season 7 locations.
	var roads := [
		[Vector3(-199, 0, -237), Vector3(-136, 0, -112)],
		[Vector3(-136, 0, -112), Vector3(-83, 0, 35)],
		[Vector3(-83, 0, 35), Vector3(33, 0, 108)],
		[Vector3(33, 0, 108), Vector3(27, 0, 178)],
		[Vector3(27, 0, 178), Vector3(192, 0, 150)],
		[Vector3(-136, 0, -112), Vector3(-44, 0, -66)],
		[Vector3(-44, 0, -66), Vector3(33, 0, 34)],
		[Vector3(33, 0, 34), Vector3(120, 0, 28)],
		[Vector3(33, 0, -108), Vector3(191, 0, -148)],
		[Vector3(-253, 0, 204), Vector3(-94, 0, 233)],
		[Vector3(-94, 0, 233), Vector3(23, 0, 268)]
	]
	for segment in roads:
		var start: Vector3 = segment[0]
		var finish: Vector3 = segment[1]
		var delta := finish - start
		var midpoint := (start + finish) * 0.5
		var length := Vector2(delta.x, delta.z).length()
		var road := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(8.5, 0.16, length)
		road.mesh = mesh
		road.position = Vector3(midpoint.x, height_at(midpoint.x, midpoint.z) + 0.12, midpoint.z)
		road.rotation.y = atan2(delta.x, delta.z)
		var material := StandardMaterial3D.new()
		material.albedo_color = Color("#555b5c")
		material.roughness = 1.0
		road.material_override = material
		add_child(road)
		var stripe := MeshInstance3D.new()
		var stripe_mesh := BoxMesh.new()
		stripe_mesh.size = Vector3(0.18, 0.035, length - 1.0)
		stripe.mesh = stripe_mesh
		stripe.position = road.position + Vector3(0, 0.105, 0)
		stripe.rotation = road.rotation
		var stripe_mat := StandardMaterial3D.new()
		stripe_mat.albedo_color = Color("#e9dca8")
		stripe.material_override = stripe_mat
		add_child(stripe)

func _make_classic_pois() -> void:
	# Positions are mapped from the Chapter 1 Season 7.40 island minimap.
	_poi("JUNK JUNCTION", Vector3(-199, 0, -237), "depot", 2)
	_poi("HAUNTED HILLS", Vector3(-206, 0, -162), "lodge", 2)
	_poi("PLEASANT PARK", Vector3(-136, 0, -112), "suburb", 4)
	_poi("SNOBBY SHORES", Vector3(-253, 0, -21), "suburb", 3)
	_poi("TILTED TOWERS", Vector3(-83, 0, 35), "city", 5)
	_poi("LOOT LAKE", Vector3(-44, 0, -66), "lake", 1)
	_poi("LAZY LINKS", Vector3(9, 0, -176), "suburb", 3)
	_poi("TOMATO TEMPLE", Vector3(33, 0, -108), "retail", 3)
	_poi("WAILING WOODS", Vector3(191, 0, -148), "forest", 2)
	_poi("LONELY LODGE", Vector3(245, 0, -23), "lodge", 2)
	_poi("DUSTY DIVOT", Vector3(33, 0, 34), "depot", 3)
	_poi("RETAIL ROW", Vector3(120, 0, 28), "retail", 4)
	_poi("SALTY SPRINGS", Vector3(33, 0, 108), "suburb", 3)
	_poi("SHIFTY SHAFTS", Vector3(-60, 0, 116), "depot", 2)
	_poi("FATAL FIELDS", Vector3(27, 0, 178), "suburb", 3)
	_poi("PARADISE PALMS", Vector3(192, 0, 150), "retail", 3)
	_poi("POLAR PEAK", Vector3(-103, 0, 157), "city", 2)
	_poi("FROSTY FLIGHTS", Vector3(-253, 0, 204), "depot", 3)
	_poi("HAPPY HAMLET", Vector3(-94, 0, 233), "suburb", 3)
	_poi("LUCKY LANDING", Vector3(23, 0, 268), "retail", 2)

func _poi(label: String, center: Vector3, kind: String, amount: int) -> void:
	poi_positions.append(center)
	var ground := MeshInstance3D.new()
	var pad := CylinderMesh.new()
	pad.top_radius = 24.0 if kind != "city" else 34.0
	pad.bottom_radius = pad.top_radius
	pad.height = 0.12
	ground.mesh = pad
	ground.position = Vector3(center.x, height_at(center.x, center.z) + 0.08, center.z)
	var pad_mat := StandardMaterial3D.new()
	pad_mat.albedo_color = Color("#74865d") if kind == "park" else Color("#8d8878")
	ground.material_override = pad_mat
	add_child(ground)

	if kind == "lake":
		_make_lake(center)
	elif kind == "forest":
		_make_forest_camp(center)
	elif kind == "depot":
		for i in range(amount):
			var offset := Vector3(float(i % 2) * 19.0 - 9.5, 0, float(i / 2) * 15.0 - 8.0)
			_building(center + offset, Vector2(17, 8), 8.0, i, true)
	elif kind == "city":
		for i in range(amount):
			var angle := TAU * float(i) / float(amount)
			var radius := 20.0 if i % 2 == 0 else 27.0
			var pos := center + Vector3(cos(angle) * radius, 0, sin(angle) * radius)
			_tower(pos, i)
	elif kind == "lodge":
		_building(center + Vector3(-8, 0, 0), Vector2(17, 11), 7.0, 2, false)
		_building(center + Vector3(12, 0, 10), Vector2(9, 8), 4.8, 1, false)
		for i in range(6):
			_tree(center + Vector3(randf_range(-28, 28), 0, randf_range(-25, 25)), randf_range(0.8, 1.25))
	else:
		for i in range(amount):
			var angle := TAU * float(i) / float(amount) + 0.3
			var radius := 11.0 + float(i % 3) * 7.0
			var pos := center + Vector3(cos(angle) * radius, 0, sin(angle) * radius)
			_building(pos, Vector2(9.0 + float(i % 2) * 2.0, 8.0), 5.2 + float(i % 2) * 0.7, i, kind == "retail")
		if kind == "suburb":
			_park_props(center)

	var sign := Label3D.new()
	sign.text = label
	sign.position = Vector3(center.x, height_at(center.x, center.z) + 11.0, center.z)
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.font_size = 56
	sign.outline_size = 9
	sign.modulate = Color("#fff5d6")
	sign.pixel_size = 0.009
	add_child(sign)

func _building(pos: Vector3, footprint: Vector2, height: float, style: int, shop: bool) -> void:
	var base := height_at(pos.x, pos.z)
	var body := StaticBody3D.new()
	body.name = "ClassicBuilding"
	body.position = Vector3(pos.x, base, pos.z)
	var width := footprint.x
	var depth := footprint.y
	var wall := Color("#d5c7a0") if style % 3 == 0 else Color("#d0d0c5") if style % 3 == 1 else Color("#bd9870")
	if shop:
		wall = Color("#dfd4b1")
	var dark := Color("#604a37")
	_box(body, Vector3(0, 0.14, 0), Vector3(width, 0.28, depth), Color("#77736b"), true)
	_box(body, Vector3(0, height * 0.5, -depth * 0.5), Vector3(width, height, 0.24), wall, true)
	_box(body, Vector3(-width * 0.5, height * 0.5, 0), Vector3(0.24, height, depth), wall, true)
	_box(body, Vector3(width * 0.5, height * 0.5, 0), Vector3(0.24, height, depth), wall, true)
	_box(body, Vector3(0, height * 0.5, depth * 0.5), Vector3(width, height, 0.24), wall, true)
	_box(body, Vector3(0, height + 0.35, 0), Vector3(width + 1.0, 0.50, depth + 1.0), Color("#5b3930") if style % 2 == 0 else Color("#343c46"), true)
	_box(body, Vector3(0, 1.0, -depth * 0.5 - 0.13), Vector3(1.15, 1.95, 0.08), dark, false)
	for side in [-1.0, 1.0]:
		_box(body, Vector3(side * width * 0.27, height * 0.58, -depth * 0.5 - 0.14), Vector3(1.25, 1.05, 0.08), Color("#71b5ce"), false)
		_box(body, Vector3(side * width * 0.27, height * 0.58, -depth * 0.5 - 0.19), Vector3(1.36, 0.08, 0.10), Color("#f0e1bc"), false)
	if shop:
		_box(body, Vector3(0, height + 0.69, -depth * 0.5 - 0.15), Vector3(width * 0.75, 0.52, 0.18), Color("#d64a35"), false)
	add_child(body)
	var sign := Label3D.new()
	if shop:
		sign.text = ["NOMS", "GROCERY", "MARKET", "SUPPLY"][style % 4]
		sign.position = Vector3(pos.x, base + height + 0.9, pos.z - depth * 0.5 - 0.27)
		sign.font_size = 30
		sign.outline_size = 5
		add_child(sign)

func _tower(pos: Vector3, style: int) -> void:
	var base := height_at(pos.x, pos.z)
	var body := StaticBody3D.new()
	body.name = "TiltedTower"
	body.position = Vector3(pos.x, base, pos.z)
	var width := 10.5 + float(style % 3) * 2.0
	var depth := 10.0 + float(style % 2) * 2.0
	var floors := 4 + style % 3
	var wall := Color("#b9b4a8") if style % 2 == 0 else Color("#c8a47c")
	_box(body, Vector3(0, 0.2, 0), Vector3(width, 0.4, depth), Color("#5c5f63"), true)
	for floor in range(floors):
		var y := 0.4 + float(floor) * 3.0
		_box(body, Vector3(0, y + 1.5, -depth * 0.5), Vector3(width, 3.0, 0.28), wall, true)
		_box(body, Vector3(-width * 0.5, y + 1.5, 0), Vector3(0.28, 3.0, depth), wall, true)
		_box(body, Vector3(width * 0.5, y + 1.5, 0), Vector3(0.28, 3.0, depth), wall, true)
		_box(body, Vector3(0, y + 1.5, depth * 0.5), Vector3(width, 3.0, 0.28), wall, true)
		for window_index in range(3):
			var wx := -width * 0.32 + float(window_index) * width * 0.32
			_box(body, Vector3(wx, y + 1.7, -depth * 0.5 - 0.16), Vector3(1.65, 1.35, 0.05), Color("#6fa8c8"), false)
		_box(body, Vector3(0, y + 3.0, 0), Vector3(width + 0.2, 0.22, depth + 0.2), Color("#77736d"), true)
	_box(body, Vector3(0, floors * 3.0 + 1.2, 0), Vector3(width + 1.3, 0.55, depth + 1.3), Color("#343b47"), true)
	add_child(body)

func _box(parent: Node3D, pos: Vector3, size: Vector3, color: Color, collision: bool) -> void:
	var visual := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	visual.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.92
	visual.material_override = material
	visual.position = pos
	parent.add_child(visual)
	if collision:
		var collider := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		collider.shape = shape
		collider.position = pos
		parent.add_child(collider)

func _park_props(center: Vector3) -> void:
	for i in range(4):
		var tree_pos := center + Vector3(randf_range(-18, 18), 0, randf_range(-18, 18))
		_tree(tree_pos, 0.85)
	var bench := MeshInstance3D.new()
	var bench_mesh := BoxMesh.new()
	bench_mesh.size = Vector3(2.7, 0.25, 0.65)
	bench.mesh = bench_mesh
	bench.position = Vector3(center.x, height_at(center.x, center.z) + 0.7, center.z)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#9a6439")
	bench.material_override = mat
	add_child(bench)

func _make_lake(center: Vector3) -> void:
	var water := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 31.0
	mesh.bottom_radius = 31.0
	mesh.height = 0.2
	water.mesh = mesh
	water.position = Vector3(center.x, height_at(center.x, center.z) + 0.15, center.z)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#218fba")
	material.roughness = 0.25
	material.metallic = 0.1
	water.material_override = material
	add_child(water)
	for i in range(4):
		var rock_pos := center + Vector3(randf_range(-22, 22), 0, randf_range(-22, 22))
		_rock(rock_pos, randf_range(0.65, 1.4))

func _make_forest_camp(center: Vector3) -> void:
	for i in range(10):
		var p := center + Vector3(randf_range(-31, 31), 0, randf_range(-31, 31))
		_tree(p, randf_range(0.85, 1.35))
	_box(self, Vector3(center.x, height_at(center.x, center.z) + 0.5, center.z), Vector3(7, 1, 5), Color("#b18a55"), false)

func _tree(pos: Vector3, scale_value: float) -> void:
	var trunk := MeshInstance3D.new()
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.28 * scale_value
	trunk_mesh.bottom_radius = 0.42 * scale_value
	trunk_mesh.height = 3.0 * scale_value
	trunk.mesh = trunk_mesh
	trunk.position = Vector3(pos.x, height_at(pos.x, pos.z) + 1.45 * scale_value, pos.z)
	var trunk_mat := StandardMaterial3D.new()
	trunk_mat.albedo_color = Color("#705037")
	trunk.material_override = trunk_mat
	add_child(trunk)
	var leaves := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 2.1 * scale_value
	cone.height = 4.6 * scale_value
	cone.radial_segments = 7
	leaves.mesh = cone
	leaves.position = Vector3(pos.x, height_at(pos.x, pos.z) + 4.0 * scale_value, pos.z)
	var leaves_mat := StandardMaterial3D.new()
	leaves_mat.albedo_color = Color("#3c8345") if randf() > 0.5 else Color("#4e914a")
	leaves.material_override = leaves_mat
	add_child(leaves)

func _rock(pos: Vector3, scale_value: float) -> void:
	var rock := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 1.3 * scale_value
	mesh.height = 1.7 * scale_value
	mesh.radial_segments = 7
	mesh.rings = 3
	rock.mesh = mesh
	rock.position = Vector3(pos.x, height_at(pos.x, pos.z) + 0.55 * scale_value, pos.z)
	rock.scale = Vector3(1.3, 0.8, 1.1)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#777b77")
	rock.material_override = mat
	add_child(rock)

func _scatter_trees() -> void:
	var points: Array[Vector3] = []
	var scales: Array[float] = []
	for i in range(TREE_COUNT):
		var angle := randf() * TAU
		var radius := randf_range(95.0, 270.0)
		var pos := Vector3(cos(angle) * radius, 0, sin(angle) * radius)
		var close_to_poi := false
		for poi in poi_positions:
			if Vector2(pos.x - poi.x, pos.z - poi.z).length() < 35.0:
				close_to_poi = true
				break
		if not close_to_poi:
			points.append(pos)
			scales.append(randf_range(0.72, 1.32))
	_make_forest_multimesh(points, scales)
	for i in range(18):
		var pos := Vector3(randf_range(-250, 250), 0, randf_range(-250, 250))
		if randf() > 0.45:
			_rock(pos, randf_range(0.45, 1.1))

func _make_forest_multimesh(points: Array[Vector3], scales: Array[float]) -> void:
	if points.is_empty():
		return
	var trunks := MultiMesh.new()
	trunks.transform_format = MultiMesh.TRANSFORM_3D
	trunks.use_colors = true
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.28
	trunk_mesh.bottom_radius = 0.42
	trunk_mesh.height = 3.0
	trunks.mesh = trunk_mesh
	trunks.instance_count = points.size()
	var leaves := MultiMesh.new()
	leaves.transform_format = MultiMesh.TRANSFORM_3D
	leaves.use_colors = true
	var leaf_mesh := CylinderMesh.new()
	leaf_mesh.top_radius = 0.0
	leaf_mesh.bottom_radius = 2.1
	leaf_mesh.height = 4.6
	leaf_mesh.radial_segments = 7
	leaves.mesh = leaf_mesh
	leaves.instance_count = points.size()
	for i in range(points.size()):
		var pos: Vector3 = points[i]
		var scale_value: float = scales[i]
		var ground := height_at(pos.x, pos.z)
		var transform := Transform3D(Basis().scaled(Vector3.ONE * scale_value), Vector3(pos.x, ground + 1.45 * scale_value, pos.z))
		trunks.set_instance_transform(i, transform)
		trunks.set_instance_color(i, Color("#705037"))
		var leaf_transform := Transform3D(Basis().scaled(Vector3.ONE * scale_value), Vector3(pos.x, ground + 4.0 * scale_value, pos.z))
		leaves.set_instance_transform(i, leaf_transform)
		leaves.set_instance_color(i, Color("#3c8345") if i % 2 == 0 else Color("#4e914a"))
	var trunk_node := MultiMeshInstance3D.new()
	trunk_node.multimesh = trunks
	var bark_mat := StandardMaterial3D.new()
	bark_mat.vertex_color_use_as_albedo = true
	bark_mat.roughness = 1.0
	trunk_node.material_override = bark_mat
	add_child(trunk_node)
	var leaves_node := MultiMeshInstance3D.new()
	leaves_node.multimesh = leaves
	var foliage_mat := StandardMaterial3D.new()
	foliage_mat.vertex_color_use_as_albedo = true
	foliage_mat.roughness = 1.0
	leaves_node.material_override = foliage_mat
	add_child(leaves_node)

func _make_distant_hills() -> void:
	for i in range(16):
		var angle := TAU * float(i) / 16.0
		var distance := 325.0
		var hill := MeshInstance3D.new()
		var mesh := SphereMesh.new()
		mesh.radius = randf_range(27.0, 52.0)
		mesh.height = randf_range(36.0, 66.0)
		mesh.radial_segments = 8
		mesh.rings = 4
		hill.mesh = mesh
		hill.position = Vector3(cos(angle) * distance, -1.5, sin(angle) * distance)
		hill.scale = Vector3(1.5, 1.0, 1.5)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color("#536f62")
		hill.material_override = mat
		add_child(hill)
