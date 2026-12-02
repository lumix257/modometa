extends CharacterBody3D

const HUMANOID_SCRIPT := preload("res://scripts/humanoid.gd")
const SKIN_TINTS := [
	Color(1.0, 1.0, 1.0), Color(0.72, 0.92, 1.0), Color(1.0, 0.78, 0.64),
	Color(0.75, 1.0, 0.76), Color(1.0, 0.92, 0.58), Color(0.88, 0.78, 1.0),
	Color(0.58, 0.82, 1.0), Color(1.0, 0.64, 0.68), Color(0.82, 0.86, 0.92)
]
const WEAPON_NAMES := ["RIFLE", "SHOTGUN", "SMG"]
const WEAPON_DAMAGE := [34.0, 78.0, 17.0]
const WEAPON_INTERVAL := [0.19, 0.72, 0.085]
const WEAPON_RANGE := [105.0, 48.0, 74.0]

var speed := 8.0
var health := 100.0
var shield := 0.0
var in_bus := true
var gliding := false
var glider_root: Node3D
var ammo := 30
var reserve_ammo := 90
var magazine_capacity := 30
var reload_timer := 0.0
var attack_anim_timer := 0.0
var materials := 60
var gravity := 22.0
var skin_id := 0
var weapon_index := 0
var camera_pivot: Node3D
var camera: Camera3D
var model_root: Node3D
var animation_player: AnimationPlayer
var weapon_root: Node3D
var shot_cooldown := 0.0
var build_cooldown := 0.0
var emote_timer := 0.0
var emote_index := -1
var emote_phase := 0.0
var is_crouching := false
var is_aiming := false

func _ready() -> void:
	add_to_group("player")
	_make_collision()
	_make_camera()
	_make_weapon()
	set_skin(skin_id)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func begin_glide(drop_position: Vector3) -> void:
	in_bus = false
	gliding = true
	global_position = drop_position
	velocity = Vector3(0, -3.0, 0)
	_make_glider()

func _make_glider() -> void:
	if is_instance_valid(glider_root):
		glider_root.queue_free()
	glider_root = Node3D.new()
	glider_root.name = "Glider"
	glider_root.position = Vector3(0, 2.75, 0)
	add_child(glider_root)
	var canopy := MeshInstance3D.new()
	var canopy_mesh := SphereMesh.new()
	canopy_mesh.radius = 2.0
	canopy_mesh.height = 0.85
	canopy_mesh.radial_segments = 12
	canopy_mesh.rings = 5
	canopy.mesh = canopy_mesh
	canopy.scale = Vector3(1.0, 0.36, 0.82)
	var canopy_mat := StandardMaterial3D.new()
	canopy_mat.albedo_color = Color("#e74b35")
	canopy_mat.roughness = 0.8
	canopy.material_override = canopy_mat
	glider_root.add_child(canopy)
	var center := MeshInstance3D.new()
	var center_mesh := BoxMesh.new()
	center_mesh.size = Vector3(0.34, 0.72, 0.34)
	center.mesh = center_mesh
	center.position.y = -0.42
	var center_mat := StandardMaterial3D.new()
	center_mat.albedo_color = Color("#f1c84b")
	center.material_override = center_mat
	glider_root.add_child(center)
	for side in [-1.0, 1.0]:
		var cable := MeshInstance3D.new()
		var cable_mesh := CylinderMesh.new()
		cable_mesh.top_radius = 0.025
		cable_mesh.bottom_radius = 0.025
		cable_mesh.height = 2.1
		cable.mesh = cable_mesh
		cable.position = Vector3(side * 0.85, -1.0, 0)
		cable.rotation.z = side * 0.38
		var cable_mat := StandardMaterial3D.new()
		cable_mat.albedo_color = Color("#30343a")
		cable.material_override = cable_mat
		glider_root.add_child(cable)

func _make_collision() -> void:
	var collision := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.42
	shape.height = 1.85
	collision.shape = shape
	collision.position.y = 0.93
	add_child(collision)

func _make_camera() -> void:
	camera_pivot = Node3D.new()
	camera_pivot.position.y = 1.48
	add_child(camera_pivot)
	camera = Camera3D.new()
	camera.position = Vector3(0, 2.15, 6.8)
	camera.rotation.x = deg_to_rad(-13.0)
	camera.fov = 73.0
	camera.current = true
	camera_pivot.add_child(camera)

