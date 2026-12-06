class_name DioramaController
extends Node3D
## Owns the cozy voxel island, sky/ocean, drifting clouds, board deck and the
## pastel lighting / SSAO setup.

const ISLAND_MODEL_PATH: String = "res://assets/models/island_diorama.glb"
const ISLAND_WIDTH: float = 9.2
const ISLAND_ROOT_Y: float = 0.5
const OCEAN_Y: float = -1.55

@onready var world_environment: WorldEnvironment = get_parent().get_node_or_null("WorldEnvironment") as WorldEnvironment
@onready var sun: DirectionalLight3D = get_parent().get_node_or_null("Sun") as DirectionalLight3D

var _island_root: Node3D
var _cloud_orbit: Node3D
var _clouds: Array[Node3D] = []
var _cloud_phases: Array[float] = []
var _blades: Node3D
var _time: float = 0.0


func _ready() -> void:
	_build_environment()
	_build_ocean_and_deck()
	_build_island()
	_build_clouds()


func _process(delta: float) -> void:
	_time += delta
	if _cloud_orbit != null:
		_cloud_orbit.rotation.y += delta * 0.045
	for index: int in _clouds.size():
		var cloud: Node3D = _clouds[index]
		cloud.position.y = cloud.get_meta("base_y", 4.0) + sin(_time * 0.55 + _cloud_phases[index]) * 0.16
	if _blades != null:
		_blades.rotation.z += delta * 0.7


func _build_environment() -> void:
	if world_environment == null:
		return
	var environment := Environment.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("#6fcbd6")
	sky_material.sky_horizon_color = Color("#f6dfb8")
	sky_material.sky_curve = 0.18
	sky_material.ground_bottom_color = Color("#2f8089")
	sky_material.ground_horizon_color = Color("#a9ddd0")
	sky_material.sun_angle_max = 20.0
	sky_material.sun_curve = 0.18
	var sky := Sky.new()
	sky.sky_material = sky_material
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#ffe8c6")
	environment.ambient_light_energy = 0.5
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	environment.ssao_enabled = true
	environment.ssao_radius = 0.8
	environment.ssao_intensity = 1.5
	environment.ssao_power = 1.35
	environment.ssao_detail = 0.7
	environment.ssao_light_affect = 0.15
	world_environment.environment = environment
	if sun != null:
		sun.light_energy = 0.85
		sun.light_color = Color("#fff0d4")


func _build_ocean_and_deck() -> void:
	var ocean := MeshInstance3D.new()
	ocean.name = "Ocean"
	var plane := PlaneMesh.new()
	plane.size = Vector2(44.0, 44.0)
	ocean.mesh = plane
	var water := StandardMaterial3D.new()
	water.albedo_color = Color("#57c6c9")
	water.roughness = 0.2
	water.metallic = 0.1
	water.emission_enabled = true
	water.emission = Color("#2c9aa4")
	water.emission_energy_multiplier = 0.08
	ocean.material_override = water
	ocean.position.y = OCEAN_Y
	ocean.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ocean)

	var shadow_disc := MeshInstance3D.new()
	shadow_disc.name = "IslandShadow"
	var shadow_mesh := CylinderMesh.new()
	shadow_mesh.top_radius = 4.95
	shadow_mesh.bottom_radius = 4.95
	shadow_mesh.height = 0.012
	shadow_mesh.radial_segments = 48
	shadow_mesh.rings = 1
	shadow_disc.mesh = shadow_mesh
	var shadow_material := StandardMaterial3D.new()
	shadow_material.albedo_color = Color(0.08, 0.35, 0.38, 0.18)
	shadow_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shadow_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shadow_disc.material_override = shadow_material
	shadow_disc.position.y = OCEAN_Y + 0.012
	shadow_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shadow_disc)

	var foam := MeshInstance3D.new()
	foam.name = "Foam"
	var ring := TorusMesh.new()
	ring.inner_radius = 4.18
	ring.outer_radius = 4.55
	ring.rings = 64
	ring.ring_segments = 6
	foam.mesh = ring
	var foam_material := StandardMaterial3D.new()
	foam_material.albedo_color = Color("#d5f5ed")
	foam_material.roughness = 0.65
	foam_material.emission_enabled = true
	foam_material.emission = Color("#bdf3e9")
	foam_material.emission_energy_multiplier = 0.14
	foam.material_override = foam_material
	foam.position.y = OCEAN_Y + 0.03
	foam.scale = Vector3(1.0, 0.18, 1.0)
	foam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(foam)

	# The 5x5 board gets a visible wooden/sand deck so it reads as a plaza
	# carved into the central pond instead of floating above the mesh.
	var deck_base := MeshInstance3D.new()
	deck_base.name = "BoardDeckBase"
	var base_mesh := BoxMesh.new()
	base_mesh.size = Vector3(3.9, 0.3, 3.9)
	deck_base.mesh = base_mesh
	deck_base.material_override = _material(Color("#9b6d4c"), 0.95)
	deck_base.position.y = -0.11
	add_child(deck_base)

	var deck_top := MeshInstance3D.new()
	deck_top.name = "BoardDeckTop"
	var top_mesh := BoxMesh.new()
	top_mesh.size = Vector3(3.78, 0.08, 3.78)
	deck_top.mesh = top_mesh
	deck_top.material_override = _material(Color("#e5c78f"), 1.0)
	deck_top.position.y = 0.0
	add_child(deck_top)


