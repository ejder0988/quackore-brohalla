shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

// Sahne geneli senkronize rüzgar parametreleri (isteğe bağlı olarak su dalgalarını yönlendirir)
global uniform vec2 global_wind_direction;
global uniform float global_wind_speed;

// Yalnızca derinlik dokusu okunur; hint_screen_texture kaldırıldığı için tam ekran renk kopyası ve mipmap üretimi yapılmaz.
uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;

group_uniforms WaterColors;
uniform vec4 shallow_color : source_color = vec4(0.24, 0.72, 0.78, 0.72);
uniform vec4 deep_color : source_color = vec4(0.08, 0.30, 0.48, 0.94);
uniform float depth_fade_distance : hint_range(0.2, 15.0, 0.1) = 3.2;
uniform float roughness : hint_range(0.02, 1.0, 0.02) = 0.14;
uniform float specular : hint_range(0.0, 1.0, 0.02) = 0.65;

group_uniforms Waves;
uniform sampler2D wave_noise_a : repeat_enable, filter_linear_mipmap;
uniform sampler2D wave_noise_b : repeat_enable, filter_linear_mipmap;
uniform float wave_uv_scale : hint_range(0.02, 2.0, 0.01) = 0.18;
uniform bool sync_with_global_wind = true;
uniform vec2 wave_direction_a = vec2(1.0, 0.35);
uniform vec2 wave_direction_b = vec2(-0.45, 0.85);
uniform float wave_speed_a : hint_range(0.0, 1.0, 0.005) = 0.045;
uniform float wave_speed_b : hint_range(0.0, 1.0, 0.005) = 0.032;
uniform float vertex_wave_height : hint_range(0.0, 0.3, 0.005) = 0.035;
uniform float normal_perturbation : hint_range(0.0, 1.0, 0.02) = 0.28;

group_uniforms ShoreFoam;
uniform vec4 foam_color : source_color = vec4(0.95, 0.98, 1.0, 0.92);
uniform float foam_distance : hint_range(0.05, 3.0, 0.02) = 0.55;
uniform float foam_edge_softness : hint_range(0.02, 1.0, 0.02) = 0.18;
uniform float foam_noise_cutoff : hint_range(0.0, 0.9, 0.02) = 0.36;

varying vec2 v_uv_a;
varying vec2 v_uv_b;

void vertex() {
	vec3 world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;

	vec2 raw_a = sync_with_global_wind && dot(global_wind_direction, global_wind_direction) > 0.0001
		? global_wind_direction
		: wave_direction_a;
	vec2 dir_a = dot(raw_a, raw_a) > 0.0001 ? normalize(raw_a) : vec2(1.0, 0.0);
	vec2 dir_b = sync_with_global_wind
		? normalize(vec2(-dir_a.y, dir_a.x) * 0.75 + dir_a * 0.35)
		: (dot(wave_direction_b, wave_direction_b) > 0.0001 ? normalize(wave_direction_b) : vec2(0.0, 1.0));
	float spd_mult = sync_with_global_wind ? max(0.25, global_wind_speed * 0.6) : 1.0;

	if (vertex_wave_height > 0.0001) {
		float ripple = sin(dot(world_p.xz, dir_a) * 1.4 + TIME * (wave_speed_a * 28.0 * spd_mult));
		float cross_ripple = cos(world_p.x * 1.1 - world_p.z * 0.9 + TIME * (wave_speed_b * 24.0 * spd_mult));
		VERTEX.y += (ripple * 0.6 + cross_ripple * 0.4) * vertex_wave_height;
	}

	// Dalga kaydırma UV'lerini Vertex Shader'da hesaplayıp Fragment yükünü düşür.
	v_uv_a = world_p.xz * wave_uv_scale + dir_a * (TIME * wave_speed_a * spd_mult);
	v_uv_b = world_p.xz * (wave_uv_scale * 1.38) + dir_b * (TIME * wave_speed_b * spd_mult) + vec2(0.31, 0.67);
}

void fragment() {
	float n_a = texture(wave_noise_a, v_uv_a).r;
	float n_b = texture(wave_noise_b, v_uv_b).r;
	float wave_pattern = (n_a + n_b) * 0.5;

	// Reverse-Z (Godot 4.3+ Forward Plus) uyumlu ve Ortografik/Perspektif kamera dostu derinlik hesabı
	float raw_depth = texture(depth_texture, SCREEN_UV).r;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, raw_depth);
	vec4 bg_view = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	bg_view.xyz /= bg_view.w;
	float water_depth = max(0.0, VERTEX.z - bg_view.z);

	// exp() yerine hızlı rasyonel derinlik eğrisi
	float d_norm = water_depth / max(0.05, depth_fade_distance);
	float depth_ratio = clamp(d_norm / (1.0 + d_norm * 0.65), 0.0, 1.0);
	vec4 base_water = mix(shallow_color, deep_color, depth_ratio);

	// Kıyı / obje kesişim köpüğü (shore foam)
	float inv_foam_dist = max(0.05, foam_distance);
	float shore_factor = 1.0 - smoothstep(0.0, inv_foam_dist, water_depth);
	float foam_signal = shore_factor + (wave_pattern - 0.5) * 0.55;
	float foam_mask = smoothstep(
		foam_noise_cutoff,
		min(1.0, foam_noise_cutoff + max(0.02, foam_edge_softness)),
		foam_signal
	);
	float contact_line = 1.0 - smoothstep(0.0, max(0.03, inv_foam_dist * 0.24), water_depth);
	foam_mask = clamp(max(foam_mask, contact_line * 0.85), 0.0, 1.0);

	// Yüzey ışıldaması + donanım alpha harmanlaması (çift harmanlama ve ekran kopyası yok)
	float surface_sparkle = smoothstep(0.68, 0.88, wave_pattern) * 0.14;
	vec3 water_rgb = base_water.rgb + vec3(surface_sparkle);
	vec3 final_rgb = mix(water_rgb, foam_color.rgb, foam_mask * foam_color.a);

	// Stilize dalga eğimi normal bozulması
	vec3 world_wave_normal = normalize(vec3((n_a - 0.5) * 2.0 * normal_perturbation, 1.0, (n_b - 0.5) * 2.0 * normal_perturbation));
	vec3 view_wave_normal = normalize((VIEW_MATRIX * vec4(world_wave_normal, 0.0)).xyz);
	NORMAL = normalize(mix(NORMAL, view_wave_normal, clamp(normal_perturbation, 0.0, 1.0)));

	ALBEDO = final_rgb;
	ALPHA = clamp(mix(base_water.a, 1.0, foam_mask * 0.9), 0.0, 1.0);
	ROUGHNESS = mix(roughness, 0.65, foam_mask);
	SPECULAR = mix(specular, 0.15, foam_mask);
}
