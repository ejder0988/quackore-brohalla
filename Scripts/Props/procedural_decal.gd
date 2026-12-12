@tool
class_name ProceduralDecal
extends Decal

## Piksel-art dostu, kenarları yumuşak maskeli prosedürel Decal bileşeni.
## Kendi özel dokunuzu kullanmak için custom_albedo_texture alanını doldurmanız yeterlidir.

enum DecalPreset {
	WATER_PUDDLE,
	MOSS_DIRT,
	STONE_CRACKS,
	LEAF_SHADOW
}

static var _texture_cache: Dictionary = {}

@export var decal_preset: DecalPreset = DecalPreset.MOSS_DIRT:
	set(value):
		decal_preset = value
		if is_node_ready():
			_rebuild_textures()

@export var noise_seed: int = 101:
	set(value):
		noise_seed = value
		if is_node_ready():
			_rebuild_textures()

@export_range(16, 128, 8) var texture_resolution: int = 48:
	set(value):
		texture_resolution = clampi(value, 16, 128)
		if is_node_ready():
			_rebuild_textures()

@export var primary_color: Color = Color(0.35, 0.48, 0.24, 0.80):
	set(value):
		primary_color = value
		if is_node_ready():
			_rebuild_textures()

@export var secondary_color: Color = Color(0.24, 0.30, 0.16, 0.90):
	set(value):
		secondary_color = value
		if is_node_ready():
			_rebuild_textures()

@export_range(0.05, 1.0, 0.02) var puddle_roughness: float = 0.08:
	set(value):
		puddle_roughness = value
		if is_node_ready():
			_rebuild_textures()

@export_range(0.0, 0.5, 0.02) var puddle_metallic: float = 0.18:
	set(value):
		puddle_metallic = value
		if is_node_ready():
			_rebuild_textures()

@export_group("Özel Doku Override (Opsiyonel)")
## Doldurulduğunda prosedürel doku yerine kendi özel dokunuz kullanılır.
@export var custom_albedo_texture: Texture2D = null:
	set(value):
		custom_albedo_texture = value
		if is_node_ready():
			_rebuild_textures()

@export var custom_orm_texture: Texture2D = null:
	set(value):
		custom_orm_texture = value
		if is_node_ready():
			_rebuild_textures()

@export var custom_normal_texture: Texture2D = null:
	set(value):
		custom_normal_texture = value
		if is_node_ready():
			_rebuild_textures()


func _ready() -> void:
	# Sadece Render Layer 1 (Terrain & Static) yüzeylerini etkilesin; karakterlere yansımasın.
	cull_mask = 1
	distance_fade_enabled = true
	distance_fade_begin = 26.0
	distance_fade_length = 8.0
	_rebuild_textures()


func _notification(what: int) -> void:
	if not Engine.is_editor_hint():
		return
	if what == NOTIFICATION_EDITOR_PRE_SAVE:
		# Prosedürel üretilen ImageTexture'ların .tscn içine büyük ikili veri olarak gömülmesini engelle.
		if custom_albedo_texture == null:
			texture_albedo = null
		if custom_orm_texture == null:
			texture_orm = null
		if custom_normal_texture == null:
			texture_normal = null
	elif what == NOTIFICATION_EDITOR_POST_SAVE:
		_rebuild_textures()


