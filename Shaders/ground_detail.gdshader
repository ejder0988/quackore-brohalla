shader_type spatial;
render_mode cull_back, depth_draw_opaque;

// Kayan bulut gölgeleri (LightingAtmosphere tarafından güncellenir — tam ekran Depth Copy maliyeti sıfır!)
global uniform float global_cloud_shadow_opacity;
global uniform vec4 global_cloud_shadow_tint : source_color;
// x = cloud_scale, y = smoothstep_lo, z = smoothstep_hi, w = wall_shadow_factor
global uniform vec4 global_cloud_params;
// xy = normalized_wind_dir * cloud_wind_speed, zw = sun_dir.xz / min(sun_dir.y, -0.25)
global uniform vec4 global_cloud_wind_sun;

group_uniforms BaseSurface;
uniform sampler2D albedo_texture : source_color, filter_nearest, repeat_enable;
uniform bool use_side_texture = false;
uniform sampler2D side_texture : source_color, filter_nearest, repeat_enable;
uniform vec4 base_tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float base_roughness : hint_range(0.0, 1.0, 0.02) = 0.72;
uniform float base_specular : hint_range(0.0, 1.0, 0.02) = 0.25;
// Açıkken doku mesh UV'si yerine dünya koordinatından örneklenir (üst: XZ, yanlar: XY/ZY).
// BoxMesh gibi atlas UV'li bloklarda doku hücreden hücreye kesintisiz akar; 1.0 = her hücrede 1 tekrar.
uniform bool use_world_uv = false;
uniform float world_uv_scale : hint_range(0.05, 4.0, 0.05) = 1.0;

group_uniforms MacroAntiTiling;
// Dünya koordinatlarına bağlı geniş ölçekli gürültü ile tekrarlayan karo görünümünü kırar.
uniform sampler2D macro_noise : repeat_enable, filter_linear_mipmap;
uniform float macro_noise_scale : hint_range(0.01, 0.5, 0.005) = 0.075;
uniform float detail_noise_scale : hint_range(0.05, 1.0, 0.01) = 0.24;
uniform float macro_variation_strength : hint_range(0.0, 0.65, 0.01) = 0.24;
uniform vec4 dry_tint : source_color = vec4(1.10, 1.07, 0.92, 1.0);
uniform vec4 damp_tint : source_color = vec4(0.76, 0.84, 0.78, 1.0);
uniform float roughness_variation : hint_range(0.0, 0.4, 0.01) = 0.14;
// Dikey duvar/yamaç kenarlarında makro renk değişimini yumuşatır (1 = sadece üst yüzey).
uniform float top_surface_bias : hint_range(0.0, 1.0, 0.05) = 0.75;

group_uniforms NoiseTextureBlending;
// İkinci doku (ör. toprak/yosun) ve üçüncü doku (ör. taş yol) gürültü tabanlı yumuşak geçiş.
uniform bool use_secondary_blend = false;
uniform sampler2D secondary_texture : source_color, filter_nearest, repeat_enable;
uniform vec4 secondary_tint : source_color = vec4(0.82, 0.74, 0.60, 1.0);
uniform float secondary_uv_scale : hint_range(0.1, 4.0, 0.05) = 1.0;
uniform float secondary_threshold : hint_range(0.1, 0.9, 0.01) = 0.62;
uniform float secondary_softness : hint_range(0.02, 0.4, 0.01) = 0.16;

uniform bool use_stone_blend = false;
uniform sampler2D stone_texture : source_color, filter_nearest, repeat_enable;
uniform vec4 stone_tint : source_color = vec4(0.84, 0.85, 0.88, 1.0);
uniform float stone_uv_scale : hint_range(0.1, 4.0, 0.05) = 1.0;
uniform float stone_threshold : hint_range(0.1, 0.9, 0.01) = 0.72;
uniform float stone_softness : hint_range(0.02, 0.4, 0.01) = 0.14;

varying vec2 v_world_xz;
varying vec2 v_base_uv;
varying vec2 v_macro_uv1;
varying vec2 v_macro_uv2;
varying vec2 v_cloud_uv1;
varying vec2 v_cloud_uv2;
varying vec3 v_masks; // x = up_factor, y = surface_mask, z = cloud_slope_mask

