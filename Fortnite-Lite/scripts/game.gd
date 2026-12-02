extends Node3D

const PLAYER_SCRIPT = preload("res://scripts/player.gd")
const BOT_SCRIPT = preload("res://scripts/bot.gd")
const CHARACTER_SCENES := [
	"res://assets/char_knight.glb",
	"res://assets/char_barbarian.glb",
	"res://assets/char_mage.glb",
	"res://assets/char_rogue.glb",
	"res://assets/char_rogue_hooded.glb"
]
const TREE_SCENES := [
	"res://assets/tree_a.glb",
	"res://assets/tree_b.glb",
	"res://assets/tree_pine_y.glb",
	"res://assets/tree_pine_o.glb",
	"res://assets/tree_dead.glb"
]
const SKIN_TINTS := [
	Color(1.0, 1.0, 1.0), Color(0.72, 0.92, 1.0), Color(1.0, 0.78, 0.64),
	Color(0.75, 1.0, 0.76), Color(1.0, 0.92, 0.58), Color(0.88, 0.78, 1.0),
	Color(0.58, 0.82, 1.0), Color(1.0, 0.64, 0.68), Color(0.82, 0.86, 0.92)
]
const ISLAND_NAMES := ["PRAIA CENTRAL", "PINHEIRO ALTO", "FAZENDA SOLAR", "PEDRA BRANCA", "PORTO AZUL", "ACAMPAMENTO", "RUÍNAS DO NORTE"]
const ISLAND_CENTERS := [
	Vector2(0, 0), Vector2(0, -78), Vector2(68, -34),
	Vector2(68, 40), Vector2(0, 80), Vector2(-68, 40), Vector2(-68, -34)
]
const ISLAND_RADII := [46.0, 25.0, 24.0, 25.0, 25.0, 24.0, 25.0]
const ISLAND_COLORS := [
	Color(0.30, 0.57, 0.25), Color(0.28, 0.50, 0.22), Color(0.50, 0.59, 0.28),
	Color(0.46, 0.55, 0.32), Color(0.25, 0.52, 0.36), Color(0.35, 0.56, 0.27),
	Color(0.42, 0.55, 0.27)
]

var player: CharacterBody3D
var bots: Array[CharacterBody3D] = []
var match_time := 1200.0
var kills := 0
var storm_radius := 132.0
var built := 0
var match_started := false
var match_ended := false
var build_kind := 0
var hud_top: Label
var hud_timer: Label
var hud_health: Label
var hud_ammo: Label
var hud_notice: Label
var health_bar: ProgressBar
var menu_overlay: ColorRect
var menu_title: Label
var menu_subtitle: Label
var menu_button: Button
var sfx_players: Dictionary = {}
var storm_visual: MeshInstance3D

func _ready() -> void:
	randomize()
	_make_world()
	_spawn_player()
	_spawn_bots(12)
	_make_sfx()
	_make_hud()
	get_tree().paused = true

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE and match_started and not match_ended:
			_toggle_pause()
		elif event.keycode == KEY_F1: player.set_skin(0)
		elif event.keycode == KEY_F2: player.set_skin(1)
		elif event.keycode == KEY_F3: player.set_skin(2)
		elif event.keycode == KEY_F4: player.set_skin(3)
		elif event.keycode == KEY_F5: player.set_skin(4)
		elif event.keycode == KEY_F6: player.set_skin(5)
		elif event.keycode == KEY_F7: player.set_skin(6)
		elif event.keycode == KEY_F8: player.set_skin(7)
		elif event.keycode == KEY_F9: player.set_skin(8)

func _process(delta: float) -> void:
	if not match_started or match_ended:
		return
	match_time = maxf(0.0, match_time - delta)
	storm_radius = maxf(18.0, 132.0 - (1200.0 - match_time) * 0.095)
	if is_instance_valid(storm_visual):
		storm_visual.scale = Vector3(storm_radius / 132.0, 1.0, storm_radius / 132.0)
	if is_instance_valid(player):
		var player_distance := Vector2(player.global_position.x, player.global_position.z).length()
		if player_distance > storm_radius:
			player.health -= delta * 7.0
	for bot in bots:
		if is_instance_valid(bot) and bot.health > 0.0:
			var bot_distance := Vector2(bot.global_position.x, bot.global_position.z).length()
			if bot_distance > storm_radius:
				bot.health -= delta * 5.0
	var alive := _alive_bots()
	if is_instance_valid(player) and player.health <= 0.0:
		_end_match(false)
	elif alive == 0 and is_instance_valid(player):
		_end_match(true)
	_update_hud()