func _rebuild_textures() -> void:
	if custom_albedo_texture != null:
		texture_albedo = custom_albedo_texture
		texture_orm = custom_orm_texture
		texture_normal = custom_normal_texture
		return

	var res: int = texture_resolution
	var cache_key: String = "%d_%d_%d_%s_%s_%.2f_%.2f" % [
		decal_preset,
		noise_seed,
		res,
		primary_color.to_html(),
		secondary_color.to_html(),
		puddle_roughness,
		puddle_metallic
	]
	if not Engine.is_editor_hint() and _texture_cache.has(cache_key):
		var cached: Dictionary = _texture_cache[cache_key] as Dictionary
		texture_albedo = cached["albedo"] as Texture2D
		texture_orm = cached["orm"] as Texture2D
		texture_normal = custom_normal_texture
		return

	var albedo_img := Image.create(res, res, false, Image.FORMAT_RGBA8)
	var orm_img: Image = Image.create(res, res, false, Image.FORMAT_RGBA8) if decal_preset == DecalPreset.WATER_PUDDLE else null

	var noise := FastNoiseLite.new()
	noise.seed = noise_seed
	noise.fractal_octaves = 3

	match decal_preset:
		DecalPreset.WATER_PUDDLE:
			noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
			noise.frequency = 0.065
		DecalPreset.MOSS_DIRT:
			noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
			noise.frequency = 0.095
		DecalPreset.STONE_CRACKS:
			noise.noise_type = FastNoiseLite.TYPE_CELLULAR
			noise.frequency = 0.12
			noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
		DecalPreset.LEAF_SHADOW:
			noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
			noise.frequency = 0.14

	var half: float = float(res) * 0.5
	for y: int in range(res):
		for x: int in range(res):
			var nx: float = (float(x) + 0.5 - half) / half
			var ny: float = (float(y) + 0.5 - half) / half
			var dist: float = sqrt(nx * nx + ny * ny)
			var n_raw: float = noise.get_noise_2d(float(x), float(y))
			var n_01: float = clampf(n_raw * 0.5 + 0.5, 0.0, 1.0)

			var pixel_col := Color(0.0, 0.0, 0.0, 0.0)
			match decal_preset:
				DecalPreset.WATER_PUDDLE:
					var edge: float = dist + (n_01 - 0.5) * 0.34
					var puddle_mask: float = 1.0 - smoothstep(0.62, 0.86, edge)
					var rim: float = smoothstep(0.45, 0.72, edge) * puddle_mask
					var col: Color = primary_color.lerp(secondary_color, rim * 0.65)
					pixel_col = Color(col.r, col.g, col.b, puddle_mask * primary_color.a)
					if orm_img != null:
						# R=AO, G=Roughness (çok düşük -> ıslak yansıma), B=Metallic
						var rough: float = lerpf(0.85, puddle_roughness, puddle_mask)
						var metal: float = lerpf(0.0, puddle_metallic, puddle_mask)
						orm_img.set_pixel(x, y, Color(1.0 - puddle_mask * 0.18, rough, metal, puddle_mask))
				DecalPreset.MOSS_DIRT:
					var radial: float = 1.0 - smoothstep(0.48, 0.92, dist)
					var patch: float = smoothstep(0.36, 0.68, n_01) * radial
					var col: Color = primary_color.lerp(secondary_color, smoothstep(0.45, 0.82, n_01))
					pixel_col = Color(col.r, col.g, col.b, patch * primary_color.a)
				DecalPreset.STONE_CRACKS:
					var radial: float = 1.0 - smoothstep(0.55, 0.95, dist)
					# Distance2Sub hücre sınırlarında 0'a yaklaşır -> keskin çatlak çizgileri
					var crack_val: float = 1.0 - smoothstep(0.04, 0.16, absf(n_raw))
					var wear: float = (1.0 - smoothstep(0.16, 0.36, absf(n_raw))) * 0.25
					var alpha: float = clampf((crack_val + wear) * radial, 0.0, 1.0)
					var col: Color = secondary_color.lerp(primary_color, crack_val)
					pixel_col = Color(col.r, col.g, col.b, alpha * primary_color.a)
				DecalPreset.LEAF_SHADOW:
					var radial: float = 1.0 - smoothstep(0.18, 0.95, dist)
					var fleck: float = smoothstep(0.62, 0.82, n_01)
					var col: Color = primary_color.lerp(secondary_color, fleck * 0.7)
					var alpha: float = clampf(radial * (0.72 + fleck * 0.28), 0.0, 1.0)
					pixel_col = Color(col.r, col.g, col.b, alpha * primary_color.a)

			albedo_img.set_pixel(x, y, pixel_col)

	texture_albedo = ImageTexture.create_from_image(albedo_img)
	if orm_img != null:
		texture_orm = ImageTexture.create_from_image(orm_img)
	else:
		texture_orm = custom_orm_texture
	texture_normal = custom_normal_texture
	if not Engine.is_editor_hint():
		_texture_cache[cache_key] = {
			"albedo": texture_albedo,
			"orm": texture_orm
		}