func _build_island() -> void:
	_island_root = Node3D.new()
	_island_root.name = "IslandVisual"
	add_child(_island_root)
	if ResourceLoader.exists(ISLAND_MODEL_PATH):
		var packed: PackedScene = load(ISLAND_MODEL_PATH) as PackedScene
		if packed != null:
			var model: Node3D = packed.instantiate() as Node3D
			if model != null:
				_island_root.add_child(model)
				_fit_model(model)
				_apply_island_material(model)
				return
	_build_fallback_island()


func _fit_model(model: Node3D) -> void:
	var raw: AABB = _combined_aabb(model)
	if raw.size == Vector3.ZERO:
		return
	var longest: float = maxf(raw.size.x, raw.size.z)
	model.scale = Vector3.ONE * (ISLAND_WIDTH / longest)
	var fitted: AABB = _combined_aabb(model)
	var center: Vector3 = fitted.get_center()
	model.position.x -= center.x
	model.position.z -= center.z
	model.position.y += ISLAND_ROOT_Y - 0.002
	model.rotation_degrees.y = 0.0


func _apply_island_material(model: Node3D) -> void:
	var vertex_material := StandardMaterial3D.new()
	vertex_material.albedo_color = Color.WHITE
	vertex_material.vertex_color_use_as_albedo = true
	vertex_material.roughness = 0.88
	vertex_material.cull_mode = BaseMaterial3D.CULL_DISABLED

	var mint_fallback := StandardMaterial3D.new()
	mint_fallback.albedo_color = Color("#8ED99B")
	mint_fallback.roughness = 0.85
	mint_fallback.cull_mode = BaseMaterial3D.CULL_DISABLED

	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.material_override == null and mesh_instance.mesh != null:
			var source: Material = mesh_instance.mesh.surface_get_material(0)
			if source != null and source is StandardMaterial3D:
				var duplicated := (source as StandardMaterial3D).duplicate() as StandardMaterial3D
				duplicated.albedo_color = Color.WHITE
				duplicated.vertex_color_use_as_albedo = true
				duplicated.roughness = 0.88
				duplicated.cull_mode = BaseMaterial3D.CULL_DISABLED
				mesh_instance.material_override = duplicated
				continue
			mesh_instance.material_override = mint_fallback
			continue
		mesh_instance.material_override = vertex_material


