class_name FighterView
extends Node3D
## One fighter on screen: a figure made of simple shapes, moved by code.

const TEAM_COLORS: Array[Color] = [Color(0.2, 0.42, 0.85), Color(0.8, 0.2, 0.16)]
const HEAD_HEIGHT := 2.35

var info: Dictionary = {}
## Set for your own fighter, so that steering feels immediate.
var use_local_yaw := false
var local_yaw := 0.0

var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _stride := 0.0
var _dead := false
var _swing := 1.0  # 0 to 1 through a sword swing
var _flash := 0.0
var _cloth := StandardMaterial3D.new()
var _ring_look := StandardMaterial3D.new()

var _body := Node3D.new()
var _left_leg: Node3D
var _right_leg: Node3D
var _left_arm: Node3D
var _right_arm: Node3D
var _stars := Node3D.new()
var _ring := MeshInstance3D.new()


func setup(first: Dictionary) -> void:
	info = first
	_from = first["position"]
	_to = _from
	position = _from
	rotation.y = first["yaw"]
	_build(TEAM_COLORS[first["team"]])


func update_from(new_info: Dictionary) -> void:
	info = new_info
	_from = _to
	_to = new_info["position"]


## Where the fighter is this frame, between the last two server updates.
func position_now() -> Vector3:
	return _from.lerp(_to, Engine.get_physics_interpolation_fraction())


func swing() -> void:
	_swing = 0.0


func flash(color: Color) -> void:
	_flash = 1.0
	_cloth.emission = color


func show_ring(on: bool) -> void:
	_ring.visible = on


func _process(delta: float) -> void:
	position = position_now()
	var stunned: bool = info["stun"] > 0.0
	if use_local_yaw and not stunned:
		rotation.y = local_yaw
	else:
		rotation.y = lerp_angle(rotation.y, info["yaw"], 1.0 - exp(-20.0 * delta))

	_flash = move_toward(_flash, 0.0, delta * 5.0)
	_cloth.emission_energy_multiplier = _flash * 1.5

	if info["health"] <= 0 and not _dead:
		_dead = true
		_stars.hide()
		show_ring(false)
		var fall := create_tween().set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		fall.tween_property(_body, "rotation:x", PI / 2, 0.8)
		fall.parallel().tween_property(_body, "position:y", 0.25, 0.8)
	if _dead:
		return

	var velocity: Vector3 = info["velocity"]
	var along := velocity.rotated(Vector3.UP, -rotation.y)
	var speed := Vector2(velocity.x, velocity.z).length()
	_stride += minf(speed, 12.0) * delta * 1.7 * (-1.0 if along.z > 0.5 else 1.0)
	var reach := clampf(speed / 7.0, 0.0, 1.0) * 0.75
	var step := sin(_stride) * reach
	if position.y > 0.05:
		step = 0.5
	_left_leg.rotation.x = step
	_right_leg.rotation.x = -step
	_body.position.y = absf(cos(_stride)) * 0.07 * reach
	_body.rotation.x = lerpf(_body.rotation.x, -0.45 if speed > 12.0 else -0.1 * reach, 0.2)

	var left := -step * 0.6
	var right := 0.35 + step * 0.5
	var twist := 0.0
	if _swing < 1.0:
		_swing = minf(_swing + delta * 3.2, 1.0)
		# Lift quickly, then cut down and settle.
		right = lerpf(0.35, 2.7, _swing / 0.3) if _swing < 0.3 \
				else lerpf(2.7, 0.2, ease((_swing - 0.3) / 0.7, 0.3))
		twist = sin(_swing * PI) * -0.5
	elif not (info["cast"] as Dictionary).is_empty():
		var wave := sin(Time.get_ticks_msec() * 0.012) * 0.15
		left = 1.4 + wave
		right = 1.2 - wave
	elif stunned:
		left = 0.0
		right = 0.0
		_body.rotation.z = sin(Time.get_ticks_msec() * 0.006) * 0.08
	if not stunned:
		_body.rotation.z = 0.0
	_left_arm.rotation.x = left
	_right_arm.rotation.x = right
	_body.rotation.y = twist

	_stars.visible = stunned
	_stars.rotation.y += delta * 5.0


