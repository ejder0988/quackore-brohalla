shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

// Sahne geneli senkronize rüzgar parametreleri (Project Settings -> Shader Globals)
global uniform vec2 global_wind_direction;
global uniform float global_wind_speed;
global uniform float global_wind_strength;

group_uniforms Albedo;
uniform sampler2D albedo_texture : source_color, filter_nearest, repeat_disable;
uniform vec4 albedo_tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float alpha_scissor_threshold : hint_range(0.0, 1.0, 0.01) = 0.5;
uniform float roughness : hint_range(0.0, 1.0, 0.01) = 0.85;
uniform float specular : hint_range(0.0, 1.0, 0.01) = 0.15;

group_uniforms NormalMap;
uniform sampler2D normal_texture : hint_normal, filter_nearest, repeat_disable;
uniform float normal_scale : hint_range(0.0, 2.0, 0.05) = 0.0;

group_uniforms Wind;
// Açıkken Global Shader Parameter değerlerini kullanır; yerel hız/güç çarpan olarak uygulanır.
uniform bool use_global_wind = true;
uniform vec2 wind_direction = vec2(1.0, 0.45);
uniform float wind_speed : hint_range(0.0, 8.0, 0.05) = 1.0;
uniform float wind_strength : hint_range(0.0, 2.0, 0.01) = 1.0;
uniform float wave_spatial_frequency : hint_range(0.05, 4.0, 0.05) = 0.55;
uniform float flutter_amount : hint_range(0.0, 0.5, 0.01) = 0.16;

group_uniforms RootMask;
// true: UV.y tabanlı kök sabitleme (Sprite/Quad bitki kartları için ideal).
// false: Yerel VERTEX.y yüksekliği tabanlı kök sabitleme (3D çalı/ağaç meshleri için).
uniform bool use_uv_mask = true;
// UV.y = 1.0 tabanda ise false (standart Godot Quad/Sprite); UV.y = 0.0 tabanda ise true yapın.
uniform bool invert_uv_y = false;
uniform float height_mask_min = 0.0;
uniform float height_mask_max = 1.0;
uniform float sway_bend_power : hint_range(0.5, 4.0, 0.1) = 1.6;

void vertex() {
	float active_strength = use_global_wind ? (global_wind_strength * wind_strength) : wind_strength;
	if (active_strength > 0.0001) {
		float raw_mask = 0.0;
		if (use_uv_mask) {
			raw_mask = invert_uv_y ? UV.y : (1.0 - UV.y);
		} else {
			float denom = max(0.0001, height_mask_max - height_mask_min);
			raw_mask = (VERTEX.y - height_mask_min) / denom;
		}
		float clamped_mask = clamp(raw_mask, 0.0, 1.0);
		if (clamped_mask > 0.001) {
			float sway_mask = pow(clamped_mask, sway_bend_power);

			vec2 raw_dir = use_global_wind ? global_wind_direction : wind_direction;
			float dir_len_sq = dot(raw_dir, raw_dir);
			vec2 dir_xz = dir_len_sq > 0.0001 ? raw_dir * inversesqrt(dir_len_sq) : vec2(1.0, 0.0);

			float active_speed = use_global_wind ? (global_wind_speed * wind_speed) : wind_speed;

			// Dünya konumu + düğüm konumu kombinasyonu ile her bitki doğal faz farkıyla sallanır.
			vec3 world_vertex = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
			float spatial_phase = dot(world_vertex.xz + NODE_POSITION_WORLD.xz * 0.35, dir_xz) * wave_spatial_frequency;
			float node_jitter = fract(sin(dot(NODE_POSITION_WORLD.xz, vec2(12.9898, 78.233))) * 43758.5453) * 6.2831853;

			float t = TIME * active_speed;
			float primary_wave = sin(t + spatial_phase + node_jitter);
			float gust_wave = sin(t * 0.43 + spatial_phase * 0.5) * 0.35 + 0.65;
			float cross_flutter = sin(t * 1.73 + spatial_phase * 1.9 + node_jitter * 1.3);

			vec2 perp_xz = vec2(-dir_xz.y, dir_xz.x);
			vec2 world_offset_xz = (
				dir_xz * (primary_wave * gust_wave) +
				perp_xz * (cross_flutter * flutter_amount)
			) * active_strength * sway_mask;

			// Hızlı ortogonal matris izdüşümü (ağır inverse(mat3(MODEL_MATRIX)) yerine)
			vec3 m0 = MODEL_MATRIX[0].xyz;
			vec3 m2 = MODEL_MATRIX[2].xyz;
			vec3 w_off = vec3(world_offset_xz.x, 0.0, world_offset_xz.y);
			VERTEX.x += dot(m0, w_off) / max(dot(m0, m0), 0.0001);
			VERTEX.z += dot(m2, w_off) / max(dot(m2, m2), 0.0001);
			// Hafif dikey eğilme telafisi: bitki yana yattıkça boyu yapay uzamaz.
			VERTEX.y -= length(world_offset_xz) * 0.16 * sway_mask;
		}
	}
}

void fragment() {
	vec4 tex = texture(albedo_texture, UV);
	ALBEDO = tex.rgb * albedo_tint.rgb * COLOR.rgb;
	ALPHA = tex.a * albedo_tint.a * COLOR.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor_threshold;
	ROUGHNESS = roughness;
	SPECULAR = specular;

	if (normal_scale > 0.001) {
		NORMAL_MAP = texture(normal_texture, UV).rgb;
		NORMAL_MAP_DEPTH = normal_scale;
	}
}
