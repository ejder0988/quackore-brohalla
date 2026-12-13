class_name HudIcons
extends RefCounted

## HUD'larda ortak kullanılan ikonlar (Sprites/Icon 1.png, 16x16 hücreler) ve birim portreleri.

const SHEET: Texture2D = preload("res://Sprites/Icon 1.png")
const FONT: Font = preload("res://Fonts/ka1.ttf")

const REGION_TOMBSTONE := Rect2(32, 32, 16, 16)
const REGION_RECRUIT := Rect2(112, 144, 16, 16)      # sarı el (safına katma)
const REGION_BONE_FRACTURE := Rect2(80, 160, 16, 16) # kırık kemik
## Hız ikonu artık ayrı bir sprite: Sprites/bunny.png (bkz. Resources/Icons/icon_speed.tres).
const SPEED_ICON: Texture2D = preload("res://Resources/Icons/icon_speed.tres")
const REGION_SLOW := Rect2(112, 160, 16, 16)         # salyangoz
const REGION_COOLDOWN_DOWN := Rect2(96, 144, 16, 16) # yeşil oklu kum saati
const REGION_COOLDOWN_UP := Rect2(96, 160, 16, 16)   # kırmızı oklu kum saati
const REGION_DODGE := Rect2(80, 96, 16, 16)          # yeşil ok
const REGION_SKULL := Rect2(112, 96, 16, 16)         # Medium özel (anında öldürme)
const REGION_SHIELD := Rect2(96, 96, 16, 16)         # Large özel (blok)
const REGION_CROWN := Rect2(128, 96, 16, 16)         # King özel (safına katma)
const REGION_REGEN_HEART := Rect2(144, 160, 16, 16)  # yeşilli kalp
const REGION_HP_HEART := Rect2(144, 144, 16, 16)     # şapkalı kalp
const REGION_HEART := Rect2(144, 192, 16, 16)

static var _cache: Dictionary = {}


static func icon(region: Rect2) -> AtlasTexture:
	var key: String = str(region)
	if _cache.has(key):
		return _cache[key] as AtlasTexture
	var tex := AtlasTexture.new()
	tex.atlas = SHEET
	tex.region = region
	_cache[key] = tex
	return tex


## Birimin Sprite3D'sinin o anki karesinden 2D portre üretir (yoksa null).
static func make_portrait(unit: Node) -> Texture2D:
	if not is_instance_valid(unit):
		return null
	var spr: Sprite3D = unit.get_node_or_null("Sprite3D") as Sprite3D
	if spr == null or spr.texture == null:
		return null
	var region: Rect2
	if spr.region_enabled:
		region = spr.region_rect
	else:
		var tex_size: Vector2 = spr.texture.get_size()
		var fw: float = tex_size.x / float(maxi(1, spr.hframes))
		var fh: float = tex_size.y / float(maxi(1, spr.vframes))
		var fx: int = spr.frame % maxi(1, spr.hframes)
		var fy: int = floori(float(spr.frame) / float(maxi(1, spr.hframes)))
		region = Rect2(fx * fw, fy * fh, fw, fh)
	if region.size.x <= 0.0 or region.size.y <= 0.0:
		return null
	var at := AtlasTexture.new()
	at.atlas = spr.texture
	at.region = region
	return at


## Fraksiyon rengini okunaklı bir yazı rengine çevirir (çok koyu renkleri açar).
static func readable_color(c: Color) -> Color:
	var out: Color = c
	out.a = 1.0
	if out.get_luminance() < 0.35:
		out = out.lerp(Color.WHITE, 0.35)
	return out


static func faction_color(faction_id: int) -> Color:
	if is_instance_valid(SquadManager):
		return SquadManager.get_faction_color(faction_id)
	return Color.WHITE
