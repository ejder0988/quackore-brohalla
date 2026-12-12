@tool
class_name SpriteOutlineSync
extends Sprite3D

## Sprite3D animasyonlarında (texture / hframes / vframes / frame değişimlerinde)
## outline.gdshader parametrelerini otomatik senkronize eder.
## Her örnek için bağımsız ShaderMaterial kopyası kullanarak oyuncu ve düşmanların
## farklı outline renkleri ve farklı animasyon kareleriyle sorunsuz çalışmasını sağlar.

const OUTLINE_SHADER: Shader = preload("res://Shaders/outline.gdshader")
const SILHOUETTE_SHADER: Shader = preload("res://Shaders/occlusion_silhouette.gdshader")

@export_group("Outline")
@export var outline_enabled: bool = true:
	set(value):
		outline_enabled = value
		if is_node_ready():
			_apply_outline_enabled()

@export var outline_color: Color = Color(0.0, 0.0, 0.0, 1.0):
	set(value):
		outline_color = value
		if is_node_ready():
			_update_shader_params()

@export_range(0.0, 10.0, 0.1) var outline_width: float = 1.0:
	set(value):
		outline_width = value
		if is_node_ready():
			_update_shader_params()

@export_range(0.0, 1.0, 0.01) var outline_alpha_threshold: float = 0.1:
	set(value):
		outline_alpha_threshold = value
		if is_node_ready():
			_update_shader_params()

@export_group("Occlusion Silhouette")
@export var occlusion_silhouette_enabled: bool = false:
	set(value):
		occlusion_silhouette_enabled = value
		if is_node_ready():
			_apply_silhouette_enabled()

@export var silhouette_color: Color = Color(0.08, 0.14, 0.22, 0.45):
	set(value):
		silhouette_color = value
		if is_node_ready():
			_update_shader_params()

@export var silhouette_outline_color: Color = Color(0.35, 0.85, 1.0, 0.95):
	set(value):
		silhouette_outline_color = value
		if is_node_ready():
			_update_shader_params()

var _outline_mat: ShaderMaterial = null
var _silhouette_mat: ShaderMaterial = null
var _flash_tween: Tween = null


func _ready() -> void:
	if not frame_changed.is_connected(sync_outline):
		frame_changed.connect(sync_outline)
	if not texture_changed.is_connected(sync_outline):
		texture_changed.connect(sync_outline)
	_ensure_unique_outline_material()
	_apply_outline_enabled()
	_apply_silhouette_enabled()
	sync_outline()


func set_occlusion_silhouette(enabled: bool, fill_color: Color = silhouette_color, border_color: Color = silhouette_outline_color) -> void:
	occlusion_silhouette_enabled = enabled
	silhouette_color = fill_color
	silhouette_outline_color = border_color
	if is_node_ready():
		_apply_silhouette_enabled()
		sync_outline()


func set_outline_color(color: Color) -> void:
	outline_color = color
	if is_node_ready():
		_update_shader_params()


func set_outline_width(width: float) -> void:
	outline_width = width
	if is_node_ready():
		_update_shader_params()


