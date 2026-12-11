shader_type spatial;
render_mode cull_back, depth_draw_opaque;

// Arka plan yüzen kayaları ve minik adacıkları için sıfır CPU maliyetli GPU süzülme (sinüs) shader'ı.
// MultiMeshInstance3D INSTANCE_CUSTOM kanalları:
//   x = normalize faz ofseti (0..1 -> 0..TAU)
//   y = dikey genlik çarpanı (0.5..1.5)
//   z = hafif sallanma hızı çarpanı (0.7..1.3)

group_uniforms FloatMotion;
uniform float bob_speed : hint_range(0.0, 4.0, 0.05) = 0.75;
uniform float bob_amplitude : hint_range(0.0, 2.5, 0.02) = 0.42;
uniform float sway_tilt : hint_range(0.0, 0.12, 0.005) = 0.025;

group_uniforms Surface;
uniform vec4 tint_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float roughness : hint_range(0.0, 1.0, 0.02) = 0.88;
uniform float specular : hint_range(0.0, 1.0, 0.02) = 0.14;
// Uzak arka plan adacıklarını hafifçe gökyüzü tonuna yaklaştırarak atmosfer derinliği katar.
uniform vec4 atmospheric_tint : source_color = vec4(0.84, 0.91, 0.97, 1.0);
uniform float atmospheric_tint_strength : hint_range(0.0, 0.5, 0.01) = 0.10;

void vertex() {
	float phase = INSTANCE_CUSTOM.x * 6.2831853;
	float amp_scale = INSTANCE_CUSTOM.y > 0.001 ? INSTANCE_CUSTOM.y : 1.0;
	float speed_scale = INSTANCE_CUSTOM.z > 0.001 ? INSTANCE_CUSTOM.z : 1.0;

	float t = TIME * bob_speed * speed_scale + phase;
	float dy = sin(t) * bob_amplitude * amp_scale;

	// Çok hafif organik salınım (kaya ucunun çok az yalpalaması)
	float tilt = cos(t * 0.67) * sway_tilt;
	float s = sin(tilt);
	float c = cos(tilt);
	vec3 p = VERTEX;
	p = vec3(p.x * c - p.y * s, p.x * s + p.y * c, p.z);
	p.y += dy;

	VERTEX = p;
}

void fragment() {
	vec3 base_col = COLOR.rgb * tint_color.rgb;
	ALBEDO = mix(base_col, atmospheric_tint.rgb, atmospheric_tint_strength);
	ROUGHNESS = roughness;
	SPECULAR = specular;
}
