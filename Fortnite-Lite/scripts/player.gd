extends CharacterBody3D

var speed := 8.0
var health := 100.0
var ammo := 90
var gravity := 22.0
var camera_pivot: Node3D
var camera: Camera3D
var shot_cooldown := 0.0
var build_cooldown := 0.0

func _ready():
	add_to_group("player")
	var capsule = CapsuleMesh.new()
	capsule.radius = 0.48
	capsule.height = 1.9
	var visual = MeshInstance3D.new()
	visual.mesh = capsule
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(0.12,0.52,0.92)
	visual.material_override = mat
	visual.position.y = 1.0
	add_child(visual)
	var shape = CollisionShape3D.new()
	var cs = CapsuleShape3D.new()
	cs.radius = 0.48
	cs.height = 1.9
	shape.shape = cs
	shape.position.y = 1.0
	add_child(shape)
	camera_pivot = Node3D.new()
	camera_pivot.position.y = 1.55
	add_child(camera_pivot)
	camera = Camera3D.new()
	camera.position = Vector3(0,2.2,6.8)
	camera.rotation.x = deg_to_rad(-12)
	camera.current = true
	camera.fov = 75
	camera_pivot.add_child(camera)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _unhandled_input(event):
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * 0.003)
		camera_pivot.rotate_x(-event.relative.y * 0.003)
		camera_pivot.rotation.x = clampf(camera_pivot.rotation.x,deg_to_rad(-55),deg_to_rad(35))
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _physics_process(delta):
	shot_cooldown = maxf(0,shot_cooldown-delta)
	build_cooldown = maxf(0,build_cooldown-delta)
	if not is_on_floor(): velocity.y -= gravity*delta
	else: velocity.y = 0
	if Input.is_action_just_pressed("jump") and is_on_floor(): velocity.y = 8.5
	var input = Input.get_vector("move_left","move_right","move_forward","move_back")
	var direction = (transform.basis * Vector3(input.x,0,input.y)).normalized()
	velocity.x = direction.x*speed
	velocity.z = direction.z*speed
	move_and_slide()
	if Input.is_action_pressed("fire") and shot_cooldown <= 0:
		_shoot()
		shot_cooldown = 0.22
	if Input.is_action_just_pressed("build") and build_cooldown <= 0:
		get_parent().place_build(global_position - transform.basis.z*3.2)
		build_cooldown = 0.4
	if Input.is_key_pressed(KEY_E):
		get_parent().open_chest()

func _shoot():
	if ammo <= 0: return
	ammo -= 1
	var from = camera.global_position
	var to = from - camera.global_transform.basis.z*90
	var query = PhysicsRayQueryParameters3D.create(from,to)
	query.exclude = [get_rid()]
	var hit = get_world_3d().direct_space_state.intersect_ray(query)
	if hit and hit.collider.is_in_group("bots"):
		hit.collider.health -= 34
		if hit.collider.health <= 0 and not hit.collider.dead:
			hit.collider.dead = true
			get_parent().register_kill()