void vertex() {
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);

	v_world_xz = world_pos.xz;
	v_base_uv = UV;
	if (use_world_uv) {
		// Blok yüzleri düz olduğundan baskın eksen seçimi vertex başına yeterli.
		vec3 an = abs(world_normal);
		vec2 wuv;
		if (an.y >= max(an.x, an.z)) {
			wuv = world_pos.xz;
		} else if (an.x >= an.z) {
			wuv = vec2(world_pos.z, -world_pos.y);
		} else {
			wuv = vec2(world_pos.x, -world_pos.y);
		}
		v_base_uv = wuv * world_uv_scale;
	}
	v_macro_uv1 = world_pos.xz * macro_noise_scale;
	v_macro_uv2 = world_pos.xz * detail_noise_scale + vec2(0.41, 0.29);

	float up_factor = smoothstep(0.45, 0.78, world_normal.y);
	float surface_mask = mix(1.0, up_factor, top_surface_bias);
	float cloud_slope = mix(global_cloud_params.w, 1.0, smoothstep(0.15, 0.65, abs(world_normal.y)));
	v_masks = vec3(up_factor, surface_mask, cloud_slope);

	// Bulut izdüşümü ve kayma UV'leri doğrusal olduğundan tamamen Vertex Shader'da hesaplanır.
	vec2 projected_xz = world_pos.xz - world_pos.y * global_cloud_wind_sun.zw;
	vec2 base_cloud_uv = projected_xz * global_cloud_params.x;
	vec2 drift_1 = global_cloud_wind_sun.xy * TIME;
	vec2 drift_2 = vec2(
		global_cloud_wind_sun.x * 0.65 - global_cloud_wind_sun.y * 0.18,
		global_cloud_wind_sun.y * 0.65 + global_cloud_wind_sun.x * 0.18
	) * TIME;
	v_cloud_uv1 = base_cloud_uv + drift_1;
	v_cloud_uv2 = base_cloud_uv * 1.65 + drift_2 + vec2(0.37, 0.71);
}

void fragment() {
	vec3 top_col = texture(albedo_texture, v_base_uv).rgb;
	vec3 base_col = use_side_texture ? mix(texture(side_texture, v_base_uv).rgb, top_col, v_masks.x) : top_col;
	vec3 col = base_col * base_tint.rgb;

	// İki oktavlı dünya uzayı makro gürültüsü (128x128 önbellek dostu doku)
	float n_large = texture(macro_noise, v_macro_uv1).r;
	float n_mid = texture(macro_noise, v_macro_uv2).r;
	float macro_val = n_large * 0.70 + n_mid * 0.30;

	float up_factor = v_masks.x;
	float surface_mask = v_masks.y;

	// Kuru açık çimen <-> nemli koyu ton makro geçişi
	vec3 macro_tint = mix(damp_tint.rgb, dry_tint.rgb, macro_val);
	col *= mix(vec3(1.0), macro_tint, macro_variation_strength * surface_mask);

	// Opsiyonel 2. doku (toprak/yosun) gürültü tabanlı yumuşak geçişi
	float blend_roughness_offset = 0.0;
	if (use_secondary_blend) {
		float n_sec = texture(macro_noise, v_world_xz * (macro_noise_scale * 1.45) + vec2(0.17, 0.63)).r;
		float sec_lo = clamp(secondary_threshold - secondary_softness, 0.0, 0.98);
		float sec_hi = clamp(secondary_threshold + secondary_softness, sec_lo + 0.01, 1.0);
		float sec_mask = smoothstep(sec_lo, sec_hi, n_sec) * up_factor;
		vec3 sec_col = texture(secondary_texture, v_world_xz * secondary_uv_scale).rgb * secondary_tint.rgb;
		col = mix(col, sec_col, sec_mask);
		blend_roughness_offset += sec_mask * 0.12;
	}

	// Opsiyonel 3. doku (taş yol/kaya) gürültü tabanlı yumuşak geçişi
	if (use_stone_blend) {
		float n_stone = texture(macro_noise, v_world_xz * (macro_noise_scale * 1.8) + vec2(0.73, 0.19)).r;
		float st_lo = clamp(stone_threshold - stone_softness, 0.0, 0.98);
		float st_hi = clamp(stone_threshold + stone_softness, st_lo + 0.01, 1.0);
		float st_mask = smoothstep(st_lo, st_hi, n_stone) * up_factor;
		vec3 st_col = texture(stone_texture, v_world_xz * stone_uv_scale).rgb * stone_tint.rgb;
		col = mix(col, st_col, st_mask);
		blend_roughness_offset -= st_mask * 0.10;
	}

	// Zemin shader'ına entegre kayan bulut gölgeleri (sıfır ekran kopyası, sıfır ek draw call)
	if (global_cloud_shadow_opacity > 0.001) {
		float c1 = texture(macro_noise, v_cloud_uv1).r;
		float c2 = texture(macro_noise, v_cloud_uv2).r;
		float cloud_density = c1 * 0.68 + c2 * 0.32;
		float cloud_mask = smoothstep(global_cloud_params.y, global_cloud_params.z, cloud_density);
		float shadow_factor = clamp(cloud_mask * v_masks.z * global_cloud_shadow_opacity, 0.0, 0.85);
		col *= mix(vec3(1.0), global_cloud_shadow_tint.rgb, shadow_factor);
	}

	// Nemli bölgelerde hafifçe daha düşük pürüzlülük
	float rough = base_roughness + (macro_val - 0.5) * 2.0 * roughness_variation * surface_mask + blend_roughness_offset;

	ALBEDO = col;
	ROUGHNESS = clamp(rough, 0.12, 1.0);
	SPECULAR = base_specular;
}
