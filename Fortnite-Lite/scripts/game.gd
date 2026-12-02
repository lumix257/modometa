extends Node3D

const PLAYER_SCRIPT = preload("res://scripts/player.gd")
const BOT_SCRIPT = preload("res://scripts/bot.gd")
var player
var bots: Array[Node] = []
var hud: Label
var notice: Label
var match_time := 1200.0
var kills := 0
var storm_radius := 105.0
var built := 0

func _ready():
	_make_world()
	_spawn_player()
	for i in range(12):
		_spawn_bot(i)
	_make_hud()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _process(delta):
	match_time = maxf(0.0, match_time - delta)
	storm_radius = maxf(18.0, 105.0 - (1200.0 - match_time) * 0.065)
	if is_instance_valid(player):
		var p = player.global_position
		if Vector2(p.x, p.z).length() > storm_radius:
			player.health -= delta * 5.0
	_update_hud()

func _make_world():
	var world_env = WorldEnvironment.new()
	var env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = ProceduralSkyMaterial.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.82, 0.95)
	env.ambient_light_energy = 0.7
	world_env.environment = env
	add_child(world_env)
	var sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -30, 0)
	sun.light_energy = 1.15
	sun.shadow_enabled = false
	add_child(sun)
	_box("Ocean", Vector3(0,-5,0), Vector3(600,2,600), Color(0.08,0.43,0.62))
	var centers = [Vector2(0,0),Vector2(74,8),Vector2(-72,12),Vector2(12,78),Vector2(-8,-76),Vector2(74,-72),Vector2(-76,-70)]
	var sizes = [52.0,29.0,27.0,25.0,30.0,24.0,26.0]
	var colors = [Color(0.30,0.60,0.25),Color(0.40,0.66,0.29),Color(0.32,0.57,0.26),Color(0.49,0.67,0.31),Color(0.35,0.62,0.30),Color(0.42,0.60,0.25),Color(0.31,0.56,0.30)]
	for i in range(centers.size()):
		_island(centers[i], sizes[i], colors[i], i)
	for i in range(42):
		var x = randf_range(-43,43)
		var z = randf_range(-43,43)
		if Vector2(x,z).length() < 47:
			_tree(Vector3(x,0,z))
	for i in range(8):
		var x = randf_range(-36,36)
		var z = randf_range(-36,36)
		_box("Cabin",Vector3(x,1.5,z),Vector3(5,3,5),Color(0.66,0.43,0.24))
		_box("Roof",Vector3(x,3.4,z),Vector3(5.8,0.8,5.8),Color(0.45,0.20,0.16))
	for i in range(18):
		var x = randf_range(-42,42)
		var z = randf_range(-42,42)
		if Vector2(x,z).length() < 46:
			_chest(Vector3(x,0.8,z))

func _island(center: Vector2, radius: float, color: Color, index: int):
	var mesh = CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius * 0.82
	mesh.height = 5.0
	mesh.radial_segments = 32
	var body = MeshInstance3D.new()
	body.mesh = mesh
	body.position = Vector3(center.x,-1.8,center.y)
	var mat = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 1.0
	body.material_override = mat
	add_child(body)
	var shore = MeshInstance3D.new()
	var sm = CylinderMesh.new()
	sm.top_radius = radius * 1.04
	sm.bottom_radius = radius * 0.85
	sm.height = 1.0
	sm.radial_segments = 32
	shore.mesh = sm
	shore.position = Vector3(center.x,-3.7,center.y)
	var sand = StandardMaterial3D.new()
	sand.albedo_color = Color(0.78,0.68,0.43)
	shore.material_override = sand
	add_child(shore)
	if index > 0:
		for j in range(4):
			var a = TAU * j / 4.0
			_tree(Vector3(center.x + cos(a)*radius*0.35,0,center.y + sin(a)*radius*0.35))

func _tree(pos: Vector3):
	var trunk = _box("Tree trunk",pos+Vector3(0,1.3,0),Vector3(0.65,2.6,0.65),Color(0.36,0.22,0.12))
	var crown = MeshInstance3D.new()
	var m = SphereMesh.new()
	m.radius = 1.8
	m.height = 3.3
	crown.mesh = m
	crown.position = pos + Vector3(0,3.5,0)
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(0.12, randf_range(0.38,0.52), 0.19)
	crown.material_override = mat
	add_child(crown)

func _box(label: String, pos: Vector3, size: Vector3, color: Color) -> StaticBody3D:
	var body = StaticBody3D.new()
	body.name = label
	body.position = pos
	var mesh = BoxMesh.new()
	mesh.size = size
	var visual = MeshInstance3D.new()
	visual.mesh = mesh
	var mat = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.85
	visual.material_override = mat
	body.add_child(visual)
	var shape = CollisionShape3D.new()
	var box = BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	add_child(body)
	return body

func _chest(pos: Vector3):
	var chest = _box("Supply chest",pos,Vector3(1.4,0.9,1.0),Color(0.75,0.48,0.12))
	chest.add_to_group("chests")
	var glow = OmniLight3D.new()
	glow.light_color = Color(1.0,0.65,0.18)
	glow.light_energy = 0.6
	glow.omni_range = 4
	chest.add_child(glow)

func _spawn_player():
	player = CharacterBody3D.new()
	player.set_script(PLAYER_SCRIPT)
	player.position = Vector3(0,2,0)
	add_child(player)

func _spawn_bot(i: int):
	var bot = CharacterBody3D.new()
	bot.set_script(BOT_SCRIPT)
	var a = TAU * i / 12.0
	bot.position = Vector3(cos(a)*randf_range(18,42),2,sin(a)*randf_range(18,42))
	add_child(bot)
	bots.append(bot)

func _make_hud():
	var layer = CanvasLayer.new()
	add_child(layer)
	hud = Label.new()
	hud.position = Vector2(22,18)
	hud.add_theme_font_size_override("font_size",20)
	hud.add_theme_color_override("font_color",Color.WHITE)
	layer.add_child(hud)
	notice = Label.new()
	notice.position = Vector2(22,650)
	notice.add_theme_font_size_override("font_size",17)
	notice.add_theme_color_override("font_color",Color(1,0.9,0.55))
	layer.add_child(notice)
	notice.text = "WASD mover  •  Espaço pular  •  Clique atirar  •  Q construir parede  •  E abrir baú"

func _update_hud():
	if not is_instance_valid(hud): return
	var alive = 0
	for b in bots:
		if is_instance_valid(b) and b.health > 0: alive += 1
	hud.text = "FORTNITE LITE     %02d:%02d   |   ELIMS %d   |   BOTS %d   |   VIDA %d" % [int(match_time)/60,int(match_time)%60,kills,alive,int(player.health) if is_instance_valid(player) else 0]

func register_kill():
	kills += 1

func place_build(pos: Vector3):
	if built >= 24: return
	built += 1
	var wall = _box("Build wall",pos+Vector3(0,1.5,0),Vector3(4,3,0.35),Color(0.63,0.48,0.30))
	wall.rotation.y = player.rotation.y
	notice.text = "Construção colocada! (%d/24)" % built

func open_chest():
	var nearest = null
	var distance = 3.8
	for c in get_tree().get_nodes_in_group("chests"):
		if not is_instance_valid(c): continue
		var d = player.global_position.distance_to(c.global_position)
		if d < distance: distance = d; nearest = c
	if nearest:
		nearest.queue_free()
		player.ammo += 18
		player.health = minf(100,player.health+12)
		notice.text = "BAÚ ABERTO! +18 munição, +12 vida"
