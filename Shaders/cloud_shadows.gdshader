shader_type spatial;
render_mode blend_mul, depth_draw_never, depth_test_disabled, cull_disabled, unshaded, fog_disabled;

// Yedek tam ekran bulut gölgesi shader'ı (varsayılan olarak zemin shader'ındaki hafif sürüm kullanılır).
uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D cloud_noise : repeat_enable, filter_linear_mipmap;

uniform vec4 shadow_tint : source_color = vec4(0.62, 0.70, 0.84, 1.0);
uniform float shadow_opacity : hint_range(0.0, 0.85, 0.01) = 0.32;
uniform float cloud_scale : hint_range(0.005, 0.15, 0.001) = 0.028;
uniform float cloud_coverage : hint_range(0.1, 0.9, 0.01) = 0.52;
uniform float cloud_softness : hint_range(0.02, 0.4, 0.01) = 0.18;
uniform vec2 wind_direction = vec2(1.0, 0.45);
uniform float wind_speed : hint_range(0.0, 0.2, 0.002) = 0.018;
uniform float wall_shadow_factor : hint_range(0.0, 1.0, 0.02) = 0.25;
uniform vec3 sun_direction = vec3(0.166, -0.766, -0.621);
uniform float fade_distance_start : hint_range(5.0, 120.0, 1.0) = 28.0;
uniform float fade_distance_end : hint_range(10.0, 180.0, 1.0) = 54.0;

varying vec2 v_drift_1;
varying vec2 v_drift_2;
varying vec2 v_sun_proj;
varying vec2 v_cloud_bounds;

void vertex() {
	POSITION = vec4(VERTEX.xy, 0.5, 1.0);
	float sun_y = min(sun_direction.y, -0.25);
	v_sun_proj = sun_direction.xz / sun_y;

	float w_len_sq = dot(wind_direction, wind_direction);
	vec2 wind_dir = w_len_sq > 0.0001 ? wind_direction * inversesqrt(w_len_sq) : vec2(1.0, 0.0);
	vec2 w_step = wind_dir * (TIME * wind_speed);
	v_drift_1 = w_step;
	v_drift_2 = vec2(w_step.x * 0.65 - w_step.y * 0.18, w_step.y * 0.65 + w_step.x * 0.18) + vec2(0.37, 0.71);

	float lo = clamp(cloud_coverage - cloud_softness, 0.0, 0.99);
	float hi = clamp(cloud_coverage + cloud_softness, lo + 0.01, 1.0);
	v_cloud_bounds = vec2(lo, hi);
}

void fragment() {
	float raw_depth = texture(depth_texture, SCREEN_UV).r;
	if (raw_depth <= 0.00001) {
		discard;
	}

	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, raw_depth);
	vec4 view_pos = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	view_pos.xyz /= view_pos.w;

	float view_dist = -view_pos.z;
	float dist_fade = 1.0 - smoothstep(fade_distance_start, max(fade_distance_end, fade_distance_start + 1.0), view_dist);
	if (dist_fade <= 0.001) {
		discard;
	}

	vec4 world_pos = INV_VIEW_MATRIX * vec4(view_pos.xyz, 1.0);

	vec3 surf_normal = cross(dFdx(world_pos.xyz), dFdy(world_pos.xyz));
	float n_len_sq = dot(surf_normal, surf_normal);
	float up_factor = n_len_sq > 0.0000001 ? abs(surf_normal.y * inversesqrt(n_len_sq)) : 1.0;
	float slope_mask = mix(wall_shadow_factor, 1.0, smoothstep(0.15, 0.65, up_factor));

	vec2 base_uv = (world_pos.xz - world_pos.y * v_sun_proj) * cloud_scale;
	float n1 = texture(cloud_noise, base_uv + v_drift_1).r;
	float n2 = texture(cloud_noise, base_uv * 1.65 + v_drift_2).r;
	float cloud_density = n1 * 0.68 + n2 * 0.32;

	float cloud_mask = smoothstep(v_cloud_bounds.x, v_cloud_bounds.y, cloud_density);
	float final_shadow = clamp(cloud_mask * slope_mask * dist_fade * shadow_opacity, 0.0, 0.85);
	ALBEDO = mix(vec3(1.0), shadow_tint.rgb, final_shadow);
	ALPHA = 1.0;
}