func _make_world() -> void:
	var world_env := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.08, 0.30, 0.60)
	sky_mat.sky_horizon_color = Color(0.54, 0.78, 0.90)
	sky_mat.ground_bottom_color = Color(0.12, 0.22, 0.20)
	sky_mat.ground_horizon_color = Color(0.50, 0.66, 0.58)
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.82, 0.96)
	env.ambient_light_energy = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -30, 0)
	sun.light_energy = 1.1
	sun.shadow_enabled = false
	add_child(sun)

	var water := MeshInstance3D.new()
	var water_mesh := PlaneMesh.new()
	water_mesh.size = Vector2(420, 420)
	water.mesh = water_mesh
	water.position.y = -3.6
	var water_mat := StandardMaterial3D.new()
	water_mat.albedo_color = Color(0.035, 0.31, 0.48)
	water_mat.roughness = 0.24
	water_mat.metallic = 0.08
	water.material_override = water_mat
	add_child(water)

	storm_visual = MeshInstance3D.new()
	var storm_ring := TorusMesh.new()
	storm_ring.inner_radius = 130.5
	storm_ring.outer_radius = 132.0
	storm_ring.rings = 128
	storm_ring.ring_segments = 6
	storm_visual.mesh = storm_ring
	storm_visual.position.y = 1.25
	var storm_mat := StandardMaterial3D.new()
	storm_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	storm_mat.albedo_color = Color(0.20, 0.62, 1.0, 0.88)
	storm_mat.emission_enabled = true
	storm_mat.emission = Color(0.10, 0.38, 1.0)
	storm_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	storm_visual.material_override = storm_mat
	add_child(storm_visual)

	for i in range(ISLAND_CENTERS.size()):
		_make_island(i)
	_make_bridges()
	_make_pois()
	_scatter_nature()
	_scatter_chests()

func _make_island(index: int) -> void:
	var center: Vector2 = ISLAND_CENTERS[index]
	var radius: float = ISLAND_RADII[index]
	var land := StaticBody3D.new()
	land.name = "Island_" + str(index + 1)
	land.position = Vector3(center.x, -1.3, center.y)
	var ground_mesh := CylinderMesh.new()
	ground_mesh.top_radius = radius
	ground_mesh.bottom_radius = radius * 0.91
	ground_mesh.height = 4.0
	ground_mesh.radial_segments = 48
	var ground_visual := MeshInstance3D.new()
	ground_visual.mesh = ground_mesh
	var ground_mat := StandardMaterial3D.new()
	ground_mat.albedo_color = ISLAND_COLORS[index]
	ground_mat.roughness = 1.0
	ground_visual.material_override = ground_mat
	land.add_child(ground_visual)
	var ground_shape := CollisionShape3D.new()
	var cylinder := CylinderShape3D.new()
	cylinder.radius = radius
	cylinder.height = 4.0
	ground_shape.shape = cylinder
	land.add_child(ground_shape)
	add_child(land)

	var beach := MeshInstance3D.new()
	var beach_mesh := TorusMesh.new()
	beach_mesh.inner_radius = radius - 0.25
	beach_mesh.outer_radius = radius + 2.8
	beach_mesh.rings = 48
	beach_mesh.ring_segments = 8
	beach.mesh = beach_mesh
	beach.position = Vector3(center.x, 0.28, center.y)
	var beach_mat := StandardMaterial3D.new()
	beach_mat.albedo_color = Color(0.79, 0.69, 0.47)
	beach_mat.roughness = 1.0
	beach.material_override = beach_mat
	add_child(beach)

	var marker := Label3D.new()
	marker.text = ISLAND_NAMES[index]
	marker.position = Vector3(center.x, 8.0, center.y)
	marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	marker.font_size = 42
	marker.outline_size = 8
	marker.modulate = Color(1.0, 0.96, 0.78)
	marker.pixel_size = 0.008
	add_child(marker)

