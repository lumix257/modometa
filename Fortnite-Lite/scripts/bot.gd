extends CharacterBody3D

const CHARACTER_SCENES := [
	"res://assets/char_knight.glb",
	"res://assets/char_barbarian.glb",
	"res://assets/char_mage.glb",
	"res://assets/char_rogue.glb",
	"res://assets/char_rogue_hooded.glb"
]
const SKIN_TINTS := [
	Color(1.0, 1.0, 1.0), Color(0.72, 0.92, 1.0), Color(1.0, 0.78, 0.64),
	Color(0.75, 1.0, 0.76), Color(1.0, 0.92, 0.58), Color(0.88, 0.78, 1.0),
	Color(0.58, 0.82, 1.0), Color(1.0, 0.64, 0.68), Color(0.82, 0.86, 0.92)
]

var health := 100.0
var dead := false
var skin_id := 0
var speed := 3.7
var think_timer := 0.0
var attack_timer := 0.0
var death_timer := 2.0
var target: Variant
var wander_direction := Vector3.ZERO
var model_root: Node3D
var animation_player: AnimationPlayer
var strafe_side := 1.0
var mood := 0

func _ready() -> void:
	add_to_group("bots")
	_make_collision()
	_build_character()
	if not is_instance_valid(target):
		var players := get_tree().get_nodes_in_group("player")
		if players.size() > 0:
			target = players[0]
	_choose_wander()

func _make_collision() -> void:
	var shape_node := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.42
	capsule.height = 1.85
	shape_node.shape = capsule
	shape_node.position.y = 0.93
	add_child(shape_node)

func _build_character() -> void:
	var path: String = CHARACTER_SCENES[skin_id % CHARACTER_SCENES.size()]
	var packed := load(path) as PackedScene
	if packed:
		model_root = packed.instantiate() as Node3D
	if model_root:
		model_root.name = "BotVisual"
		model_root.scale = Vector3.ONE * 0.96
		add_child(model_root)
		_tint_model()
		animation_player = _find_animation_player(model_root)
		_play_animation("idle")
	else:
		var visual := MeshInstance3D.new()
		var capsule_mesh := CapsuleMesh.new()
		capsule_mesh.radius = 0.42
		capsule_mesh.height = 1.85
		visual.mesh = capsule_mesh
		var mat := StandardMaterial3D.new()
		mat.albedo_color = SKIN_TINTS[skin_id]
		visual.material_override = mat
		visual.position.y = 0.93
		add_child(visual)
		model_root = visual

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
	if not is_instance_valid(animation_player):
		return
	var tags: Array[String] = []
	match mode:
		"idle": tags = ["idle", "stand"]
		"walk": tags = ["walk"]
		"run": tags = ["run", "sprint"]
		"attack": tags = ["attack", "slash", "shoot"]
		"death": tags = ["death", "die"]
	for animation_name in animation_player.get_animation_list():
		var key := animation_name.to_lower()
		for tag in tags:
			if key.contains(tag):
				if animation_player.current_animation != animation_name:
					animation_player.play(animation_name)
				return

func _physics_process(delta: float) -> void:
	if dead:
		death_timer -= delta
		if death_timer <= 0.0:
			queue_free()
		return
	if not is_instance_valid(target):
		var players := get_tree().get_nodes_in_group("player")
		if players.size() > 0:
			target = players[0]
	think_timer -= delta
	attack_timer = maxf(0.0, attack_timer - delta)
	if think_timer <= 0.0:
		think_timer = randf_range(0.40, 0.72)
		mood = randi_range(0, 4)
		if not is_instance_valid(target) or global_position.distance_to(target.global_position) > 42.0:
			_choose_wander()
		else:
			strafe_side = -1.0 if randf() < 0.5 else 1.0

	var direction := Vector3.ZERO
	var target_distance := 999.0
	if is_instance_valid(target):
		var offset: Vector3 = target.global_position - global_position
		offset.y = 0.0
		target_distance = offset.length()
		if target_distance < 145.0:
			var toward: Vector3 = offset.normalized()
			if target_distance > 14.0:
				direction = toward
			elif target_distance < 7.0:
				direction = -toward * 0.45 + Vector3(-toward.z, 0, toward.x) * strafe_side
			else:
				direction = Vector3(-toward.z, 0, toward.x) * strafe_side * 0.8
			if target_distance < 20.0 and attack_timer <= 0.0:
				_attack_target()
				attack_timer = randf_range(1.0, 1.55)
		else:
			direction = wander_direction
	else:
		direction = wander_direction

	if direction.length() > 0.05:
		direction = direction.normalized()
		velocity.x = move_toward(velocity.x, direction.x * speed, delta * 12.0)
		velocity.z = move_toward(velocity.z, direction.z * speed, delta * 12.0)
		var face_point := global_position + direction
		look_at(Vector3(face_point.x, global_position.y, face_point.z), Vector3.UP)
		_play_animation("run" if target_distance < 43.0 else "walk")
	else:
		velocity.x = move_toward(velocity.x, 0.0, delta * 10.0)
		velocity.z = move_toward(velocity.z, 0.0, delta * 10.0)
		_play_animation("idle")

	if global_position.y < -10.0:
		global_position = target.global_position + Vector3(randf_range(-16.0, 16.0), 4.0, randf_range(-16.0, 16.0)) if is_instance_valid(target) else Vector3.ZERO
		velocity = Vector3.ZERO
	if not is_on_floor():
		velocity.y -= 22.0 * delta
	else:
		velocity.y = 0.0
	move_and_slide()

func _choose_wander() -> void:
	var angle := randf() * TAU
	wander_direction = Vector3(cos(angle), 0, sin(angle))

func _attack_target() -> void:
	if not is_instance_valid(target) or target.health <= 0.0:
		return
	var origin := global_position + Vector3(0, 1.25, 0)
	var destination: Vector3 = target.global_position + Vector3(0, 1.1, 0)
	var query := PhysicsRayQueryParameters3D.create(origin, destination)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit and hit.collider == target:
		target.health = maxf(0.0, target.health - randf_range(4.0, 6.5))
		if get_parent().has_method("spawn_tracer"):
			get_parent().spawn_tracer(origin, destination, Color(1.0, 0.30, 0.20))
		if get_parent().has_method("play_sfx"):
			get_parent().play_sfx("hit")

func take_damage(amount: float) -> void:
	if dead:
		return
	health -= amount
	if health <= 0.0:
		health = 0.0
		dead = true
		death_timer = 2.1
		collision_layer = 0
		collision_mask = 0
		for item in get_children():
			if item is CollisionShape3D:
				item.disabled = true
		_play_animation("death")
		if is_instance_valid(model_root):
			model_root.rotation.z = deg_to_rad(70.0)
		if get_parent().has_method("register_kill"):
			get_parent().register_kill()
