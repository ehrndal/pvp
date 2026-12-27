class_name ArenaView
extends Node3D
## The visible arena, built from simple shapes around the numbers in ArenaMap.

const SEGMENTS := 32

var _torches: Array[OmniLight3D] = []


func _ready() -> void:
	_add_sky_and_sun()
	var sand := _material(Color(0.74, 0.58, 0.4), 0.05)
	var stone := _material(Color(0.52, 0.48, 0.45), 0.25)
	var dark_stone := _material(Color(0.34, 0.31, 0.31), 0.25)
	var gold := _material(Color(0.8, 0.6, 0.28), 0.3)

	_cylinder(Vector3(0, -0.25, 0), ArenaMap.RADIUS + 1.0, 0.5, sand, 64)
	_ring(6.0, 0.18, dark_stone)
	_ring(ArenaMap.RADIUS - 0.7, 0.35, dark_stone)

	for pillar in ArenaMap.PILLARS:
		var r := ArenaMap.PILLAR_RADIUS
		_cylinder(pillar + Vector3(0, 3, 0), r * 0.88, 6, stone, 20)
		_cylinder(pillar + Vector3(0, 0.3, 0), r, 0.6, dark_stone, 20)
		_cylinder(pillar + Vector3(0, 5.8, 0), r, 0.5, dark_stone, 20)
		_cylinder(pillar + Vector3(0, 4.6, 0), r * 0.91, 0.22, gold, 20)

	_wall(ArenaMap.RADIUS + 0.6, 1.2, 0.0, 4.0, stone)
	_wall(ArenaMap.RADIUS + 0.6, 1.5, 4.0, 0.35, dark_stone)
	for tier in 4:
		_wall(ArenaMap.RADIUS + 2.6 + tier * 2.4, 2.6, 0.0, 4.4 + tier * 1.3,
				stone if tier % 2 else dark_stone)

	for i in 8:
		var angle := TAU * (i + 0.5) / 8
		var out := Vector3(cos(angle), 0, sin(angle))
		_banner(out, Color(0.14, 0.3, 0.6) if out.x < 0 else Color(0.62, 0.13, 0.11), gold)
		var torch_angle := TAU * i / 8
		_torch(Vector3(cos(torch_angle), 0, sin(torch_angle)) * (ArenaMap.RADIUS - 0.3), dark_stone)


func _process(_delta: float) -> void:
	var time := Time.get_ticks_msec() * 0.001
	for i in _torches.size():
		_torches[i].light_energy = 2.4 + sin(time * 9.0 + i * 2.1) * 0.3 + sin(time * 23.0 + i) * 0.2


func _add_sky_and_sun() -> void:
	var sky_look := ProceduralSkyMaterial.new()
	sky_look.sky_top_color = Color(0.2, 0.3, 0.5)
	sky_look.sky_horizon_color = Color(0.93, 0.68, 0.5)
	sky_look.ground_horizon_color = Color(0.7, 0.5, 0.4)
	sky_look.ground_bottom_color = Color(0.25, 0.2, 0.2)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = Sky.new()
	environment.sky.sky_material = sky_look
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.7
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.ssao_enabled = true
	environment.glow_enabled = true
	environment.glow_intensity = 0.5
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -35, 0)
	sun.light_color = Color(1.0, 0.86, 0.68)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 70
	sun.shadow_normal_bias = 3.0
	add_child(sun)


func _material(color: Color, contrast: float) -> StandardMaterial3D:
	var noise := FastNoiseLite.new()
	noise.frequency = 0.02
	noise.fractal_octaves = 5
	var ramp := Gradient.new()
	ramp.set_color(0, color.darkened(0.12 + contrast))
	ramp.set_color(1, color.lightened(0.12))
	var texture := NoiseTexture2D.new()
	texture.seamless = true
	texture.width = 256
	texture.height = 256
	texture.noise = noise
	texture.color_ramp = ramp
	texture.generate_mipmaps = true
	var material := StandardMaterial3D.new()
	material.albedo_texture = texture
	material.roughness = 0.95
	material.uv1_triplanar = true
	material.uv1_world_triplanar = true
	material.uv1_scale = Vector3.ONE * 0.22
	return material


func _mesh(mesh: Mesh, at: Vector3, material: Material, parent: Node3D = self) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	node.material_override = material
	parent.add_child(node)
	return node


func _cylinder(at: Vector3, radius: float, height: float, material: Material, sides: int) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = sides
	_mesh(mesh, at, material)


func _ring(radius: float, width: float, material: Material) -> void:
	var mesh := TorusMesh.new()
	mesh.inner_radius = radius - width
	mesh.outer_radius = radius
	mesh.rings = 96
	_mesh(mesh, Vector3.ZERO, material).scale.y = 0.15


func _wall(radius: float, depth: float, bottom: float, height: float, material: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(depth, height, TAU * (radius + depth) / SEGMENTS + 0.05)
	for i in SEGMENTS:
		var angle := TAU * i / SEGMENTS
		var at := Vector3(cos(angle) * radius, bottom + height / 2, sin(angle) * radius)
		_mesh(mesh, at, material).rotation.y = -angle


func _banner(out: Vector3, color: Color, trim: Material) -> void:
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = color
	cloth.roughness = 0.9
	var holder := Node3D.new()
	holder.position = out * (ArenaMap.RADIUS - 0.12)
	holder.rotation.y = atan2(-out.x, -out.z)
	add_child(holder)
	var box := BoxMesh.new()
	box.size = Vector3(1.7, 2.9, 0.06)
	_mesh(box, Vector3(0, 2.35, 0), cloth, holder)
	var bar := BoxMesh.new()
	bar.size = Vector3(2.0, 0.14, 0.14)
	_mesh(bar, Vector3(0, 3.85, 0), trim, holder)
	var gem := BoxMesh.new()
	gem.size = Vector3(0.6, 0.6, 0.08)
	_mesh(gem, Vector3(0, 2.6, 0.02), trim, holder).rotation.z = PI / 4


func _torch(at: Vector3, stand: Material) -> void:
	var bowl := CylinderMesh.new()
	bowl.top_radius = 0.38
	bowl.bottom_radius = 0.14
	bowl.height = 0.4
	_mesh(bowl, at + Vector3(0, 2.3, 0), stand)
	var pole := CylinderMesh.new()
	pole.top_radius = 0.09
	pole.bottom_radius = 0.14
	pole.height = 2.2
	_mesh(pole, at + Vector3(0, 1.1, 0), stand)
	var fire := StandardMaterial3D.new()
	fire.albedo_color = Color(1.0, 0.55, 0.15)
	fire.emission_enabled = true
	fire.emission = Color(1.0, 0.45, 0.1)
	fire.emission_energy_multiplier = 3.0
	var flame := SphereMesh.new()
	flame.radius = 0.24
	flame.height = 0.8
	_mesh(flame, at + Vector3(0, 2.75, 0), fire).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var light := OmniLight3D.new()
	light.position = at * 0.96 + Vector3(0, 2.9, 0)
	light.light_color = Color(1.0, 0.6, 0.3)
	light.omni_range = 8.0
	add_child(light)
	_torches.append(light)
