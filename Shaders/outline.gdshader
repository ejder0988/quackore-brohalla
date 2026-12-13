shader_type spatial;
render_mode unshaded, cull_disabled;

uniform sampler2D sprite_texture : source_color, filter_nearest;
uniform float alpha_threshold : hint_range(0.0, 1.0) = 0.1;
// 0: Kapalı, 1: Tam Billboard, 2: Y-Billboard (Sadece yatay döner)
uniform int billboard_mode : hint_enum("Disabled", "Enabled", "Y-Billboard") = 2;

instance uniform vec4 outline_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
instance uniform float outline_width : hint_range(0.0, 10.0) = 1.0;
instance uniform vec4 flash_color : source_color = vec4(1.0, 0.15, 0.15, 1.0);
instance uniform float flash_modifier : hint_range(0.0, 1.0) = 0.0;

// Sprite sheet (hframes / vframes) kullanıldığında komşu kareden taşmayı önler.
instance uniform vec2 frame_uv_min = vec2(0.0, 0.0);
instance uniform vec2 frame_uv_max = vec2(1.0, 1.0);

float sample_frame_alpha(vec2 uv) {
	if (uv.x < frame_uv_min.x || uv.x > frame_uv_max.x || uv.y < frame_uv_min.y || uv.y > frame_uv_max.y) {
		return 0.0;
	}
	return texture(sprite_texture, uv).a;
}

// Darbe eğimi (Game Feel): sprite'ın üst kısmı yumruk yönüne yatar, alt kenar (ayaklar) sabit kalır.
// Billboard öncesi yerel uzayda uygulanır; yerel +X her zaman kamera sağıdır (flip_h UV'yi çevirir).
instance uniform float impact_skew = 0.0;
instance uniform float skew_pivot_y = 0.0;

void vertex() {
	VERTEX.x += (VERTEX.y - skew_pivot_y) * impact_skew;
	if (billboard_mode == 1) {
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
			INV_VIEW_MATRIX[0],
			INV_VIEW_MATRIX[1],
			INV_VIEW_MATRIX[2],
			MODEL_MATRIX[3]
		);
		MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
			vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
			vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
			vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
			vec4(0.0, 0.0, 0.0, 1.0)
		);
	} else if (billboard_mode == 2) {
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
			vec4(normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz)), 0.0),
			vec4(0.0, 1.0, 0.0, 0.0),
			vec4(normalize(cross(INV_VIEW_MATRIX[0].xyz, vec3(0.0, 1.0, 0.0))), 0.0),
			MODEL_MATRIX[3]
		);
		MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
			vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
			vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
			vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
			vec4(0.0, 0.0, 0.0, 1.0)
		);
	}
}

void fragment() {
	vec4 tex_color = texture(sprite_texture, UV);
	vec2 pixel_size = vec2(1.0) / vec2(textureSize(sprite_texture, 0));
	vec2 size = pixel_size * outline_width;

	float outline = 0.0;
	if (outline_width > 0.001) {
		outline += sample_frame_alpha(UV + vec2(-size.x, 0.0));
		outline += sample_frame_alpha(UV + vec2(size.x, 0.0));
		outline += sample_frame_alpha(UV + vec2(0.0, -size.y));
		outline += sample_frame_alpha(UV + vec2(0.0, size.y));
		outline += sample_frame_alpha(UV + vec2(-size.x, -size.y));
		outline += sample_frame_alpha(UV + vec2(size.x, -size.y));
		outline += sample_frame_alpha(UV + vec2(-size.x, size.y));
		outline += sample_frame_alpha(UV + vec2(size.x, size.y));
		outline = min(outline, 1.0);
	}

	if (tex_color.a < alpha_threshold && outline > alpha_threshold) {
		ALBEDO = mix(outline_color.rgb, flash_color.rgb, flash_modifier * 0.5);
		ALPHA = outline_color.a * COLOR.a;
	} else {
		ALBEDO = mix(tex_color.rgb * COLOR.rgb, flash_color.rgb, flash_modifier);
		ALPHA = tex_color.a * COLOR.a;
	}
}