func _make_bridges() -> void:
	for i in range(1, ISLAND_CENTERS.size()):
		var center: Vector2 = ISLAND_CENTERS[i]
		var angle := atan2(center.y, center.x)
		var bridge := _solid_box(
			"Wood bridge",
			Vector3(cos(angle) * 49.5, 0.43, sin(angle) * 49.5),
			Vector3(11.0, 0.55, 5.0),
			Color(0.42, 0.27, 0.16)
		)
		bridge.rotation.y = -angle
		for rail_side in [-1.0, 1.0]:
			var rail := _solid_box(
				"Bridge rail",
				bridge.position + Vector3(cos(angle + PI / 2.0), 0, sin(angle + PI / 2.0)) * rail_side * 2.1 + Vector3(0, 0.65, 0),
				Vector3(11.0, 0.7, 0.22),
				Color(0.28, 0.18, 0.12)
			)
			rail.rotation.y = -angle

func _make_pois() -> void:
	# Central village: clustered houses, a small plaza and supply crates.
	_make_house(Vector3(-13, 0.7, -9), Color(0.73, 0.48, 0.30), 0)
	_make_house(Vector3(12, 0.7, -12), Color(0.67, 0.42, 0.27), 1)
	_make_house(Vector3(14, 0.7, 12), Color(0.78, 0.60, 0.37), 2)
	_make_house(Vector3(-12, 0.7, 14), Color(0.58, 0.39, 0.25), 0)
	_solid_box("Village plaza", Vector3(0, 0.78, 0), Vector3(8, 0.18, 8), Color(0.58, 0.54, 0.43))

	# A different landmark and layout on each satellite island.
	_spawn_asset("res://assets/tent.glb", Vector3(0, 0.72, -82), 1.5)
	_spawn_asset("res://assets/watertower.glb", Vector3(76, 0.72, -34), 1.0)
	_spawn_asset("res://assets/barrel.glb", Vector3(63, 0.72, -28), 1.3)
	_spawn_asset("res://assets/crate_big.glb", Vector3(73, 0.72, -26), 1.2)
	_spawn_asset("res://assets/car_sedan.glb", Vector3(82, 0.72, -42), 1.15)
	_spawn_asset("res://assets/streetlight.glb", Vector3(70, 0.72, -47), 1.0)
	_spawn_asset("res://assets/trafficlight.glb", Vector3(61, 0.72, -42), 0.9)
	_make_house(Vector3(68, 0.7, 41), Color(0.68, 0.52, 0.32), 1)
	_spawn_asset("res://assets/fence_wood.glb", Vector3(58, 0.72, 41), 1.4)
	_spawn_asset("res://assets/bench.glb", Vector3(72, 0.72, 47), 1.2)
	_spawn_asset("res://assets/log_large.glb", Vector3(-70, 0.72, -28), 1.0)
	_spawn_asset("res://assets/rock_c.glb", Vector3(6, 0.72, 88), 2.2)
	_spawn_asset("res://assets/rock_c.glb", Vector3(-5, 0.72, 87), 1.6)
	_make_house(Vector3(-68, 0.7, 40), Color(0.52, 0.47, 0.33), 2)
	_spawn_asset("res://assets/barrel.glb", Vector3(-73, 0.72, 32), 1.3)
	_spawn_asset("res://assets/tent.glb", Vector3(-68, 0.72, -34), 1.3)

func _make_house(pos: Vector3, wall_color: Color, variant: int) -> void:
	var wall_thickness := 0.22
	_solid_box("House left wall", pos + Vector3(-3.4, 1.4, 0), Vector3(wall_thickness, 2.8, 6.0), wall_color)
	_solid_box("House right wall", pos + Vector3(3.4, 1.4, 0), Vector3(wall_thickness, 2.8, 6.0), wall_color)
	_solid_box("House back wall", pos + Vector3(0, 1.4, 2.9), Vector3(6.8, 2.8, wall_thickness), wall_color)
	_solid_box("House front left", pos + Vector3(-2.25, 1.4, -2.9), Vector3(2.3, 2.8, wall_thickness), wall_color)
	_solid_box("House front right", pos + Vector3(2.25, 1.4, -2.9), Vector3(2.3, 2.8, wall_thickness), wall_color)
	_solid_box("House roof", pos + Vector3(0, 3.15, 0), Vector3(8.0, 0.55, 7.0), Color(0.43, 0.18 + float(variant) * 0.035, 0.15))
	_solid_box("Front door", pos + Vector3(0, 0.95, -2.92), Vector3(1.1, 1.9, 0.10), Color(0.26, 0.15, 0.09))
	for side in [-1.0, 1.0]:
		_solid_box("Window", pos + Vector3(side * 2.25, 1.75, -3.02), Vector3(1.1, 0.85, 0.08), Color(0.18, 0.55, 0.72))