func _build_fallback_island() -> void:
	# A compact procedural hill + windmill used only when the GLB / USDZ
	# conversion is unavailable. It keeps the game playable and on-theme.
	var hill := MeshInstance3D.new()
	hill.name = "FallbackHill"
	var hill_mesh := CylinderMesh.new()
	hill_mesh.top_radius = 4.4
	hill_mesh.bottom_radius = 4.8
	hill_mesh.height = 1.2
	hill_mesh.radial_segments = 32
	hill.mesh = hill_mesh
	hill.material_override = _material(Color("#8ED99B"), 0.9)
	hill.position.y = -0.55
	_island_root.add_child(hill)

	var hilltop := MeshInstance3D.new()
	var top_mesh := CylinderMesh.new()
	top_mesh.top_radius = 3.4
	top_mesh.bottom_radius = 4.2
	top_mesh.height = 0.4
	top_mesh.radial_segments = 32
	hilltop.mesh = top_mesh
	hilltop.material_override = _material(Color("#7bc98b"), 1.0)
	hilltop.position = Vector3(-0.3, 0.35, -1.3)
	_island_root.add_child(hilltop)

	var tower := MeshInstance3D.new()
	var tower_mesh := BoxMesh.new()
	tower_mesh.size = Vector3(0.8, 2.6, 0.8)
	tower.mesh = tower_mesh
	tower.material_override = _material(Color("#f3e6c9"), 0.95)
	tower.position = Vector3(-1.0, 1.7, -1.7)
	_island_root.add_child(tower)

	var roof := MeshInstance3D.new()
	var roof_mesh := PrismMesh.new()
	roof_mesh.size = Vector3(1.4, 0.9, 1.4)
	roof.mesh = roof_mesh
	roof.material_override = _material(Color("#a98bdd"), 0.9)
	roof.position = Vector3(-1.0, 3.45, -1.7)
	roof.rotation_degrees.y = 45.0
	_island_root.add_child(roof)

	var blade_pivot := Node3D.new()
	blade_pivot.name = "FallbackBlades"
	blade_pivot.position = Vector3(-1.0, 2.45, -1.28)
	_island_root.add_child(blade_pivot)
	for i: int in 4:
		var blade := MeshInstance3D.new()
		var blade_mesh := BoxMesh.new()
		blade_mesh.size = Vector3(0.13, 1.1, 0.08)
		blade.mesh = blade_mesh
		blade.material_override = _material(Color("#fff4db"), 0.9)
		blade.position = Vector3(0, 0.55, 0)
		var arm := Node3D.new()
		arm.rotation_degrees.z = float(i) * 90.0
		arm.add_child(blade)
		blade_pivot.add_child(arm)
	_blades = blade_pivot

	for i: int in 5:
		var angle: float = float(i) * TAU / 5.0
		var tree := Node3D.new()
		tree.position = Vector3(cos(angle) * 3.1, 0.45, sin(angle) * 3.1)
		_island_root.add_child(tree)
		var trunk := MeshInstance3D.new()
		var trunk_mesh := BoxMesh.new()
		trunk_mesh.size = Vector3(0.22, 1.0, 0.22)
		trunk.mesh = trunk_mesh
		trunk.material_override = _material(Color("#9a6a48"), 1.0)
		trunk.position.y = 0.5
		tree.add_child(trunk)
		var leaves := MeshInstance3D.new()
		var leaves_mesh := BoxMesh.new()
		leaves_mesh.size = Vector3(1.1, 1.0, 1.1)
		leaves.mesh = leaves_mesh
		leaves.material_override = _material(Color("#79c987"), 0.9)
		leaves.position.y = 1.45
		tree.add_child(leaves)


func _build_clouds() -> void:
	_cloud_orbit = Node3D.new()
	_cloud_orbit.name = "CloudOrbit"
	add_child(_cloud_orbit)
	var cloud_material := StandardMaterial3D.new()
	cloud_material.albedo_color = Color("#fdf7ea")
	cloud_material.roughness = 1.0
	cloud_material.emission_enabled = true
	cloud_material.emission = Color("#fff7e9")
	cloud_material.emission_energy_multiplier = 0.18
	for i: int in 4:
		var cloud := Node3D.new()
		var angle: float = float(i) * TAU / 4.0 + 0.35
		var radius: float = 2.35 + 0.18 * float(i % 2)
		cloud.position = Vector3(cos(angle) * radius, 4.1 + 0.35 * float(i % 3), sin(angle) * radius)
		cloud.set_meta("base_y", cloud.position.y)
		_cloud_orbit.add_child(cloud)
		for block: int in 4:
			var piece := MeshInstance3D.new()
			var cube := BoxMesh.new()
			var width: float = 0.42 + 0.15 * float(block % 2)
			cube.size = Vector3(width, 0.28, 0.34 + 0.08 * float(i % 2))
			piece.mesh = cube
			piece.material_override = cloud_material
			piece.position = Vector3(
				float(block % 2) * 0.34 - 0.16,
				float(block / 2) * 0.18,
				-0.12 * float(block)
			)
			piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			cloud.add_child(piece)
		_clouds.append(cloud)
		_cloud_phases.append(float(i) * 1.4)


func _material(color: Color, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	return material


func _combined_aabb(root: Node, parent_transform: Transform3D = Transform3D.IDENTITY) -> AABB:
	var result := AABB()
	var has_bounds := false
	var transform := parent_transform
	if root is Node3D:
		transform = parent_transform * (root as Node3D).transform
	if root is MeshInstance3D:
		var mesh_instance := root as MeshInstance3D
		if mesh_instance.mesh != null:
			result = transform * mesh_instance.mesh.get_aabb()
			has_bounds = true
	for child: Node in root.get_children():
		var child_box: AABB = _combined_aabb(child, transform)
		if child_box.size == Vector3.ZERO:
			continue
		result = result.merge(child_box) if has_bounds else child_box
		has_bounds = true
	return result
