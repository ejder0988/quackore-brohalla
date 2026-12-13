class_name CombatVFXPool
extends Node3D
## Yakın dövüş vuruş VFX havuzu: piksel yumruk izi (smear/hilal), yönlü kıvılcım konisi ve
## temas noktasında keskin beyaz piksel yıldız.
##
## Tüm düğümler, mesh'ler, materyaller ve prosedürel dokular _ready() anında BİR KEZ oluşturulur;
## vuruş başına hiçbir Node / Mesh / Material üretilmez. Aktif efekt yoksa _process kapalıdır.
## Smear ve yıldız süreleri gerçek (ölçeksiz) zamanla ilerler; hit-stop sırasında
## Engine.time_scale düşse bile ne takılı kalır ne de erken kaybolur.
##
## Sahneye elle bir CombatVFXPool düğümü eklenirse ayarları Inspector'dan düzenlenebilir;
## eklenmezse ilk vuruşta current_scene altına varsayılan ayarlarla otomatik oluşturulur.

@export_group("Yumruk İzi (Smear)")
## Smear'in toplam görünür kalma süresi (gerçek zaman, saniye).
@export_range(0.02, 0.3, 0.005) var smear_duration: float = 0.07
## Gövde merkezine (CharacterBody3D orijini) göre yükseklik. Orijin yerden ~0.46 yukarıdadır → ~0.6 bel hizası.
@export var smear_height_offset: float = 0.14
## Smear uzunluğu = attack_range * bu katsayı (yayın dış ucu gerçek vuruş menziline denk gelir).
@export_range(0.2, 1.5, 0.01) var smear_range_fill: float = 0.82
## Smear başlangıcının karakter merkezinden ileri kaydırması (metre).
@export var smear_forward_offset: float = 0.08
## Süre boyunca facing_dir yönünde ileri kayma (metre).
@export var smear_forward_drift: float = 0.16
## Açılım ölçeği: başlangıç → bitiş.
@export var smear_scale_start: float = 0.78
@export var smear_scale_end: float = 1.12
## Yayın yarım açısı (derece). Varsayılan saldırı yayı 110° → 55°.
@export_range(15.0, 85.0, 1.0) var smear_half_arc_degrees: float = 55.0
## 0 = tamamen yatay. Pozitif değer yayın ön kenarını kameraya doğru hafif kaldırır.
@export_range(-30.0, 30.0, 0.5) var smear_tilt_degrees: float = 0.0
## Hilalin uzunluk boyunca piksel sayısı (genişlik bunun 2 katı). Düşük = daha iri piksel.
@export_range(6.0, 48.0, 1.0) var smear_pixel_grid: float = 16.0
@export var smear_pool_size: int = 16

@export_group("Kıvılcım Konisi")
## Koni yarım açısı (derece).
@export_range(0.0, 180.0, 0.5) var spark_spread: float = 35.0
@export var spark_amount: int = 10
@export var spark_lifetime: float = 0.18
@export var spark_velocity_min: float = 5.0
@export var spark_velocity_max: float = 8.5
@export var spark_damping_min: float = 20.0
@export var spark_damping_max: float = 30.0
@export var spark_gravity: Vector3 = Vector3(0.0, -5.0, 0.0)
## Koniye eklenen hafif yukarı eğim (punch_dir.y).
@export_range(0.0, 1.0, 0.01) var spark_upward_bias: float = 0.18
@export var spark_size: float = 0.085
@export var spark_pool_size: int = 14

@export_group("Darbe Yıldızı")
## Yıldızın görünür kalma süresi (gerçek zaman, saniye).
@export_range(0.02, 0.3, 0.005) var impact_star_duration: float = 0.06
@export var impact_star_size: float = 0.62
@export var impact_star_pop_start: float = 0.6
@export var impact_star_pop_peak: float = 1.15
## Yıldızın kameraya doğru çekilme mesafesi (sprite içinde kaybolmasın).
@export var impact_star_camera_pull: float = 0.2
@export var impact_star_pool_size: int = 12