func _scatter_nature() -> void:
	for i in range(52):
		var island := randi_range(0, ISLAND_CENTERS.size() - 1)
		var angle := randf() * TAU
		var distance := randf_range(8.0, ISLAND_RADII[island] * 0.80)
		var center: Vector2 = ISLAND_CENTERS[island]
		var pos := Vector3(center.x + cos(angle) * distance, 0.72, center.y + sin(angle) * distance)
		if island == 0 and absf(pos.x) < 20.0 and absf(pos.z) < 20.0:
			continue
		_tree_at(pos, randi_range(0, TREE_SCENES.size() - 1), randf_range(0.95, 1.4))
	for i in range(20):
		var island := randi_range(0, ISLAND_CENTERS.size() - 1)
		var center: Vector2 = ISLAND_CENTERS[island]
		var angle := randf() * TAU
		var distance := randf_range(7.0, ISLAND_RADII[island] * 0.65)
		_spawn_asset("res://assets/bush.glb", Vector3(center.x + cos(angle) * distance, 0.72, center.y + sin(angle) * distance), randf_range(0.8, 1.3))

func _tree_at(pos: Vector3, tree_index: int, scale_value: float) -> void:
	var path: String = TREE_SCENES[tree_index]
	var scene := load(path) as PackedScene
	if scene == null:
		return
	var trunk := StaticBody3D.new()
	trunk.position = pos
	var collision := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.38
	capsule.height = 2.3
	collision.shape = capsule
	collision.position.y = 1.15 * scale_value
	collision.scale = Vector3.ONE * scale_value
	trunk.add_child(collision)
	var visual := scene.instantiate() as Node3D
	if visual:
		visual.scale = Vector3.ONE * scale_value
		trunk.add_child(visual)
	add_child(trunk)

func _spawn_asset(path: String, pos: Vector3, scale_value: float) -> Node3D:
	var scene := load(path) as PackedScene
	if scene == null:
		return null
	var instance := scene.instantiate() as Node3D
	if instance:
		instance.position = pos
		instance.scale = Vector3.ONE * scale_value
		add_child(instance)
	return instance

func _scatter_chests() -> void:
	for i in range(ISLAND_CENTERS.size()):
		var count := 4 if i == 0 else 3
		for j in range(count):
			var center: Vector2 = ISLAND_CENTERS[i]
			var angle := randf() * TAU
			var distance := randf_range(5.0, ISLAND_RADII[i] * 0.68)
			var pos := Vector3(center.x + cos(angle) * distance, 0.74, center.y + sin(angle) * distance)
			_make_chest(pos, randf() < 0.22)

func _make_chest(pos: Vector3, rare: bool) -> void:
	var chest := StaticBody3D.new()
	chest.name = "LootChest"
	chest.position = pos
	chest.add_to_group("chests")
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.45, 0.9, 1.15)
	collision.shape = shape
	collision.position.y = 0.45
	chest.add_child(collision)
	var model_path := "res://assets/chest_gold.glb" if rare else "res://assets/chest.glb"
	var model_scene := load(model_path) as PackedScene
	if model_scene:
		var model := model_scene.instantiate() as Node3D
		if model:
			model.scale = Vector3.ONE * 0.85
			chest.add_child(model)
	else:
		var fallback := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(1.3, 0.8, 1.0)
		fallback.mesh = box
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.95, 0.61, 0.11) if rare else Color(0.52, 0.30, 0.12)
		fallback.material_override = mat
		fallback.position.y = 0.4
		chest.add_child(fallback)
	add_child(chest)

func _solid_box(label_text: String, pos: Vector3, size: Vector3, color: Color) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = label_text
	body.position = pos
	var visual := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	visual.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.88
	visual.material_override = material
	body.add_child(visual)
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collision.shape = box
	body.add_child(collision)
	add_child(body)
	return body