func _make_weapon() -> void:
	weapon_root = Node3D.new()
	weapon_root.position = Vector3(0.43, 1.18, -0.62)
	weapon_root.rotation_degrees = Vector3(-3, 4, 0)
	add_child(weapon_root)
	var gun_body := MeshInstance3D.new()
	var body_mesh := BoxMesh.new()
	body_mesh.size = Vector3(0.18, 0.18, 0.82)
	gun_body.mesh = body_mesh
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.095, 0.12, 0.15)
	metal.metallic = 0.48
	metal.roughness = 0.42
	gun_body.material_override = metal
	gun_body.position = Vector3(0, 0, -0.12)
	weapon_root.add_child(gun_body)
	var barrel := MeshInstance3D.new()
	var barrel_mesh := CylinderMesh.new()
	barrel_mesh.top_radius = 0.035
	barrel_mesh.bottom_radius = 0.035
	barrel_mesh.height = 0.48
	barrel.mesh = barrel_mesh
	barrel.rotation.x = deg_to_rad(90)
	barrel.position = Vector3(0, 0.02, -0.62)
	barrel.material_override = metal
	weapon_root.add_child(barrel)
	var grip := MeshInstance3D.new()
	var grip_mesh := BoxMesh.new()
	grip_mesh.size = Vector3(0.13, 0.28, 0.15)
	grip.mesh = grip_mesh
	grip.position = Vector3(0, -0.18, 0.05)
	grip.material_override = metal
	weapon_root.add_child(grip)
	var accent := MeshInstance3D.new()
	var accent_mesh := BoxMesh.new()
	accent_mesh.size = Vector3(0.185, 0.055, 0.22)
	accent.mesh = accent_mesh
	accent.position = Vector3(0, 0.105, -0.15)
	var accent_mat := StandardMaterial3D.new()
	accent_mat.albedo_color = Color(0.95, 0.54, 0.14)
	accent.material_override = accent_mat
	weapon_root.add_child(accent)

func set_skin(index: int) -> void:
	skin_id = clampi(index, 0, 8)
	if is_instance_valid(model_root):
		model_root.queue_free()
		model_root = null
	animation_player = null
	model_root = Node3D.new()
	model_root.name = "ClassicRecruit"
	model_root.set_script(HUMANOID_SCRIPT)
	add_child(model_root)
	if model_root.has_method("set_skin"):
		model_root.set_skin(skin_id)
	if get_parent() and get_parent().has_method("show_notice"):
		get_parent().show_notice("Visual clássico %d/9 equipado" % (skin_id + 1))

func _tint_model() -> void:
	var tint: Color = SKIN_TINTS[skin_id]
	for item in model_root.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := item as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		for surface in range(mesh_instance.mesh.get_surface_count()):
			var original := mesh_instance.get_active_material(surface)
			if original is StandardMaterial3D:
				var material := original.duplicate() as StandardMaterial3D
				material.albedo_color = material.albedo_color * tint
				mesh_instance.set_surface_override_material(surface, material)

func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found := _find_animation_player(child)
		if found:
			return found
	return null

func _play_animation(mode: String) -> void:
	if is_instance_valid(model_root) and model_root.has_method("set_motion"):
		model_root.set_motion(mode)

func _make_fallback_character() -> void:
	var visual := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.43
	capsule.height = 1.85
	visual.mesh = capsule
	var material := StandardMaterial3D.new()
	material.albedo_color = SKIN_TINTS[skin_id]
	visual.material_override = material
	visual.position.y = 0.93
	add_child(visual)
	model_root = visual

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * 0.003)
		camera_pivot.rotate_x(-event.relative.y * 0.0026)
		camera_pivot.rotation.x = clampf(camera_pivot.rotation.x, deg_to_rad(-50), deg_to_rad(28))
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			is_aiming = event.pressed
		elif event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if event is InputEventKey and event.pressed and not event.echo:
		if in_bus and event.keycode == KEY_SPACE:
			get_parent().drop_player_from_bus()
			return
		if event.keycode == KEY_1: _select_weapon(0)
		elif event.keycode == KEY_2: _select_weapon(1)
		elif event.keycode == KEY_3: _select_weapon(2)
		elif event.keycode == KEY_G: _play_emote()
		elif event.keycode == KEY_R: _reload()
		elif event.keycode == KEY_Z: get_parent().cycle_build_kind()

