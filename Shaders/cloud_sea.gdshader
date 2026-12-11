shader_type spatial;
render_mode unshaded, depth_draw_never, cull_back;

// Alt katman "Bulut Denizi" (Sea of Clouds) için hafif, 2 katmanlı kayan gürültü ve dairesel sönümleme shader'ı.

group_uniforms CloudTextures;
uniform sampler2D cloud_noise_a : repeat_enable, filter_linear_mipmap;
uniform sampler2D cloud_noise_b : repeat_enable, filter_linear_mipmap;

group_uniforms Motion;
uniform float cloud_speed : hint_range(0.0, 0.2, 0.001) = 0.014;
uniform vec2 layer_a_dir = vec2(1.0, 0.35);
uniform vec2 layer_b_dir = vec2(-0.55, 0.85);
uniform float layer_a_scale : hint_range(0.5, 16.0, 0.1) = 3.2;
uniform float layer_b_scale : hint_range(0.5, 24.0, 0.1) = 5.4;
uniform float layer_b_speed_ratio : hint_range(0.1, 2.5, 0.05) = 0.62;

group_uniforms Appearance;
uniform vec4 cloud_highlight_color : source_color = vec4(1.0, 0.99, 0.96, 1.0);
uniform vec4 cloud_mid_color : source_color = vec4(0.92, 0.95, 0.99, 1.0);
uniform vec4 cloud_shadow_color : source_color = vec4(0.74, 0.84, 0.94, 1.0);
uniform float cloud_density : hint_range(0.0, 1.5, 0.02) = 0.72;
uniform float cloud_softness : hint_range(0.05, 0.6, 0.01) = 0.26;
uniform float max_alpha : hint_range(0.0, 1.0, 0.02) = 0.88;

group_uniforms RadialFade;
uniform float radial_fade_start : hint_range(0.1, 0.95, 0.01) = 0.42;
uniform float radial_fade_end : hint_range(0.2, 1.0, 0.01) = 0.96;
uniform float edge_noise_breakup : hint_range(0.0, 0.35, 0.01) = 0.12;

varying vec2 v_uv_a;
varying vec2 v_uv_b;
varying vec2 v_centered_uv;

void vertex() {
	v_centered_uv = (UV - vec2(0.5)) * 2.0;

	float len_a = dot(layer_a_dir, layer_a_dir);
	vec2 dir_a = len_a > 0.0001 ? layer_a_dir * inversesqrt(len_a) : vec2(1.0, 0.0);
	float len_b = dot(layer_b_dir, layer_b_dir);
	vec2 dir_b = len_b > 0.0001 ? layer_b_dir * inversesqrt(len_b) : vec2(0.0, 1.0);

	v_uv_a = UV * layer_a_scale + dir_a * (TIME * cloud_speed);
	v_uv_b = UV * layer_b_scale + dir_b * (TIME * cloud_speed * layer_b_speed_ratio) + vec2(0.37, 0.61);
}

void fragment() {
	float n_a = texture(cloud_noise_a, v_uv_a).r;
	float n_b = texture(cloud_noise_b, v_uv_b).r;

	// İki farklı hız ve yönde kayan bulut dalgalarını yumuşakça harmanla
	float billow = n_a * 0.62 + n_b * 0.38;
	float crest = clamp((n_a * 0.55 + n_b * 0.45) * 1.15 - 0.12, 0.0, 1.0);

	// Yoğunluk eşiği: cloud_density arttıkça bulut örtüsü genişler ve dolgunlaşır
	float threshold = clamp(1.0 - cloud_density * 0.68, 0.05, 0.92);
	float lo = clamp(threshold - cloud_softness, 0.0, 0.98);
	float hi = clamp(threshold + cloud_softness, lo + 0.02, 1.0);
	float cloud_mask = smoothstep(lo, hi, billow);

	// Kenarları kare bitirmek yerine gürültüyle kırılmış yumuşak dairesel sönümleme
	float radial_dist = length(v_centered_uv);
	float noisy_dist = radial_dist + (0.5 - n_b) * edge_noise_breakup;
	float radial_fade = 1.0 - smoothstep(radial_fade_start, max(radial_fade_end, radial_fade_start + 0.05), noisy_dist);

	float final_alpha = cloud_mask * radial_fade * max_alpha;
	if (final_alpha <= 0.004) {
		discard;
	}

	// Bulut gövdesinde güneş alan tepe <-> pastel gölge çukuru renk geçişi
	vec3 low_to_mid = mix(cloud_shadow_color.rgb, cloud_mid_color.rgb, smoothstep(0.15, 0.62, billow));
	vec3 cloud_col = mix(low_to_mid, cloud_highlight_color.rgb, smoothstep(0.55, 0.92, crest));

	ALBEDO = cloud_col;
	ALPHA = final_alpha;
}