func _spawn_player() -> void:
	player = CharacterBody3D.new()
	player.name = "Player"
	player.set_script(PLAYER_SCRIPT)
	player.position = Vector3(0, 0.75, 0)
	player.skin_id = 0
	add_child(player)

func _spawn_bots(amount: int) -> void:
	for i in range(amount):
		var island := 0
		var center: Vector2 = ISLAND_CENTERS[island]
		var angle := TAU * float(i) / float(amount) + randf_range(-0.16, 0.16)
		var distance := randf_range(22.0, 37.0)
		var bot := CharacterBody3D.new()
		bot.name = "Bot_%02d" % (i + 1)
		bot.set_script(BOT_SCRIPT)
		bot.position = Vector3(center.x + cos(angle) * distance, 0.75, center.y + sin(angle) * distance)
		bot.skin_id = randi_range(0, 8)
		add_child(bot)
		bot.target = player
		bots.append(bot)

func _make_hud() -> void:
	var layer := CanvasLayer.new()
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(layer)

	hud_top = Label.new()
	hud_top.position = Vector2(22, 18)
	hud_top.add_theme_font_size_override("font_size", 20)
	hud_top.add_theme_color_override("font_color", Color(1, 1, 1))
	layer.add_child(hud_top)

	hud_timer = Label.new()
	hud_timer.position = Vector2(0, 20)
	hud_timer.set_anchors_preset(Control.PRESET_CENTER_TOP)
	hud_timer.add_theme_font_size_override("font_size", 28)
	hud_timer.add_theme_color_override("font_color", Color(1.0, 0.94, 0.72))
	layer.add_child(hud_timer)

	health_bar = ProgressBar.new()
	health_bar.position = Vector2(22, 650)
	health_bar.size = Vector2(250, 18)
	health_bar.min_value = 0
	health_bar.max_value = 100
	health_bar.value = 100
	health_bar.show_percentage = false
	layer.add_child(health_bar)

	hud_health = Label.new()
	hud_health.position = Vector2(22, 620)
	hud_health.add_theme_font_size_override("font_size", 18)
	hud_health.add_theme_color_override("font_color", Color(0.70, 1.0, 0.74))
	layer.add_child(hud_health)

	hud_ammo = Label.new()
	hud_ammo.position = Vector2(0, 624)
	hud_ammo.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	hud_ammo.add_theme_font_size_override("font_size", 22)
	hud_ammo.add_theme_color_override("font_color", Color(1, 1, 1))
	hud_ammo.position.x = -285
	layer.add_child(hud_ammo)

	hud_notice = Label.new()
	hud_notice.position = Vector2(0, 680)
	hud_notice.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hud_notice.add_theme_font_size_override("font_size", 17)
	hud_notice.add_theme_color_override("font_color", Color(1.0, 0.88, 0.54))
	layer.add_child(hud_notice)

	# Minimal crosshair: four crisp bars, no post-processing required.
	for offset in [Vector2(-9, -1), Vector2(5, -1), Vector2(-1, -9), Vector2(-1, 5)]:
		var bar := ColorRect.new()
		bar.color = Color(1, 1, 1, 0.92)
		bar.size = Vector2(5, 2) if absf(offset.x) > 0.1 else Vector2(2, 5)
		bar.position = Vector2(640, 360) + offset
		layer.add_child(bar)

	menu_overlay = ColorRect.new()
	menu_overlay.color = Color(0.02, 0.05, 0.10, 0.86)
	menu_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(menu_overlay)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu_overlay.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(560, 400)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.04, 0.09, 0.16, 0.96)
	panel_style.border_color = Color(0.18, 0.72, 0.95, 0.9)
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(12)
	panel_style.content_margin_left = 32
	panel_style.content_margin_right = 32
	panel_style.content_margin_top = 28
	panel_style.content_margin_bottom = 28
	panel.add_theme_stylebox_override("panel", panel_style)
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 15)
	panel.add_child(column)
	menu_title = Label.new()
	menu_title.text = "FORTNITE LITE"
	menu_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_title.add_theme_font_size_override("font_size", 42)
	menu_title.add_theme_color_override("font_color", Color(0.48, 0.84, 1.0))
	column.add_child(menu_title)
	menu_subtitle = Label.new()
	menu_subtitle.text = "7 ILHAS  •  12 RIVAIS  •  BATTLE ROYALE SOLO"
	menu_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_subtitle.add_theme_font_size_override("font_size", 16)
	menu_subtitle.add_theme_color_override("font_color", Color(0.84, 0.9, 1.0))
	column.add_child(menu_subtitle)
	var controls := Label.new()
	controls.text = "WASD mover     SHIFT correr     ESPAÇO pular\nClique atirar     1/2/3 trocar arma     Q construir\nE abrir baú     F1–F9 trocar visual     G emote     ESC pausar"
	controls.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	controls.add_theme_font_size_override("font_size", 15)
	controls.add_theme_color_override("font_color", Color(0.72, 0.8, 0.88))
	column.add_child(controls)
	menu_button = Button.new()
	menu_button.text = "INICIAR PARTIDA"
	menu_button.custom_minimum_size = Vector2(0, 54)
	menu_button.add_theme_font_size_override("font_size", 22)
	menu_button.pressed.connect(_on_menu_button)
	column.add_child(menu_button)
	var footer := Label.new()
	footer.text = "Protótipo original • Recursos CC0 • Meta: 720p / 30 FPS"
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.add_theme_font_size_override("font_size", 13)
	footer.add_theme_color_override("font_color", Color(0.55, 0.65, 0.75))
	column.add_child(footer)

