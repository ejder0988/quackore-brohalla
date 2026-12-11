shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled;

// Sahne geneli senkronize rüzgar parametreleri (isteğe bağlı olarak su dalgalarını yönlendirir)
global uniform vec2 global_wind_direction;
global uniform float global_wind_speed;

uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear_mipmap;

group_uniforms WaterColors;
uniform vec4 shallow_color : source_color = vec4(0.24, 0.72, 0.78, 0.72);
uniform vec4 deep_color : source_color = vec4(0.08, 0.30, 0.48, 0.94);
uniform float depth_fade_distance : hint_range(0.2, 15.0, 0.1) = 3.2;
uniform float refraction_strength : hint_range(0.0, 0.08, 0.002) = 0.015;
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

varying vec3 v_world_pos;

void vertex() {
	vec3 world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 dir_a = sync_with_global_wind && length(global_wind_direction) > 0.0001
		? normalize(global_wind_direction)
		: (length(wave_direction_a) > 0.0001 ? normalize(wave_direction_a) : vec2(1.0, 0.0));
	float spd_mult = sync_with_global_wind ? max(0.25, global_wind_speed * 0.6) : 1.0;

	float ripple = sin(dot(world_p.xz, dir_a) * 1.4 + TIME * (wave_speed_a * 28.0 * spd_mult));
	float cross_ripple = cos(world_p.x * 1.1 - world_p.z * 0.9 + TIME * (wave_speed_b * 24.0 * spd_mult));
	VERTEX.y += (ripple * 0.6 + cross_ripple * 0.4) * vertex_wave_height;

	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 dir_a = sync_with_global_wind && length(global_wind_direction) > 0.0001
		? normalize(global_wind_direction)
		: (length(wave_direction_a) > 0.0001 ? normalize(wave_direction_a) : vec2(1.0, 0.0));
	vec2 dir_b = sync_with_global_wind
		? normalize(vec2(-dir_a.y, dir_a.x) * 0.75 + dir_a * 0.35)
		: (length(wave_direction_b) > 0.0001 ? normalize(wave_direction_b) : vec2(0.0, 1.0));
	float spd_mult = sync_with_global_wind ? max(0.25, global_wind_speed * 0.6) : 1.0;

	vec2 uv_a = v_world_pos.xz * wave_uv_scale + dir_a * (TIME * wave_speed_a * spd_mult);
	vec2 uv_b = v_world_pos.xz * (wave_uv_scale * 1.38) + dir_b * (TIME * wave_speed_b * spd_mult) + vec2(0.31, 0.67);

	float n_a = texture(wave_noise_a, uv_a).r;
	float n_b = texture(wave_noise_b, uv_b).r;
	float wave_pattern = (n_a + n_b) * 0.5;

	// Reverse-Z (Godot 4.3+ Forward Plus) uyumlu ve Ortografik/Perspektif kamera dostu derinlik hesabı
	float raw_depth = texture(depth_texture, SCREEN_UV).r;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, raw_depth);
	vec4 bg_view = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	bg_view.xyz /= bg_view.w;
	// View uzayında kamera -Z yönüne bakar: su yüzeyi (VERTEX.z) arka zeminden (bg_view.z) daha büyüktür.
	float water_depth = max(0.0, VERTEX.z - bg_view.z);

	float depth_ratio = clamp(1.0 - exp(-water_depth / max(0.05, depth_fade_distance)), 0.0, 1.0);
	vec4 base_water = mix(shallow_color, deep_color, depth_ratio);

	// Hafif ekran kırılması (refraction)
	vec2 refract_offset = vec2(n_a - 0.5, n_b - 0.5) * refraction_strength * clamp(water_depth, 0.0, 1.0);
	vec3 bg_color = texture(screen_texture, clamp(SCREEN_UV + refract_offset, vec2(0.001), vec2(0.999))).rgb;

	// Kıyı / obje kesişim köpüğü (shore foam)
	float shore_factor = 1.0 - smoothstep(0.0, max(0.05, foam_distance), water_depth);
	float foam_signal = shore_factor + (wave_pattern - 0.5) * 0.55;
	float foam_mask = smoothstep(
		foam_noise_cutoff,
		min(1.0, foam_noise_cutoff + max(0.02, foam_edge_softness)),
		foam_signal
	);
	// Çok yakın temas çizgisinde ince kesintisiz köpük hattı
	float contact_line = 1.0 - smoothstep(0.0, max(0.03, foam_distance * 0.24), water_depth);
	foam_mask = clamp(max(foam_mask, contact_line * 0.85), 0.0, 1.0);

	// Yüzey ışıldaması ve dalga normalleri
	float surface_sparkle = smoothstep(0.68, 0.88, wave_pattern) * 0.14;
	vec3 water_rgb = mix(bg_color, base_water.rgb, base_water.a) + vec3(surface_sparkle);
	vec3 final_rgb = mix(water_rgb, foam_color.rgb, foam_mask * foam_color.a);

	// Stilize dalga eğimi için dünya uzayından view uzayına dönüştürülmüş normal bozulması
	vec3 world_wave_normal = normalize(vec3((n_a - 0.5) * 2.0 * normal_perturbation, 1.0, (n_b - 0.5) * 2.0 * normal_perturbation));
	vec3 view_wave_normal = normalize((VIEW_MATRIX * vec4(world_wave_normal, 0.0)).xyz);
	NORMAL = normalize(mix(NORMAL, view_wave_normal, clamp(normal_perturbation, 0.0, 1.0)));

	ALBEDO = final_rgb;
	ALPHA = clamp(mix(base_water.a, 1.0, foam_mask * 0.9), 0.0, 1.0);
	ROUGHNESS = mix(roughness, 0.65, foam_mask);
	SPECULAR = mix(specular, 0.15, foam_mask);
}
