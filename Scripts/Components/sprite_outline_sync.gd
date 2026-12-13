@tool
class_name SpriteOutlineSync
extends Sprite3D

## Sprite3D animasyonlarında (texture / hframes / vframes / frame değişimlerinde)
## outline.gdshader parametrelerini otomatik senkronize eder.
## Per-instance shader uniform'ları (instance_shader_parameters) sayesinde aynı sprite sheet'i
## kullanan tüm birimler TEK paylaşımlı ShaderMaterial kullanır (sıfır materyal kopyalama).

const OUTLINE_SHADER: Shader = preload("res://Shaders/outline.gdshader")
const SILHOUETTE_SHADER: Shader = preload("res://Shaders/occlusion_silhouette.gdshader")

static var _shared_outline_mats: Dictionary = {}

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
			_update_instance_params()

@export_range(0.0, 10.0, 0.1) var outline_width: float = 1.0:
	set(value):
		outline_width = value
		if is_node_ready():
			_update_instance_params()

@export_range(0.0, 1.0, 0.01) var outline_alpha_threshold: float = 0.1:
	set(value):
		outline_alpha_threshold = value
		if is_node_ready():
			_sync_material_assignment()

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
			_update_silhouette_params()

@export var silhouette_outline_color: Color = Color(0.35, 0.85, 1.0, 0.95):
	set(value):
		silhouette_outline_color = value
		if is_node_ready():
			_update_silhouette_params()

var _unique_outline_mat: ShaderMaterial = null
var _silhouette_mat: ShaderMaterial = null
var _flash_tween: Tween = null
var _flash_modifier_val: float = 0.0:
	set(value):
		_flash_modifier_val = value
		set_instance_shader_parameter(&"flash_modifier", value)


func _ready() -> void:
	if not frame_changed.is_connected(sync_outline):
		frame_changed.connect(sync_outline)
	if not texture_changed.is_connected(sync_outline):
		texture_changed.connect(sync_outline)
	set_instance_shader_parameter(&"flash_modifier", 0.0)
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
		_update_instance_params()


func set_outline_width(width: float) -> void:
	outline_width = width
	if is_node_ready():
		_update_instance_params()


func trigger_hit_flash(duration: float = 0.15, flash_col: Color = Color(1.0, 0.15, 0.15, 1.0)) -> void:
	if not outline_enabled:
		return
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()

	set_instance_shader_parameter(&"flash_color", flash_col)
	_flash_modifier_val = 1.0

	_flash_tween = create_tween()
	_flash_tween.tween_property(self, "_flash_modifier_val", 0.0, maxf(0.02, duration)) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


## Darbe eğimi (outline.gdshader impact_skew). pivot_y: yerel uzayda sabit kalacak alt kenar.
func set_impact_skew(skew: float, pivot_y: float) -> void:
	if not outline_enabled:
		return
	set_instance_shader_parameter(&"impact_skew", skew)
	set_instance_shader_parameter(&"skew_pivot_y", pivot_y)


func sync_outline() -> void:
	if not outline_enabled:
		return
	_sync_material_assignment()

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

	set_instance_shader_parameter(&"frame_uv_min", uv_min)
	set_instance_shader_parameter(&"frame_uv_max", uv_max)

	if _silhouette_mat != null:
		if texture != null:
			_silhouette_mat.set_shader_parameter(&"sprite_texture", texture)
		_silhouette_mat.set_shader_parameter(&"frame_uv_min", uv_min)
		_silhouette_mat.set_shader_parameter(&"frame_uv_max", uv_max)

	_update_instance_params()
	_update_silhouette_params()


func _get_billboard_mode_int() -> int:
	if billboard == BaseMaterial3D.BILLBOARD_ENABLED:
		return 1
	if billboard == BaseMaterial3D.BILLBOARD_FIXED_Y:
		return 2
	return 0


func _sync_material_assignment() -> void:
	if not outline_enabled:
		return
	var b_mode: int = _get_billboard_mode_int()

	if occlusion_silhouette_enabled:
		if _unique_outline_mat == null:
			_unique_outline_mat = ShaderMaterial.new()
			_unique_outline_mat.shader = OUTLINE_SHADER
		if texture != null:
			_unique_outline_mat.set_shader_parameter(&"sprite_texture", texture)
		_unique_outline_mat.set_shader_parameter(&"alpha_threshold", outline_alpha_threshold)
		_unique_outline_mat.set_shader_parameter(&"billboard_mode", b_mode)
		if _silhouette_mat != null:
			_unique_outline_mat.render_priority = 0
			_unique_outline_mat.next_pass = _silhouette_mat
		if material_override != _unique_outline_mat:
			material_override = _unique_outline_mat
		return

	var shared: ShaderMaterial = _get_shared_outline_material(texture, outline_alpha_threshold, b_mode)
	if material_override != shared:
		material_override = shared


static func _get_shared_outline_material(tex: Texture2D, alpha_thr: float, b_mode: int) -> ShaderMaterial:
	var tex_id: int = tex.get_rid().get_id() if tex != null else 0
	var key: String = "%d_%.2f_%d" % [tex_id, alpha_thr, b_mode]
	if _shared_outline_mats.has(key):
		return _shared_outline_mats[key] as ShaderMaterial

	var mat := ShaderMaterial.new()
	mat.shader = OUTLINE_SHADER
	if tex != null:
		mat.set_shader_parameter(&"sprite_texture", tex)
	mat.set_shader_parameter(&"alpha_threshold", alpha_thr)
	mat.set_shader_parameter(&"billboard_mode", b_mode)
	_shared_outline_mats[key] = mat
	return mat


func _apply_outline_enabled() -> void:
	if outline_enabled:
		sync_outline()
	else:
		material_override = null


func _apply_silhouette_enabled() -> void:
	if occlusion_silhouette_enabled:
		if _silhouette_mat == null:
			_silhouette_mat = ShaderMaterial.new()
			_silhouette_mat.shader = SILHOUETTE_SHADER
		_silhouette_mat.render_priority = -1
		_sync_material_assignment()
		sync_outline()
	else:
		if _unique_outline_mat != null:
			_unique_outline_mat.next_pass = null
		_sync_material_assignment()


func _update_instance_params() -> void:
	set_instance_shader_parameter(&"outline_color", outline_color)
	set_instance_shader_parameter(&"outline_width", outline_width)


func _update_silhouette_params() -> void:
	if _silhouette_mat == null:
		return
	_silhouette_mat.set_shader_parameter(&"silhouette_color", silhouette_color)
	_silhouette_mat.set_shader_parameter(&"silhouette_outline_color", silhouette_outline_color)
	_silhouette_mat.set_shader_parameter(&"outline_width", outline_width)
	_silhouette_mat.set_shader_parameter(&"alpha_threshold", outline_alpha_threshold)
	_silhouette_mat.set_shader_parameter(&"billboard_mode", _get_billboard_mode_int())