func _on_menu_button() -> void:
	if match_ended:
		get_tree().paused = false
		get_tree().reload_current_scene()
		return
	if match_started and get_tree().paused:
		_resume_match()
	else:
		match_started = true
		menu_overlay.hide()
		get_tree().paused = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		hud_notice.text = "A partida começou! Encontre armas e abra os baús."

func _toggle_pause() -> void:
	if get_tree().paused:
		_resume_match()
	else:
		get_tree().paused = true
		menu_title.text = "PARTIDA PAUSADA"
		menu_subtitle.text = "Sua partida está congelada."
		menu_button.text = "CONTINUAR"
		menu_overlay.show()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _resume_match() -> void:
	menu_overlay.hide()
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _end_match(victory: bool) -> void:
	if match_ended:
		return
	match_ended = true
	get_tree().paused = true
	menu_title.text = "VITÓRIA ROYALE!" if victory else "ELIMINADO"
	menu_subtitle.text = "Você ficou com %d eliminações." % kills
	menu_button.text = "JOGAR NOVAMENTE"
	menu_overlay.show()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _alive_bots() -> int:
	var alive := 0
	for bot in bots:
		if is_instance_valid(bot) and bot.health > 0.0 and not bot.dead:
			alive += 1
	return alive

func _update_hud() -> void:
	if not is_instance_valid(hud_top):
		return
	var minutes := int(match_time) / 60
	var seconds := int(match_time) % 60
	hud_top.text = "ELIMS  %02d     RIVAIS  %02d" % [kills, _alive_bots()]
	hud_timer.text = "%02d:%02d" % [minutes, seconds]
	if is_instance_valid(player):
		health_bar.value = clampf(player.health, 0.0, 100.0)
		hud_health.text = "VIDA  %03d" % int(maxf(0, player.health))
		hud_ammo.text = "%s     %02d / %02d" % [player.weapon_name(), player.ammo, player.reserve_ammo]

func place_build(pos: Vector3) -> void:
	if built >= 50:
		hud_notice.text = "Limite de construções atingido."
		return
	built += 1
	var body := StaticBody3D.new()
	body.name = "PlayerBuild_%02d" % built
	body.position = pos
	if build_kind == 1:
		body.position.y = player.global_position.y + 0.12
	elif build_kind == 2:
		body.position.y = player.global_position.y + 0.8
	body.rotation.y = player.rotation.y
	var mesh := BoxMesh.new()
	var box_size := Vector3(4.0, 3.0, 0.24)
	if build_kind == 1:
		box_size = Vector3(4.0, 0.22, 4.0)
	elif build_kind == 2:
		box_size = Vector3(4.0, 0.24, 4.0)
	mesh.size = box_size
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.69, 0.48, 0.27, 0.92)
	mat.roughness = 0.9
	visual.material_override = mat
	body.add_child(visual)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = box_size
	collision.shape = shape
	body.add_child(collision)
	if build_kind == 2:
		body.rotation.x = deg_to_rad(-26)
	add_child(body)
	play_sfx("build")
	hud_notice.text = "Construção colocada  •  %d/50" % built

