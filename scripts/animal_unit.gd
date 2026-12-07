class_name AnimalUnit
extends Node3D
## Visual controller for one cube pet. All juice lives here; GridLogic never
## knows about tweens, meshes or the scene tree.

signal landed

const TARGET_SIZE: float = 0.58
const FALL_FROM_Y: float = 3.0
const FALL_DURATION: float = 0.15
const SQUASH_DURATION: float = 0.08
const RECOVER_DURATION: float = 0.20

@onready var model_root: Node3D = $ModelRoot
@onready var fallback_cube: MeshInstance3D = $ModelRoot/FallbackCube

var tier: int = 0

var _configured: bool = false
var _model_path: String = ""
var _fallback_color: Color = Color.WHITE
var _fallback_material: StandardMaterial3D
var _idle_tween: Tween
var _micro_tween: Tween
var _highlight_tween: Tween
var _busy: bool = false
var _is_ghost: bool = false


func _ready() -> void:
	_fallback_material = StandardMaterial3D.new()
	_fallback_material.albedo_color = _fallback_color
	_fallback_material.roughness = 0.75
	_fallback_material.metallic = 0.0
	_fallback_material.metallic_specular = 0.2
	_fallback_material.emission_enabled = true
	_fallback_material.emission = _fallback_color.darkened(0.12)
	_fallback_material.emission_energy_multiplier = 0.22
	fallback_cube.material_override = _fallback_material
	if _configured:
		_apply_visual()


func setup(p_tier: int, p_model_path: String, p_fallback_color: Color) -> void:
	tier = p_tier
	_model_path = p_model_path
	_fallback_color = p_fallback_color
	_configured = true
	if _fallback_material != null:
		_fallback_material.albedo_color = _fallback_color
		_fallback_material.emission = _fallback_color.darkened(0.12)
	if is_node_ready():
		_apply_visual()


func _apply_visual() -> void:
	if fallback_cube == null:
		return
	for child: Node in model_root.get_children():
		if child != fallback_cube:
			child.queue_free()
	fallback_cube.visible = true

	if _model_path.is_empty() or not ResourceLoader.exists(_model_path):
		return
	var packed: PackedScene = load(_model_path) as PackedScene
	if packed == null:
		return
	var instance: Node3D = packed.instantiate() as Node3D
	if instance == null:
		return

	var container := Node3D.new()
	container.name = "KenneyModel"
	container.rotation_degrees.y = 18.0
	model_root.add_child(container)
	container.add_child(instance)

	var raw_bounds: AABB = _combined_aabb(container)
	if raw_bounds.size == Vector3.ZERO:
		container.queue_free()
		return
	var longest: float = maxf(raw_bounds.size.x, maxf(raw_bounds.size.y, raw_bounds.size.z))
	if longest <= 0.0001:
		return
	container.scale = Vector3.ONE * (TARGET_SIZE / longest)

	var fitted_bounds: AABB = _combined_aabb(container)
	var center: Vector3 = fitted_bounds.get_center()
	container.position.x -= center.x
	container.position.z -= center.z
	container.position.y -= fitted_bounds.position.y
	fallback_cube.visible = false
	_tune_model_materials(instance)


func _tune_model_materials(root: Node) -> void:
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		for surface: int in mesh_instance.mesh.get_surface_count():
			var material: Material = mesh_instance.mesh.surface_get_material(surface)
			if material is StandardMaterial3D:
				var standard := material as StandardMaterial3D
				standard.roughness = 0.75
				standard.metallic = 0.0
				standard.metallic_specular = 0.2


func _combined_aabb(root: Node) -> AABB:
	return _node_aabb(root, Transform3D.IDENTITY)


func _node_aabb(node: Node, parent_transform: Transform3D) -> AABB:
	var result: AABB = AABB()
	var has_bounds: bool = false
	var transform: Transform3D = parent_transform
	if node is Node3D:
		transform = parent_transform * (node as Node3D).transform
	if node is MeshInstance3D:
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh != null:
			result = transform * mesh_instance.mesh.get_aabb()
			has_bounds = true
	for child: Node in node.get_children():
		var child_box: AABB = _node_aabb(child, transform)
		if child_box.size == Vector3.ZERO:
			continue
		if has_bounds:
			result = result.merge(child_box)
		else:
			result = child_box
			has_bounds = true
	return result


func animate_drop(from_y: float = FALL_FROM_Y) -> void:
	_busy = true
	_stop_idle()
	scale = Vector3.ONE
	rotation = Vector3.ZERO
	var target_y: float = position.y
	position.y = from_y
	var tween: Tween = create_tween()
	tween.tween_property(self, "position:y", target_y, FALL_DURATION) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tween.finished
	await animate_land()
	_busy = false
	start_idle()
	landed.emit()


