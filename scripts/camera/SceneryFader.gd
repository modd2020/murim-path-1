extends RefCounted
## Fades one mesh by swapping in see-through copies of its materials, then restores the originals.
## GeometryInstance3D.transparency has no effect in the Compatibility renderer, so alpha goes on the material.
## Custom shaders must expose a `fade_alpha` uniform (1 = solid) and use it for ALPHA.

const SHADER_PARAMETER := &"fade_alpha"

var opacity: float = 1.0

var _mesh: MeshInstance3D
var _original_overrides: Array[Material] = []
var _copies: Array[Material] = []


func _init(mesh: MeshInstance3D) -> void:
	_mesh = mesh


func set_opacity(value: float) -> void:
	opacity = clampf(value, 0.0, 1.0)
	if opacity >= 1.0:
		restore()
		return
	if _copies.is_empty():
		_swap_in_copies()
	for copy: Material in _copies:
		if copy is BaseMaterial3D:
			var base := copy as BaseMaterial3D
			base.albedo_color.a = opacity
		elif copy is ShaderMaterial:
			(copy as ShaderMaterial).set_shader_parameter(SHADER_PARAMETER, opacity)


func restore() -> void:
	opacity = 1.0
	if is_instance_valid(_mesh):
		for surface: int in _original_overrides.size():
			_mesh.set_surface_override_material(surface, _original_overrides[surface])
	_original_overrides.clear()
	_copies.clear()


func _swap_in_copies() -> void:
	for surface: int in _mesh.get_surface_override_material_count():
		var source := _mesh.get_active_material(surface)
		var copy: Material = source.duplicate() if source != null else StandardMaterial3D.new()
		if copy is BaseMaterial3D:
			(copy as BaseMaterial3D).transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		copy.render_priority = -1  # behind every sprite, so the hidden unit stays fully readable
		_original_overrides.append(_mesh.get_surface_override_material(surface))
		_copies.append(copy)
		_mesh.set_surface_override_material(surface, copy)
