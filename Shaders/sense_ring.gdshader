shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

// Hissetme modu zemin halkası (nabız ve pusula). Düz PlaneMesh üzerinde UV mesafesiyle çizilir.

uniform vec4 ring_color : source_color = vec4(0.0, 0.898, 1.0, 1.0);
uniform float extent = 4.0;      // Plane yarı genişliği (m)
uniform float radius = 1.0;      // Halka yarıçapı (m)
uniform float width = 0.06;      // Halka kalınlığı (m)
uniform float alpha = 0.0;
uniform float softness = 0.6;
uniform float inner_fill = 0.0;  // Halkanın içinde silik dolgu (nabız izi)

void fragment() {
	float d = length(UV - vec2(0.5)) * 2.0 * extent;
	float half_w = width * 0.5;
	float aa = fwidth(d) * 1.5;
	float band = 1.0 - smoothstep(half_w, half_w + aa + width * softness, abs(d - radius));
	float fill = inner_fill * smoothstep(radius * 0.35, radius, d) * step(d, radius);
	ALBEDO = ring_color.rgb;
	ALPHA = clamp((band + fill) * alpha * ring_color.a, 0.0, 1.0);
}