func _physics_process(delta: float) -> void:
	shot_cooldown = maxf(0.0, shot_cooldown - delta)
	build_cooldown = maxf(0.0, build_cooldown - delta)
	emote_timer = maxf(0.0, emote_timer - delta)
	reload_timer = maxf(0.0, reload_timer - delta)
	attack_anim_timer = maxf(0.0, attack_anim_timer - delta)
	if in_bus:
		velocity = Vector3.ZERO
		return
	if reload_timer == 0.0 and ammo < magazine_capacity and reserve_ammo > 0:
		var needed: int = magazine_capacity - ammo
		var loaded: int = mini(needed, reserve_ammo)
		ammo += loaded
		reserve_ammo -= loaded
		get_parent().show_notice("Recarregado  •  %d no pente" % ammo)
	if not is_on_floor():
		if gliding:
			velocity.y = maxf(velocity.y - 3.2 * delta, -6.0)
		else:
			velocity.y -= gravity * delta
	else:
		velocity.y = 0.0
		if gliding:
			gliding = false
			if is_instance_valid(glider_root):
				glider_root.queue_free()
				glider_root = null
			get_parent().show_notice("POUSOU! Encontre armas e sobreviva.")
	if Input.is_action_just_pressed("jump") and is_on_floor() and emote_timer <= 0.0:
		velocity.y = 8.4
		gliding = false
		if is_instance_valid(glider_root):
			glider_root.queue_free()
			glider_root = null
		_play_animation("jump")
	var input_vector := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := (transform.basis * Vector3(input_vector.x, 0, input_vector.y)).normalized()
	var sprinting := Input.is_key_pressed(KEY_SHIFT) and input_vector.length() > 0.1
	is_crouching = Input.is_key_pressed(KEY_CTRL)
	var move_speed := speed
	if sprinting: move_speed *= 1.42
	if is_crouching: move_speed *= 0.48
	if is_aiming: move_speed *= 0.72
	if emote_timer > 0.0:
		move_speed = 0.0
		velocity.x = move_toward(velocity.x, 0.0, speed * 8.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, speed * 8.0 * delta)
	else:
		velocity.x = direction.x * move_speed
		velocity.z = direction.z * move_speed
	move_and_slide()
	camera.fov = lerpf(camera.fov, 56.0 if is_aiming else 73.0, delta * 9.0)
	camera_pivot.position.y = lerpf(camera_pivot.position.y, 1.18 if is_crouching else 1.48, delta * 10.0)
	_update_animation(input_vector.length() > 0.1, sprinting, delta)

	if Input.is_action_pressed("fire") and shot_cooldown <= 0.0 and emote_timer <= 0.0 and reload_timer <= 0.0:
		_shoot()
		shot_cooldown = WEAPON_INTERVAL[weapon_index]
	if Input.is_action_just_pressed("build") and build_cooldown <= 0.0:
		if materials >= 10:
			materials -= 10
			get_parent().place_build(global_position - transform.basis.z * 3.2 + Vector3(0, 1.5, 0))
			build_cooldown = 0.35
		else:
			get_parent().show_notice("Materiais insuficientes. Abra baús para conseguir mais.")
	if Input.is_action_just_pressed("interact"):
		if not get_parent().collect_nearby_loot():
			get_parent().open_chest()
	if global_position.y < -12.0:
		health -= 35.0
		global_position = Vector3(0, 4.0, 0)
		gliding = false
		if is_instance_valid(glider_root):
			glider_root.queue_free()
			glider_root = null

func _update_animation(moving: bool, sprinting: bool, delta: float) -> void:
	if emote_timer > 0.0:
		emote_phase += delta
		if is_instance_valid(model_root):
			model_root.position.y = sin(emote_phase * 8.0) * 0.13
			if emote_index == 0:
				model_root.rotation.y = sin(emote_phase * 3.0) * 0.75
			elif emote_index == 1:
				model_root.rotation.y += delta * 2.8
			else:
				model_root.rotation.z = sin(emote_phase * 6.0) * 0.28
		_play_animation("emote%d" % emote_index)
		return
	if attack_anim_timer > 0.0:
		_play_animation("attack")
		return
	if is_instance_valid(model_root):
		model_root.position.y = move_toward(model_root.position.y, 0.0, delta * 1.8)
		model_root.rotation.z = move_toward(model_root.rotation.z, 0.0, delta * 2.0)
		model_root.rotation.y = move_toward(model_root.rotation.y, 0.0, delta * 2.0)
	if moving:
		_play_animation("run" if sprinting else "walk")
	else:
		_play_animation("idle")

func _play_emote() -> void:
	emote_index = (emote_index + 1) % 3
	emote_timer = 4.5
	emote_phase = 0.0
	if is_instance_valid(model_root):
		model_root.position.y = 0.0
		model_root.rotation = Vector3.ZERO
	_play_animation("emote%d" % emote_index)
	get_parent().show_notice(["EMOTE: COMEMORAÇÃO", "EMOTE: SAUDAÇÃO", "EMOTE: ARREMESSO"][emote_index])

func _reload() -> void:
	if reload_timer > 0.0 or ammo >= magazine_capacity or reserve_ammo <= 0:
		return
	reload_timer = 1.15
	_play_animation("reload")
	get_parent().show_notice("Recarregando...")

func _select_weapon(index: int) -> void:
	weapon_index = clampi(index, 0, 2)
	get_parent().show_notice("Arma equipada: " + weapon_name())

func weapon_name() -> String:
	return WEAPON_NAMES[weapon_index]

func _shoot() -> void:
	if ammo <= 0:
		_reload()
		return
	ammo -= 1
	attack_anim_timer = 0.22
	var origin := camera.global_position
	var direction := -camera.global_transform.basis.z
	var target_point: Vector3 = origin + direction * WEAPON_RANGE[weapon_index]
	var query := PhysicsRayQueryParameters3D.create(origin, target_point)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit:
		target_point = hit.position
		if hit.collider.is_in_group("bots") and not hit.collider.dead:
			var damage: float = WEAPON_DAMAGE[weapon_index]
			if weapon_index == 1:
				damage *= randf_range(0.78, 1.16)
			hit.collider.take_damage(damage)
	get_parent().spawn_tracer(origin, target_point)
	get_parent().play_sfx("gun")
	var old_pos := weapon_root.position
	var tween := create_tween()
	tween.tween_property(weapon_root, "position", old_pos + Vector3(0, 0, 0.13), 0.035)
	tween.tween_property(weapon_root, "position", old_pos, 0.09)