func animate_land() -> void:
	scale = Vector3.ONE
	var squash: Tween = create_tween()
	squash.tween_property(self, "scale", Vector3(1.3, 0.6, 1.3), SQUASH_DURATION) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	squash.tween_property(self, "scale", Vector3.ONE, RECOVER_DURATION) \
		.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	await squash.finished


func animate_pop_in() -> void:
	_busy = true
	_stop_idle()
	scale = Vector3(0.05, 0.05, 0.05)
	var tween: Tween = create_tween()
	tween.tween_property(self, "scale", Vector3(1.18, 1.18, 1.18), 0.12) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "scale", Vector3.ONE, 0.16) \
		.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	await tween.finished
	_busy = false
	start_idle()


func animate_merge_to(target_global: Vector3) -> void:
	_busy = true
	_stop_idle()
	var tween: Tween = create_tween().set_parallel(true)
	tween.tween_property(self, "global_position", target_global, 0.15) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tween.tween_property(self, "scale", Vector3(0.08, 0.08, 0.08), 0.15) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(self, "rotation:y", rotation.y + TAU * 0.7, 0.15) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tween.finished


func animate_fly_away(delay: float = 0.0) -> void:
	_busy = true
	_stop_idle()
	if delay > 0.0:
		await get_tree().create_timer(delay).timeout
	var tween: Tween = create_tween().set_parallel(true)
	var target: Vector3 = global_position + Vector3(randf_range(-0.6, 0.6), 7.0, randf_range(-0.6, 0.6))
	tween.tween_property(self, "global_position", target, 0.65) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tween.tween_property(self, "scale", Vector3(0.01, 0.01, 0.01), 0.55) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(self, "rotation:y", rotation.y + TAU * 1.5, 0.65)
	await tween.finished


func start_idle() -> void:
	if _busy or _is_ghost or _idle_tween != null:
		return
	_idle_tween = create_tween().set_loops()
	var base_y: float = model_root.position.y
	_idle_tween.tween_property(model_root, "position:y", base_y + 0.028, 0.85) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_idle_tween.tween_property(model_root, "position:y", base_y, 0.85) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func is_busy() -> bool:
	return _busy


func set_ghost(enabled: bool) -> void:
	_is_ghost = enabled
	if enabled:
		_busy = false
		_stop_idle()
		scale = Vector3.ONE
		for child: Node in find_children("*", "MeshInstance3D", true, false):
			var mesh_instance := child as MeshInstance3D
			mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var source: Material = mesh_instance.material_override
			if source == null and mesh_instance.mesh != null:
				source = mesh_instance.mesh.surface_get_material(0)
			var ghost_material := StandardMaterial3D.new()
			if source is StandardMaterial3D:
				ghost_material = (source as StandardMaterial3D).duplicate() as StandardMaterial3D
			ghost_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			ghost_material.albedo_color = Color(
				ghost_material.albedo_color.r,
				ghost_material.albedo_color.g,
				ghost_material.albedo_color.b,
				0.45
			)
			ghost_material.emission_enabled = true
			ghost_material.emission = Color("#fff6d6")
			ghost_material.emission_energy_multiplier = 0.12
			mesh_instance.material_override = ghost_material


func set_merge_highlight(enabled: bool) -> void:
	if _highlight_tween != null:
		_highlight_tween.kill()
		_highlight_tween = null
	model_root.scale = Vector3.ONE
	if enabled and not _busy and not _is_ghost:
		_highlight_tween = create_tween().set_loops()
		_highlight_tween.tween_property(model_root, "scale", Vector3(1.07, 1.07, 1.07), 0.34) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_highlight_tween.tween_property(model_root, "scale", Vector3.ONE, 0.34) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func play_idle_micro() -> void:
	if _busy or _is_ghost or not is_inside_tree():
		return
	if _micro_tween != null and _micro_tween.is_running():
		return
	_micro_tween = create_tween()
	if randf() < 0.55:
		var base_y: float = position.y
		_micro_tween.tween_property(self, "position:y", base_y + 0.14, 0.13) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_micro_tween.tween_property(self, "position:y", base_y, 0.18) \
			.set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	else:
		var angle: float = deg_to_rad(15.0 if randf() < 0.5 else -15.0)
		_micro_tween.tween_property(model_root, "rotation:y", angle, 0.22) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_micro_tween.tween_interval(0.16)
		_micro_tween.tween_property(model_root, "rotation:y", 0.0, 0.28) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _stop_idle() -> void:
	if _idle_tween != null:
		_idle_tween.kill()
		_idle_tween = null
		model_root.position.y = 0.0