@export_group("Temas Işığı (Sadece Oyuncu Vuruşları)")
## Oyuncunun dahil olduğu isabetlerde temas noktasında çok kısa sıcak ışık patlaması.
@export var impact_light_enabled: bool = true
@export var impact_light_color: Color = Color(1.0, 0.86, 0.58, 1.0)
@export_range(0.0, 16.0, 0.1) var impact_light_energy: float = 3.0
@export_range(0.5, 8.0, 0.1, "suffix:m") var impact_light_range: float = 3.0
## Görünür kalma süresi (gerçek zaman). Enerji bu süre içinde karesel söner.
@export_range(0.01, 0.3, 0.005, "suffix:sn") var impact_light_duration: float = 0.055
## Havuzdaki ışık sayısı (Forward+ için 1-2 yeterli; gölge her zaman kapalı).
@export_range(1, 4) var impact_light_pool_size: int = 2
## Işığın etkilediği render katmanları (varsayılan: 1 zemin + 3 bitki/prop).
@export_flags_3d_render var impact_light_cull_mask: int = 5

const VFX_RENDER_LAYER: int = 4
const SMEAR_SHADER_CODE: String = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled;

instance uniform vec4 tint : source_color = vec4(1.0, 0.95, 0.7, 1.0);
instance uniform float progress = 0.0;
uniform float pixel_grid = 16.0;
uniform float arc_span = 0.96;
uniform float core_thickness = 0.30;