func _build(color: Color) -> void:
	_cloth.albedo_color = color
	_cloth.roughness = 0.8
	_cloth.emission_enabled = true
	_cloth.emission_energy_multiplier = 0.0
	var steel := _look(Color(0.62, 0.64, 0.68), 0.7, 0.35)
	var dark := _look(Color(0.16, 0.15, 0.18), 0.1, 0.8)
	var skin := _look(Color(0.8, 0.6, 0.46), 0.0, 0.8)
	var gold := _look(Color(0.85, 0.65, 0.3), 0.6, 0.4)
	add_child(_body)

	_box(_body, Vector3(0.62, 0.66, 0.36), Vector3(0, 1.32, 0), _cloth)
	_box(_body, Vector3(0.5, 0.42, 0.42), Vector3(0, 1.42, 0), steel)
	_box(_body, Vector3(0.64, 0.12, 0.4), Vector3(0, 0.98, 0), gold)
	_box(_body, Vector3(0.56, 0.95, 0.05), Vector3(0, 1.1, 0.25), _cloth).rotation.x = -0.12
	_ball(_body, 0.2, Vector3(0, 1.84, 0), skin)
	_ball(_body, 0.235, Vector3(0, 1.9, 0.02), steel)
	_box(_body, Vector3(0.3, 0.05, 0.1), Vector3(0, 1.86, -0.18), dark)
	_box(_body, Vector3(0.06, 0.2, 0.42), Vector3(0, 2.13, 0.03), _cloth)

	_left_leg = _pivot(Vector3(-0.17, 0.95, 0))
	_right_leg = _pivot(Vector3(0.17, 0.95, 0))
	for leg: Node3D in [_left_leg, _right_leg]:
		_box(leg, Vector3(0.24, 0.5, 0.26), Vector3(0, -0.25, 0), dark)
		_box(leg, Vector3(0.26, 0.46, 0.3), Vector3(0, -0.7, -0.02), steel)
	_left_arm = _pivot(Vector3(-0.42, 1.55, 0))
	_right_arm = _pivot(Vector3(0.42, 1.55, 0))
	for arm: Node3D in [_left_arm, _right_arm]:
		_ball(arm, 0.21, Vector3(0, 0.02, 0), steel)
		_box(arm, Vector3(0.18, 0.62, 0.2), Vector3(0, -0.32, 0), dark)
		_ball(arm, 0.11, Vector3(0, -0.66, 0), skin)
	var shield := _box(_left_arm, Vector3(0.08, 0.8, 0.62), Vector3(-0.17, -0.45, -0.05), _cloth)
	_box(shield, Vector3(0.05, 0.3, 0.3), Vector3(-0.05, 0, 0), gold).rotation.x = PI / 4
	_box(_right_arm, Vector3(0.05, 0.1, 1.15), Vector3(0, -0.66, -0.72), steel)
	_box(_right_arm, Vector3(0.09, 0.32, 0.07), Vector3(0, -0.66, -0.17), gold)

	_stars.position.y = 2.35
	add_child(_stars)
	var star := _look(Color(1.0, 0.85, 0.3), 0.0, 1.0)
	star.emission_enabled = true
	star.emission = Color(1.0, 0.8, 0.2)
	for i in 4:
		var angle := TAU * i / 4
		_box(_stars, Vector3.ONE * 0.12, Vector3(cos(angle), 0, sin(angle)) * 0.42, star)

	var circle := TorusMesh.new()
	circle.inner_radius = 0.82
	circle.outer_radius = 0.95
	_ring_look.albedo_color = color.lightened(0.2)
	_ring_look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring.mesh = circle
	_ring.material_override = _ring_look
	_ring.position.y = 0.04
	_ring.scale.y = 0.2
	_ring.visible = false
	add_child(_ring)


func _look(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = roughness
	return material


func _pivot(at: Vector3) -> Node3D:
	var node := Node3D.new()
	node.position = at
	_body.add_child(node)
	return node


func _box(parent: Node3D, size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _part(parent, mesh, at, material)


func _ball(parent: Node3D, radius: float, at: Vector3, material: Material) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2
	return _part(parent, mesh, at, material)


func _part(parent: Node3D, mesh: Mesh, at: Vector3, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	node.material_override = material
	parent.add_child(node)
	return node
