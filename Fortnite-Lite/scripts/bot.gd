extends CharacterBody3D

var health := 100.0
var dead := false
var speed := 3.1
var think := 0.0
var attack := 0.0
var target: Node3D
var wander := Vector3.ZERO

func _ready():
	add_to_group("bots")
	var mesh = MeshInstance3D.new()
	var capsule = CapsuleMesh.new()
	capsule.radius = 0.46
	capsule.height = 1.8
	mesh.mesh = capsule
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(0.82,randf_range(0.22,0.48),0.18)
	mesh.material_override = mat
	mesh.position.y = 0.9
	add_child(mesh)
	var col = CollisionShape3D.new()
	var shape = CapsuleShape3D.new()
	shape.radius = 0.46
	shape.height = 1.8
	col.shape = shape
	col.position.y = 0.9
	add_child(col)
	var hitbox = Area3D.new()
	hitbox.name = "BotHitbox"
	add_child(hitbox)
	var hs = CollisionShape3D.new()
	var hshape = CapsuleShape3D.new()
	hshape.radius = 0.7
	hshape.height = 2.0
	hs.shape = hshape
	hs.position.y = 1.0
	hitbox.add_child(hs)
	target = get_tree().current_scene.get_node_or_null("Player")
	if target == null:
		var players = get_tree().get_nodes_in_group("player")
		if players.size() > 0: target = players[0]

func _physics_process(delta):
	if dead:
		queue_free()
		return
	think -= delta
	attack -= delta
	if not is_instance_valid(target):
		var candidates = get_tree().get_nodes_in_group("player")
		if candidates.size() > 0: target = candidates[0]
	if think <= 0:
		think = randf_range(0.35,0.8)
		if is_instance_valid(target) and global_position.distance_to(target.global_position) < 34:
			wander = (target.global_position-global_position).normalized()
		else:
			wander = Vector3(randf_range(-1,1),0,randf_range(-1,1)).normalized()
	velocity.x = wander.x*speed
	velocity.z = wander.z*speed
	if not is_on_floor(): velocity.y -= 22*delta
	else: velocity.y = 0
	move_and_slide()
	if is_instance_valid(target) and global_position.distance_to(target.global_position) < 18 and attack <= 0:
		target.health -= 5
		attack = 1.1