void fragment() {
	vec2 grid = vec2(pixel_grid * 2.0, pixel_grid);
	vec2 px = (floor(UV * grid) + 0.5) / grid;
	vec2 q = vec2((px.x - 0.5) * 2.0, px.y + 0.25);
	float r = length(q);
	float an = atan(q.x, q.y) / arc_span;
	if (abs(an) > 1.0) {
		discard;
	}
	float k = clamp(progress, 0.0, 1.0);
	float outer_r = 1.16 - 0.12 * an * an;
	float lead = mix(0.45, 1.0, an * 0.5 + 0.5);
	float thick = core_thickness * pow(1.0 - abs(an), 0.75) * lead * (1.0 - 0.65 * k);
	float inner_r = outer_r - thick;
	if (r > outer_r || r < inner_r || thick < 0.5 / pixel_grid) {
		discard;
	}
	float band = (r - inner_r) / max(thick, 0.0001);
	ALBEDO = mix(tint.rgb, vec3(1.0), step(0.5, band));
	ALPHA = tint.a * (1.0 - k * k);
}
"""

static var _instance: CombatVFXPool = null

# Paylaşılan kaynaklar (tüm sahneler / birimler arasında tek kopya)
static var _smear_mesh: ArrayMesh = null
static var _smear_shader: Shader = null
static var _star_quad: QuadMesh = null
static var _star_materials: Array[StandardMaterial3D] = []
static var _spark_quad: QuadMesh = null
static var _spark_ramp: Gradient = null
static var _spark_scale_curve: Curve = null

var _smear_material: ShaderMaterial = null

var _smears: Array[MeshInstance3D] = []
var _smear_start_us: PackedInt64Array = PackedInt64Array()
var _smear_active: PackedByteArray = PackedByteArray()
var _smear_origin: PackedVector3Array = PackedVector3Array()
var _smear_dir: PackedVector3Array = PackedVector3Array()
var _smear_len: PackedFloat32Array = PackedFloat32Array()
var _smear_flip: PackedFloat32Array = PackedFloat32Array()
var _smear_cursor: int = 0

var _stars: Array[MeshInstance3D] = []
var _star_start_us: PackedInt64Array = PackedInt64Array()
var _star_active: PackedByteArray = PackedByteArray()
var _star_base_size: PackedFloat32Array = PackedFloat32Array()
var _star_cursor: int = 0

var _sparks: Array[CPUParticles3D] = []
var _spark_cursor: int = 0

var _lights: Array[OmniLight3D] = []
var _light_start_us: PackedInt64Array = PackedInt64Array()
var _light_active: PackedByteArray = PackedByteArray()
var _light_peak: PackedFloat32Array = PackedFloat32Array()
var _light_cursor: int = 0

var _active_count: int = 0
var _built: bool = false


## Sahnedeki havuzu döndürür; yoksa current_scene altına oluşturur. Erişilemezse null.
static func get_pool(context: Node) -> CombatVFXPool:
	if is_instance_valid(_instance) and _instance.is_inside_tree():
		return _instance
	if not is_instance_valid(context) or not context.is_inside_tree():
		return null
	var tree: SceneTree = context.get_tree()
	var host: Node = tree.current_scene if tree.current_scene != null else tree.root
	var pool := CombatVFXPool.new()
	pool.name = "CombatVFXPool"
	host.add_child(pool)
	return pool


## Parçacıklar paneli kapatıldığında tüm aktif efektleri anında gizler.
static func stop_all() -> void:
	if is_instance_valid(_instance):
		_instance._hide_all()


static func _effects_allowed() -> bool:
	if not CombatEffects.particles_globally_enabled:
		return false
	if is_instance_valid(SquadManager) and not SquadManager.is_gameplay_active():
		return false
	return true


func _enter_tree() -> void:
	_instance = self


func _exit_tree() -> void:
	if _instance == self:
		_instance = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# ESC menüsü açıkken bu düğüm de durur (PauseMenuUI).
	add_to_group(PauseMenuUI.FREEZE_GROUP)
	top_level = true
	global_transform = Transform3D.IDENTITY
	_build_pool()
	set_process(false)


# ---------------------------------------------------------------------------
# Genel API
# ---------------------------------------------------------------------------

## Yumruk savrulduğu anda karakterin önünde yatay piksel hilal gösterir.
## origin: karakterin gövde orijini, facing_dir: XZ bakış yönü, range_scale: attack_range (metre),
## flip: sağ/sol savurma için yatay aynalama, tint: hilalin iç (renkli) bandı.
func spawn_punch_smear(origin: Vector3, facing_dir: Vector3, range_scale: float, flip: bool, tint: Color) -> void:
	if not _built or not _effects_allowed():
		return
	var dir := Vector3(facing_dir.x, 0.0, facing_dir.z)
	if dir.length_squared() < 0.0001:
		return
	dir = dir.normalized()
	var base_pos: Vector3 = origin + Vector3(0.0, smear_height_offset, 0.0)
	if not BodyVisualComponent.is_point_on_screen(self, base_pos + dir * range_scale * 0.5):
		return

	var idx: int = _next_index(_smear_active, _smear_cursor)
	_smear_cursor = (idx + 1) % _smears.size()
	var inst: MeshInstance3D = _smears[idx]
	if _smear_active[idx] == 0:
		_smear_active[idx] = 1
		_active_count += 1
	_smear_start_us[idx] = Time.get_ticks_usec()
	_smear_origin[idx] = base_pos
	_smear_dir[idx] = dir
	_smear_len[idx] = maxf(0.3, range_scale * smear_range_fill)
	_smear_flip[idx] = -1.0 if flip else 1.0
	inst.set_instance_shader_parameter(&"tint", tint)
	inst.set_instance_shader_parameter(&"progress", 0.0)
	_apply_smear_transform(idx, 0.0)
	inst.visible = true
	set_process(true)


## Bloklanmamış isabette: punch_dir yönünde 35°'lik kıvılcım konisi + 0.06 sn beyaz piksel yıldız.
## hit_pos: temas noktası (dünya), punch_dir: saldırgandan hedefe XZ yönü, intensity: ~1.0 normal, >1 ağır/öldürücü.
func spawn_hit_impact(hit_pos: Vector3, punch_dir: Vector3, intensity: float) -> void:
	if not _built or not _effects_allowed():
		return
	if not BodyVisualComponent.is_point_on_screen(self, hit_pos):
		return
	var dir := Vector3(punch_dir.x, 0.0, punch_dir.z)
	dir = dir.normalized() if dir.length_squared() > 0.0001 else Vector3.FORWARD
	var k: float = clampf(intensity, 0.4, 2.0)
	_emit_sparks(hit_pos, dir, k)
	_show_star(hit_pos, k)


## Temas noktasında havuzdan bir OmniLight3D'yi impact_light_duration boyunca yakıp söndürür.
## Yalnızca oyuncu etkileşimlerinde çağrılır (çağıran taraf filtreler).
func spawn_impact_light(hit_pos: Vector3, intensity: float = 1.0) -> void:
	if not _built or not impact_light_enabled or _lights.is_empty() or not _effects_allowed():
		return
	if not BodyVisualComponent.is_point_on_screen(self, hit_pos):
		return
	var idx: int = _next_index(_light_active, _light_cursor)
	_light_cursor = (idx + 1) % _lights.size()
	var light: OmniLight3D = _lights[idx]
	if _light_active[idx] == 0:
		_light_active[idx] = 1
		_active_count += 1
	_light_start_us[idx] = Time.get_ticks_usec()
	_light_peak[idx] = impact_light_energy * clampf(intensity, 0.4, 2.0)
	light.light_color = impact_light_color
	light.omni_range = impact_light_range
	light.light_cull_mask = impact_light_cull_mask
	light.light_energy = _light_peak[idx]
	light.global_position = hit_pos
	light.visible = true
	set_process(true)


# ---------------------------------------------------------------------------
# İç işleyiş
# ---------------------------------------------------------------------------

func _process(_delta: float) -> void:
	if _active_count <= 0:
		set_process(false)
		return
	var now_us: int = Time.get_ticks_usec()
	var alive: int = 0

	var smear_dur_us: float = maxf(0.001, smear_duration) * 1000000.0
	for i: int in range(_smears.size()):
		if _smear_active[i] == 0:
			continue
		var t: float = float(now_us - _smear_start_us[i]) / smear_dur_us
		if t >= 1.0:
			_smear_active[i] = 0
			_smears[i].visible = false
			continue
		alive += 1
		_smears[i].set_instance_shader_parameter(&"progress", t)
		_apply_smear_transform(i, t)

	var star_dur_us: float = maxf(0.001, impact_star_duration) * 1000000.0
	for j: int in range(_stars.size()):
		if _star_active[j] == 0:
			continue
		var st: float = float(now_us - _star_start_us[j]) / star_dur_us
		if st >= 1.0:
			_star_active[j] = 0
			_stars[j].visible = false
			continue
		alive += 1
		# Hızlı pop: ilk %35'te 0.6x → 1.15x, sonra hafif geri oturur
		var pop: float
		if st < 0.35:
			pop = lerpf(impact_star_pop_start, impact_star_pop_peak, st / 0.35)
		else:
			pop = lerpf(impact_star_pop_peak, 1.0, (st - 0.35) / 0.65)
		var s: float = _star_base_size[j] * pop
		_stars[j].scale = Vector3(s, s, s)

	var light_dur_us: float = maxf(0.001, impact_light_duration) * 1000000.0
	for li: int in range(_lights.size()):
		if _light_active[li] == 0:
			continue
		var lt: float = float(now_us - _light_start_us[li]) / light_dur_us
		if lt >= 1.0:
			_light_active[li] = 0
			_lights[li].visible = false
			continue
		alive += 1
		var fade: float = 1.0 - lt
		_lights[li].light_energy = _light_peak[li] * fade * fade

	_active_count = alive
	if _active_count <= 0:
		set_process(false)


func _apply_smear_transform(idx: int, t: float) -> void:
	var dir: Vector3 = _smear_dir[idx]
	var eased: float = 1.0 - (1.0 - t) * (1.0 - t)
	var s: float = lerpf(smear_scale_start, smear_scale_end, eased)
	var smear_len: float = _smear_len[idx] * s
	var yaw: float = atan2(dir.x, dir.z)
	var b: Basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -deg_to_rad(smear_tilt_degrees)) \
		* Basis.from_scale(Vector3(smear_len * _smear_flip[idx], 1.0, smear_len))
	var pos: Vector3 = _smear_origin[idx] + dir * (smear_forward_offset + smear_forward_drift * eased)
	_smears[idx].global_transform = Transform3D(b, pos)


func _emit_sparks(hit_pos: Vector3, dir: Vector3, k: float) -> void:
	if _sparks.is_empty():
		return
	var em: CPUParticles3D = _sparks[_spark_cursor]
	_spark_cursor = (_spark_cursor + 1) % _sparks.size()
	# Emitter dünya ekseninde (identity basis) durur; direction doğrudan dünya uzayındaki punch_dir'dir.
	em.global_position = hit_pos
	em.direction = Vector3(dir.x, spark_upward_bias, dir.z).normalized()
	em.spread = spark_spread
	em.initial_velocity_min = spark_velocity_min * k
	em.initial_velocity_max = spark_velocity_max * k
	em.scale_amount_min = 0.75 * k
	em.scale_amount_max = 1.25 * k
	em.visible = true
	em.restart()
	em.emitting = true


func _show_star(hit_pos: Vector3, k: float) -> void:
	if _stars.is_empty():
		return
	var idx: int = _next_index(_star_active, _star_cursor)
	_star_cursor = (idx + 1) % _stars.size()
	var star: MeshInstance3D = _stars[idx]
	if _star_active[idx] == 0:
		_star_active[idx] = 1
		_active_count += 1

	var pos: Vector3 = hit_pos
	var cam: Camera3D = get_viewport().get_camera_3d() if get_viewport() != null else null
	if is_instance_valid(cam):
		var to_cam: Vector3 = cam.global_position - hit_pos
		if to_cam.length_squared() > 0.0001:
			pos += to_cam.normalized() * impact_star_camera_pull
	# 2 varyasyon (4 köşeli yıldız / çarpı) arasında rastgele seçim
	if not _star_materials.is_empty():
		star.material_override = _star_materials[randi() % _star_materials.size()]
	_star_base_size[idx] = impact_star_size * lerpf(1.0, k, 0.6)
	_star_start_us[idx] = Time.get_ticks_usec()
	var s0: float = _star_base_size[idx] * impact_star_pop_start
	star.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3(s0, s0, s0)), pos)
	star.visible = true
	set_process(true)


## Boş slot bulunursa onu, yoksa en eski (imleçteki) slotu döndürür.
func _next_index(active: PackedByteArray, cursor: int) -> int:
	var n: int = active.size()
	for i: int in range(n):
		var idx: int = (cursor + i) % n
		if active[idx] == 0:
			return idx
	return cursor % n


func _hide_all() -> void:
	for i: int in range(_smears.size()):
		_smear_active[i] = 0
		_smears[i].visible = false
	for j: int in range(_stars.size()):
		_star_active[j] = 0
		_stars[j].visible = false
	for em: CPUParticles3D in _sparks:
		em.emitting = false
		em.visible = false
	for li: int in range(_lights.size()):
		_light_active[li] = 0
		_lights[li].visible = false
	_active_count = 0
	set_process(false)


func _on_spark_finished(em: CPUParticles3D) -> void:
	if is_instance_valid(em) and not em.emitting:
		em.visible = false


# ---------------------------------------------------------------------------
# Havuz kurulumu (tek seferlik)
# ---------------------------------------------------------------------------

func _build_pool() -> void:
	if _built:
		return
	_ensure_shared_resources()

	_smear_material = ShaderMaterial.new()
	_smear_material.shader = _smear_shader
	_smear_material.render_priority = 1
	_smear_material.set_shader_parameter(&"pixel_grid", smear_pixel_grid)
	_smear_material.set_shader_parameter(&"arc_span", deg_to_rad(smear_half_arc_degrees))

	var n_smear: int = maxi(1, smear_pool_size)
	_smear_start_us.resize(n_smear)
	_smear_active.resize(n_smear)
	_smear_origin.resize(n_smear)
	_smear_dir.resize(n_smear)
	_smear_len.resize(n_smear)
	_smear_flip.resize(n_smear)
	for i: int in range(n_smear):
		var m := MeshInstance3D.new()
		m.name = "PunchSmear_%d" % i
		m.mesh = _smear_mesh
		m.material_override = _smear_material
		m.layers = VFX_RENDER_LAYER
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		m.extra_cull_margin = 2.0
		m.visible = false
		add_child(m)
		_smears.append(m)
		_smear_active[i] = 0

	var n_star: int = maxi(1, impact_star_pool_size)
	_star_start_us.resize(n_star)
	_star_active.resize(n_star)
	_star_base_size.resize(n_star)
	for j: int in range(n_star):
		var s := MeshInstance3D.new()
		s.name = "ImpactStar_%d" % j
		s.mesh = _star_quad
		s.material_override = _star_materials[j % _star_materials.size()]
		s.layers = VFX_RENDER_LAYER
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		s.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		s.visible = false
		add_child(s)
		_stars.append(s)
		_star_active[j] = 0

	for k: int in range(maxi(1, spark_pool_size)):
		var em := CPUParticles3D.new()
		em.name = "HitSparks_%d" % k
		em.layers = VFX_RENDER_LAYER
		em.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		em.mesh = _spark_quad
		em.amount = maxi(1, spark_amount)
		em.lifetime = spark_lifetime
		em.one_shot = true
		em.explosiveness = 0.95
		em.local_coords = false
		em.emitting = false
		em.visible = false
		em.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		em.emission_sphere_radius = 0.06
		em.direction = Vector3.FORWARD
		em.spread = spark_spread
		em.flatness = 0.0
		em.gravity = spark_gravity
		em.initial_velocity_min = spark_velocity_min
		em.initial_velocity_max = spark_velocity_max
		em.damping_min = spark_damping_min
		em.damping_max = spark_damping_max
		em.scale_amount_curve = _spark_scale_curve
		em.color_ramp = _spark_ramp
		em.finished.connect(_on_spark_finished.bind(em))
		add_child(em)
		_sparks.append(em)

	var n_light: int = clampi(impact_light_pool_size, 1, 4)
	_light_start_us.resize(n_light)
	_light_active.resize(n_light)
	_light_peak.resize(n_light)
	for li: int in range(n_light):
		var light := OmniLight3D.new()
		light.name = "ImpactLight_%d" % li
		light.shadow_enabled = false
		light.light_bake_mode = Light3D.BAKE_DISABLED
		light.light_specular = 0.2
		light.omni_attenuation = 1.6
		light.omni_range = impact_light_range
		light.light_color = impact_light_color
		light.light_cull_mask = impact_light_cull_mask
		light.light_energy = 0.0
		light.visible = false
		add_child(light)
		_lights.append(light)
		_light_active[li] = 0

	_built = true


static func _ensure_shared_resources() -> void:
	if _smear_mesh == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		# Yerel +Z = ileri (facing_dir). x ∈ [-1, 1], z ∈ [0, 1]; UV.y = 0 gövde, 1 yayın dış ucu.
		var verts: Array[Vector3] = [Vector3(-1.0, 0.0, 0.0), Vector3(1.0, 0.0, 0.0), Vector3(1.0, 0.0, 1.0), Vector3(-1.0, 0.0, 1.0)]
		var uvs: Array[Vector2] = [Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0)]
		for tri: PackedInt32Array in [PackedInt32Array([0, 2, 1]), PackedInt32Array([0, 3, 2])]:
			for vi: int in tri:
				st.set_normal(Vector3.UP)
				st.set_uv(uvs[vi])
				st.add_vertex(verts[vi])
		_smear_mesh = st.commit()

	if _smear_shader == null:
		_smear_shader = Shader.new()
		_smear_shader.code = SMEAR_SHADER_CODE

	if _star_quad == null:
		_star_quad = QuadMesh.new()
		_star_quad.size = Vector2(1.0, 1.0)

	if _star_materials.is_empty():
		for variant: int in range(2):
			var mat := StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			mat.billboard_keep_scale = true
			mat.no_depth_test = true
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
			mat.albedo_texture = _generate_star_texture(variant)
			mat.render_priority = 2
			_star_materials.append(mat)

	if _spark_quad == null:
		_spark_quad = QuadMesh.new()
		_spark_quad.size = Vector2(0.085, 0.085)
		var spark_mat := StandardMaterial3D.new()
		spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		spark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		spark_mat.vertex_color_use_as_albedo = true
		spark_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		spark_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		spark_mat.render_priority = 1
		_spark_quad.material = spark_mat

	if _spark_ramp == null:
		_spark_ramp = Gradient.new()
		_spark_ramp.offsets = PackedFloat32Array([0.0, 0.3, 0.7, 1.0])
		_spark_ramp.colors = PackedColorArray([
			Color(1.0, 1.0, 1.0, 1.0),
			Color(1.0, 0.92, 0.45, 1.0),
			Color(1.0, 0.55, 0.12, 0.95),
			Color(0.9, 0.3, 0.05, 0.0)
		])

	if _spark_scale_curve == null:
		_spark_scale_curve = Curve.new()
		_spark_scale_curve.add_point(Vector2(0.0, 1.0))
		_spark_scale_curve.add_point(Vector2(1.0, 0.35))


## variant 0: 4 köşeli piksel yıldız, variant 1: çapraz çarpı + küçük çekirdek. 16x16, tam beyaz.
static func _generate_star_texture(variant: int) -> ImageTexture:
	var res: int = 16
	var img := Image.create(res, res, false, Image.FORMAT_RGBA8)
	img.fill(Color(1.0, 1.0, 1.0, 0.0))
	var c: float = float(res) * 0.5
	for y: int in range(res):
		for x: int in range(res):
			var dx: float = float(x) + 0.5 - c
			var dy: float = float(y) + 0.5 - c
			var on: bool = false
			if variant == 0:
				# Düz eksenlerde incelen kollar + elmas çekirdek
				var arm_v: bool = absf(dx) <= 1.5 - absf(dy) * 0.16
				var arm_h: bool = absf(dy) <= 1.5 - absf(dx) * 0.16
				var core: bool = absf(dx) + absf(dy) <= 3.0
				on = arm_v or arm_h or core
			else:
				# 45° döndürülmüş kollar (çarpı) + küçük artı çekirdek
				var u: float = (dx + dy) * 0.70710678
				var v: float = (dx - dy) * 0.70710678
				var arm_a: bool = absf(u) <= 1.25 - absf(v) * 0.17 and absf(v) <= 7.0
				var arm_b: bool = absf(v) <= 1.25 - absf(u) * 0.17 and absf(u) <= 7.0
				var core2: bool = (absf(dx) <= 0.5 and absf(dy) <= 2.5) or (absf(dy) <= 0.5 and absf(dx) <= 2.5)
				on = arm_a or arm_b or core2
			if on:
				img.set_pixel(x, y, Color(1.0, 1.0, 1.0, 1.0))
	return ImageTexture.create_from_image(img)