func cycle_build_kind() -> void:
	build_kind = (build_kind + 1) % 3
	var names := ["PAREDE", "PISO", "RAMPA"]
	hud_notice.text = "Construção: " + names[build_kind]

func open_chest() -> void:
	var nearest: Node3D = null
	var nearest_distance := 4.2
	for chest in get_tree().get_nodes_in_group("chests"):
		if not is_instance_valid(chest):
			continue
		var distance := player.global_position.distance_to(chest.global_position)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = chest
	if nearest:
		nearest.queue_free()
		player.reserve_ammo += 24
		player.health = minf(100.0, player.health + 14.0)
		player.materials += 15
		play_sfx("chest")
		hud_notice.text = "BAÚ ABERTO  •  +24 munição  +14 vida  +15 materiais"
	else:
		hud_notice.text = "Chegue mais perto de um baú."

func register_kill() -> void:
	kills += 1
	play_sfx("hit")
	hud_notice.text = "ELIMINAÇÃO!  •  %d" % kills

func show_notice(message: String) -> void:
	if is_instance_valid(hud_notice):
		hud_notice.text = message

func spawn_tracer(from: Vector3, to: Vector3, tint: Color = Color(1.0, 0.7, 0.25)) -> void:
	var immediate := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = tint
	mat.no_depth_test = true
	immediate.surface_begin(Mesh.PRIMITIVE_LINES, mat)
	immediate.surface_add_vertex(from)
	immediate.surface_add_vertex(to)
	immediate.surface_end()
	var line := MeshInstance3D.new()
	line.mesh = immediate
	add_child(line)
	get_tree().create_timer(0.075).timeout.connect(line.queue_free)

func play_sfx(kind: String) -> void:
	if not sfx_players.has(kind):
		return
	var audio: AudioStreamPlayer = sfx_players[kind]
	audio.stop()
	audio.play()

func _make_sfx() -> void:
	for kind in ["gun", "chest", "build", "hit", "pickup"]:
		var audio := AudioStreamPlayer.new()
		audio.stream = _synthesize_sfx(kind)
		audio.volume_db = -7.0 if kind == "gun" else -4.0
		add_child(audio)
		sfx_players[kind] = audio

func _synthesize_sfx(kind: String) -> AudioStreamWAV:
	var sample_rate := 22050
	var duration := 0.17
	if kind == "chest": duration = 0.48
	elif kind == "build": duration = 0.22
	elif kind == "hit": duration = 0.12
	elif kind == "pickup": duration = 0.24
	var frames := int(sample_rate * duration)
	var data := PackedByteArray()
	data.resize(frames * 2)
	for i in range(frames):
		var t := float(i) / float(sample_rate)
		var envelope := exp(-t * 18.0)
		var sample := 0.0
		if kind == "gun":
			sample = randf_range(-1.0, 1.0) * exp(-t * 25.0) * 0.58 + sin(TAU * (105.0 - t * 210.0) * t) * envelope * 0.42
		elif kind == "chest":
			var sweep := sin(TAU * (520.0 + t * 1150.0) * t) * exp(-t * 4.3)
			var sparkle := sin(TAU * 1320.0 * t) * exp(-t * 8.0) * 0.27
			sample = (sweep + sparkle) * 0.56
		elif kind == "build":
			sample = (randf_range(-1.0, 1.0) * exp(-t * 28.0) * 0.45) + sin(TAU * 74.0 * t) * exp(-t * 17.0) * 0.45
		elif kind == "hit":
			sample = sin(TAU * (210.0 - t * 500.0) * t) * exp(-t * 22.0) * 0.55
		else:
			sample = sin(TAU * 760.0 * t) * exp(-t * 11.0) * 0.42 + sin(TAU * 1120.0 * t) * exp(-t * 13.0) * 0.24
		var value := int(clampf(sample, -1.0, 1.0) * 32767.0)
		data[i * 2] = value & 0xff
		data[i * 2 + 1] = (value >> 8) & 0xff
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.stereo = false
	stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
	stream.data = data
	return stream