func trigger_hit_flash(duration: float = 0.15, flash_col: Color = Color(1.0, 0.15, 0.15, 1.0)) -> void:
	var mat: ShaderMaterial = _ensure_unique_outline_material()
	if mat == null:
		return

	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()

	mat.set_shader_parameter(&"flash_color", flash_col)
	mat.set_shader_parameter(&"flash_modifier", 1.0)

	_flash_tween = create_tween()
	_flash_tween.tween_property(mat, "shader_parameter/flash_modifier", 0.0, maxf(0.02, duration)) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func sync_outline() -> void:
	if not outline_enabled:
		return
	var mat: ShaderMaterial = _ensure_unique_outline_material()
	if mat == null:
		return

	if texture != null:
		mat.set_shader_parameter(&"sprite_texture", texture)

	var uv_min := Vector2.ZERO
	var uv_max := Vector2.ONE
	if region_enabled and texture != null and texture.get_width() > 0 and texture.get_height() > 0:
		var tex_w: float = float(texture.get_width())
		var tex_h: float = float(texture.get_height())
		var reg_min := Vector2(region_rect.position.x / tex_w, region_rect.position.y / tex_h)
		var reg_size := Vector2(region_rect.size.x / tex_w, region_rect.size.y / tex_h)
		var hf_reg: int = maxi(1, hframes)
		var vf_reg: int = maxi(1, vframes)
		var clamped_reg_frame: int = clampi(frame, 0, hf_reg * vf_reg - 1)
		var col_reg: int = clamped_reg_frame % hf_reg
		var row_reg: int = clamped_reg_frame / hf_reg
		uv_min = reg_min + Vector2(reg_size.x * (float(col_reg) / float(hf_reg)), reg_size.y * (float(row_reg) / float(vf_reg)))
		uv_max = reg_min + Vector2(reg_size.x * (float(col_reg + 1) / float(hf_reg)), reg_size.y * (float(row_reg + 1) / float(vf_reg)))
	else:
		var hf: int = maxi(1, hframes)
		var vf: int = maxi(1, vframes)
		var clamped_frame: int = clampi(frame, 0, hf * vf - 1)
		var col: int = clamped_frame % hf
		var row: int = clamped_frame / hf
		uv_min = Vector2(float(col) / float(hf), float(row) / float(vf))
		uv_max = Vector2(float(col + 1) / float(hf), float(row + 1) / float(vf))

	mat.set_shader_parameter(&"frame_uv_min", uv_min)
	mat.set_shader_parameter(&"frame_uv_max", uv_max)

	if _silhouette_mat != null:
		if texture != null:
			_silhouette_mat.set_shader_parameter(&"sprite_texture", texture)
		_silhouette_mat.set_shader_parameter(&"frame_uv_min", uv_min)
		_silhouette_mat.set_shader_parameter(&"frame_uv_max", uv_max)

	_update_shader_params()


func _ensure_unique_outline_material() -> ShaderMaterial:
	if _outline_mat != null and material_override == _outline_mat:
		return _outline_mat

	if material_override is ShaderMaterial:
		var existing: ShaderMaterial = material_override as ShaderMaterial
		if existing.shader == OUTLINE_SHADER:
			# Her karakterin kendi texture/frame/renk verisini tutması için örneğe özel kopya al
			if not Engine.is_editor_hint() or not existing.resource_local_to_scene:
				_outline_mat = existing.duplicate() as ShaderMaterial
				_outline_mat.resource_local_to_scene = true
				material_override = _outline_mat
			else:
				_outline_mat = existing
			return _outline_mat

	_outline_mat = ShaderMaterial.new()
	_outline_mat.resource_local_to_scene = true
	_outline_mat.shader = OUTLINE_SHADER
	if outline_enabled:
		material_override = _outline_mat
	return _outline_mat


func _apply_outline_enabled() -> void:
	if outline_enabled:
		var mat: ShaderMaterial = _ensure_unique_outline_material()
		material_override = mat
		sync_outline()
	else:
		if _outline_mat != null and material_override == _outline_mat:
			material_override = null


func _apply_silhouette_enabled() -> void:
	var mat: ShaderMaterial = _ensure_unique_outline_material()
	if mat == null:
		return
	if occlusion_silhouette_enabled:
		if _silhouette_mat == null:
			_silhouette_mat = ShaderMaterial.new()
			_silhouette_mat.resource_local_to_scene = true
			_silhouette_mat.shader = SILHOUETTE_SHADER
		_silhouette_mat.render_priority = -1
		mat.render_priority = 0
		mat.next_pass = _silhouette_mat
		sync_outline()
	else:
		if mat.next_pass == _silhouette_mat:
			mat.next_pass = null


func _update_shader_params() -> void:
	if _outline_mat == null:
		return
	_outline_mat.set_shader_parameter(&"outline_color", outline_color)
	_outline_mat.set_shader_parameter(&"outline_width", outline_width)
	_outline_mat.set_shader_parameter(&"alpha_threshold", outline_alpha_threshold)
	var b_mode: int = 0
	if billboard == BaseMaterial3D.BILLBOARD_ENABLED:
		b_mode = 1
	elif billboard == BaseMaterial3D.BILLBOARD_FIXED_Y:
		b_mode = 2
	_outline_mat.set_shader_parameter(&"billboard_mode", b_mode)

	if _silhouette_mat != null:
		_silhouette_mat.set_shader_parameter(&"silhouette_color", silhouette_color)
		_silhouette_mat.set_shader_parameter(&"silhouette_outline_color", silhouette_outline_color)
		_silhouette_mat.set_shader_parameter(&"outline_width", outline_width)
		_silhouette_mat.set_shader_parameter(&"alpha_threshold", outline_alpha_threshold)
		_silhouette_mat.set_shader_parameter(&"billboard_mode", b_mode)
