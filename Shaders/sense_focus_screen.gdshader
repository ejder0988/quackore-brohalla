shader_type canvas_item;
render_mode unshaded;

// Hissetme (Sense) modu ekran efekti — SenseFocusComponent tarafından sürülür.
// Renk soğutma + desatürasyon (oyuncu çevresi korunur), koyu kenar, kenarda renk kayması,
// oyuncudan yayılan sonar dalgası (ekranı hafifçe büker) ve ekran dışı tehdit yönünde kenar parlaması.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;

uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform vec2 player_uv = vec2(0.5);

uniform float desaturation : hint_range(0.0, 1.0) = 0.5;
uniform vec4 cool_tint : source_color = vec4(0.66, 0.80, 0.94, 1.0);
uniform float focus_radius = 0.14;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.24;
uniform vec4 vignette_color : source_color = vec4(0.01, 0.02, 0.05, 1.0);
uniform float chroma_amount = 0.0035;
uniform float heartbeat = 0.0;
uniform float heartbeat_strength = 0.07;

// Sonar dalgası (ekran yüksekliği birimiyle)
uniform float ripple_front = 0.0;
uniform float ripple_fade = 0.0;
uniform float ripple_width = 0.05;
uniform float ripple_distort = 0.012;
uniform vec4 ripple_color : source_color = vec4(0.0, 0.898, 1.0, 1.0);
uniform float ripple_glow = 0.22;

// Tehdit yönleri (en-boy düzeltilmiş ekran uzayında birim vektör) ve renkleri (a = güç)
uniform int threat_count = 0;
uniform vec2 threat_dirs[8];
uniform vec4 threat_cols[8];
uniform float threat_spread = 0.035;
uniform float threat_edge_width = 0.16;
uniform float threat_glow = 0.85;

void fragment() {
	vec2 uv = SCREEN_UV;
	float aspect = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	vec2 rel = (uv - player_uv) * vec2(aspect, 1.0);
	float r = length(rel);
	vec2 rd = r > 0.0001 ? rel / r : vec2(0.0, -1.0);

	// --- Sonar dalgası: ön cephede hafif kırılma + ince parlak bant
	float ring = 0.0;
	vec2 distort = vec2(0.0);
	if (ripple_fade > 0.001) {
		float d = r - ripple_front;
		float band = exp(-(d * d) / (ripple_width * ripple_width));
		// Ön cephenin arkasında kalan kısa iz
		float wake = exp(-max(-d, 0.0) * 9.0) * step(d, 0.0) * 0.35;
		ring = (band + wake * 0.4) * ripple_fade;
		distort = -(rd / vec2(aspect, 1.0)) * band * ripple_fade * ripple_distort;
	}

	// --- Kenar maskesi ve renk kayması
	vec2 c = (uv - 0.5) * 2.0;
	float edge = smoothstep(0.45, 1.35, length(c * vec2(1.0, 1.08)));
	vec2 suv = uv + distort;
	float ca = chroma_amount * edge * intensity;
	vec3 col;
	col.r = textureLod(screen_tex, suv + c * ca, 0.0).r;
	col.g = textureLod(screen_tex, suv, 0.0).g;
	col.b = textureLod(screen_tex, suv - c * ca, 0.0).b;

	// --- Soğuk desatürasyon (oyuncu çevresi renkli kalır: "odak balonu")
	float focus = smoothstep(focus_radius, focus_radius + 0.45, r);
	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	vec3 graded = mix(vec3(lum), vec3(lum) * cool_tint.rgb * 1.22, 0.65);
	col = mix(col, graded, desaturation * intensity * mix(0.2, 1.0, focus));

	// --- Koyu kenar + kalp atışı
	float vig = clamp(edge * (vignette_strength + heartbeat * heartbeat_strength), 0.0, 1.0) * intensity;
	col = mix(col, vignette_color.rgb, vig);

	// --- Dalga parıltısı
	col += ripple_color.rgb * ring * ripple_glow;

	// --- Ekran dışı tehdit yönünde kenar parlaması
	float bx = min(uv.x, 1.0 - uv.x) * aspect;
	float by = min(uv.y, 1.0 - uv.y);
	float border = min(bx, by);
	float bmask = 1.0 - smoothstep(0.0, threat_edge_width, border);
	bmask *= bmask;
	for (int i = 0; i < 8; i++) {
		if (i >= threat_count) {
			break;
		}
		vec4 tc = threat_cols[i];
		if (tc.a <= 0.001) {
			continue;
		}
		float align = dot(rd, threat_dirs[i]);
		float wedge = exp(-(1.0 - align) / threat_spread);
		float halo = exp(-(1.0 - align) / (threat_spread * 4.0));
		col += tc.rgb * (wedge * bmask * threat_glow + halo * edge * 0.10) * tc.a;
	}

	COLOR = vec4(col, 1.0);
}
