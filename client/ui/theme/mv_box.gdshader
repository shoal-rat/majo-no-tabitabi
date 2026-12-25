// One sheet of the sketchbook (ui/widgets/mv_box.gd): a rounded rect with a linear or radial fill, a radial highlight,
// a tiled grain (paper multiply / starfield over), up to three inset hairlines, an inner shade, a left edge bar and two
// drop shadows. By hand on top of that: the sheet is cut or torn (`edge`, `torn`), the fill is a watercolour wash
// (`wash`), the lines are drawn with a pen (`hand`) and a frame is ruled over it (`rule`), its lines crossing at the
// corners. Lengths are in design units (the node's local space).
shader_type canvas_item;

uniform vec2 box_size = vec2(100.0);
uniform vec4 radius = vec4(0.0);                  // tl tr br bl
uniform int fill_kind = 1;                        // 0 none, 1 linear, 2 radial
uniform vec4 fill0 : source_color = vec4(1.0);
uniform vec4 fill1 : source_color = vec4(1.0);
uniform vec4 fill2 : source_color = vec4(1.0);
uniform float fill_mid = -1.0;                    // position of fill1; < 0 = two stops (fill0 -> fill1)
uniform float fill_start = 0.0;                   // where the first stop sits
uniform float fill_end = 1.0;                     // where the last stop sits (css `#x 75%`)
uniform float fill_angle = 180.0;                 // css angle: 180 = to bottom, 90 = to right
uniform vec2 rad_center = vec2(0.5);
uniform vec2 rad_size = vec2(0.5);                // radii as fractions of the box
uniform vec4 glow_c : source_color = vec4(0.0);  // radial highlight over the fill
uniform vec2 glow_center = vec2(0.5, 0.42);
uniform vec2 glow_size = vec2(0.85, 0.75);
uniform float glow_end = 0.7;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform int grain_mode = 0;                       // 0 off, 1 multiply, 2 over
uniform float grain_px = 256.0;
uniform float grain_alpha = 1.0;
uniform vec2 ring_a = vec2(0.0);                  // inset, width
uniform vec4 ring_a_c : source_color = vec4(0.0);
uniform vec2 ring_b = vec2(0.0);
uniform vec4 ring_b_c : source_color = vec4(0.0);
uniform vec2 ring_c = vec2(0.0);
uniform vec4 ring_c_c : source_color = vec4(0.0);
uniform float inner = 0.0;                        // inner shade reach
uniform vec4 inner_c : source_color = vec4(0.0);
uniform float top_hi = 0.0;                       // css `inset 0 1u 0 rgba(255,255,255,a)`: a highlight line under the top edge
uniform vec4 top_hi_c : source_color = vec4(0.0);
uniform float bar_left = 0.0;
uniform vec4 bar_left_c : source_color = vec4(0.0);
uniform vec2 sh_off = vec2(0.0);
uniform float sh_blur = 0.0;
uniform vec4 sh_c : source_color = vec4(0.0);
uniform vec2 sh2_off = vec2(0.0);
uniform float sh2_blur = 0.0;
uniform vec4 sh2_c : source_color = vec4(0.0);
uniform vec2 out_a = vec2(0.0);                   // outer rings (css `0 0 0 Nu color`): start, width outside the edge
uniform vec4 out_a_c : source_color = vec4(0.0);
uniform vec2 out_b = vec2(0.0);
uniform vec4 out_b_c : source_color = vec4(0.0);
uniform vec2 out_c = vec2(0.0);
uniform vec4 out_c_c : source_color = vec4(0.0);

uniform sampler2D pigment : repeat_enable, filter_linear_mipmap;   // r blooms, g grains, b the unsteady hand; 0.5 = nothing
uniform vec2 seed = vec2(0.0);                    // where on the pigment tile this sheet was cut
uniform float edge = 0.0;                         // the scissors wander by this much
uniform vec4 torn = vec4(0.0);                    // left, top, right, bottom: that side is torn, so deep
uniform float wash = 0.0;                         // 0..1: how much of a watercolour wash the fill is
uniform float wash_rim = 6.0;                     // the band at the edge where the pigment dried darker
uniform float hand = 0.0;                         // the pen wanders by this much on the rings
uniform vec4 rule = vec4(0.0);                    // ruled frame: inset, line width, overshoot at the corners, gap to a second thinner line (0 none)
uniform vec4 rule_c : source_color = vec4(0.0);
uniform sampler2D pic : filter_linear_mipmap;     // a painting instead of the fill, cropped to the box
uniform float pic_on = 0.0;
uniform float pic_aspect = 1.5;

varying vec2 lp;

void vertex() {
	lp = VERTEX;
}

float sd(vec2 p) {
	vec2 c = box_size * 0.5;
	vec2 q = p - c;
	float r = q.x < 0.0 ? (q.y < 0.0 ? radius.x : radius.w) : (q.y < 0.0 ? radius.y : radius.z);
	r = min(r, min(c.x, c.y));
	vec2 d = abs(q) - c + r;
	return min(max(d.x, d.y), 0.0) + length(max(d, vec2(0.0))) - r;
}

vec4 grad(float t) {
	t = clamp((t - fill_start) / max(fill_end - fill_start, 1e-4), 0.0, 1.0);
	if (fill_mid < 0.0) return mix(fill0, fill1, t);
	if (t < fill_mid) return mix(fill0, fill1, t / max(fill_mid, 1e-4));
	return mix(fill1, fill2, (t - fill_mid) / max(1.0 - fill_mid, 1e-4));
}

vec4 over(vec4 dst, vec4 src) {
	float a = src.a + dst.a * (1.0 - src.a);
	if (a < 1e-5) return vec4(0.0);
	return vec4((src.rgb * src.a + dst.rgb * dst.a * (1.0 - src.a)) / a, a);
}

float band(float rd, vec2 r, float aa) {
	if (r.y <= 0.0) return 0.0;
	return clamp(min(rd - r.x, r.x + r.y - rd) / aa + 0.5, 0.0, 1.0);
}

float drop(vec2 off, float blur) {
	float ds = sd(lp - off);
	return 1.0 / (1.0 + exp(3.4 * ds / max(blur, 0.5)));
}

// one ruled line: a along it (0..len), b across it
float pen(float a, float b, float len, float w, float over, float k, float aa) {
	vec3 n = textureLod(pigment, vec2(a / 230.0, k * 0.37) + seed, 0.0).rgb;
	float y = b + (n.b - 0.5) * 1.5;
	float ww = w * (0.62 + 0.76 * n.r);
	float s = clamp((ww * 0.5 - abs(y)) / aa + 0.5, 0.0, 1.0);
	float o0 = over * (0.25 + 0.9 * fract(k * 7.13 + seed.x * 3.0));
	float o1 = over * (0.25 + 0.9 * fract(k * 3.71 + seed.y * 5.0));
	s *= clamp((a + o0) / 5.0, 0.0, 1.0) * clamp((len + o1 - a) / 5.0, 0.0, 1.0);
	return s * clamp(0.62 + 0.9 * n.r, 0.55, 1.0);
}

float frame_lines(float inset, float w, float over, float k, float aa) {
	vec2 L = box_size - 2.0 * inset;
	vec2 q = lp - inset;
	float s = pen(q.x, q.y, L.x, w, over, k, aa);
	s = max(s, pen(q.x, q.y - L.y, L.x, w, over, k + 1.0, aa));
	s = max(s, pen(q.y, q.x, L.y, w, over, k + 2.0, aa));
	return max(s, pen(q.y, q.x - L.x, L.y, w, over, k + 3.0, aa));
}

void fragment() {
	vec4 vc = COLOR;
	float d = sd(lp);
	float aa = max(fwidth(lp.x), 1e-3);
	float fibre = 0.0;
	if (edge > 0.0) d += (texture(pigment, lp / 230.0 + seed).b - 0.5) * 2.4 * edge;
	if (torn != vec4(0.0)) {
		vec4 near = 1.0 - smoothstep(vec4(0.0), vec4(10.0), vec4(lp.x, lp.y, box_size.x - lp.x, box_size.y - lp.y));
		vec4 t4 = torn * near;
		float t = max(max(t4.x, t4.y), max(t4.z, t4.w));
		float rag = texture(pigment, lp / 170.0 + seed.yx).b * 0.75 + texture(pigment, lp / 47.0 + seed).b * 0.45;
		d += t * rag;
		fibre = clamp(t, 0.0, 1.0) * (1.0 - smoothstep(0.0, 1.1 + 2.6 * rag, -d));
	}
	float cover = clamp(0.5 - d / aa, 0.0, 1.0);
	vec2 uv = lp / box_size;

	vec4 col = vec4(0.0);
	if (fill_kind == 1) {
		float ang = radians(fill_angle);
		vec2 dir = vec2(sin(ang), -cos(ang));
		float L = abs(box_size.x * dir.x) + abs(box_size.y * dir.y);
		col = grad(dot(lp - box_size * 0.5, dir) / max(L, 1e-3) + 0.5);
	} else if (fill_kind == 2) {
		col = grad(length((uv - rad_center) / max(rad_size, vec2(1e-4))));
	}
	if (pic_on > 0.0) {
		float ar = box_size.x / max(box_size.y, 1e-3) / pic_aspect;
		col = mix(col, texture(pic, (uv - 0.5) * vec2(min(ar, 1.0), min(1.0 / ar, 1.0)) + 0.5), pic_on);
	}
	if (wash > 0.0) {
		vec3 n = texture(pigment, lp / 340.0 + seed).rgb;
		float grains = texture(pigment, lp / 256.0 + seed.yx).g - 0.5;
		float gather = 1.0 - smoothstep(0.0, wash_rim * (0.55 + 0.9 * n.b), -d);
		float dens = 1.0 + wash * ((n.r - 0.5) * 1.05 + grains * 0.34 + gather * 0.55);
		col.rgb = pow(max(col.rgb, vec3(0.001)), vec3(max(dens, 0.25)));
		col.a = clamp(col.a * mix(1.0, dens, 0.35 * wash), 0.0, 1.0);
	}
	if (grain_mode == 1) {
		vec3 g = texture(grain, lp / grain_px).rgb;
		col.rgb = mix(col.rgb, col.rgb * g, grain_alpha);
	} else if (grain_mode == 2) {
		vec4 g = texture(grain, lp / grain_px);
		g.a *= grain_alpha;
		col = over(col, g);
	}
	if (glow_c.a > 0.0) {
		float t = length((uv - glow_center) / max(glow_size, vec2(1e-4))) / max(glow_end, 1e-4);
		col = over(col, vec4(glow_c.rgb, glow_c.a * clamp(1.0 - t, 0.0, 1.0)));
	}
	float rd = -d;
	if (inner > 0.0 && inner_c.a > 0.0) {
		float s = 1.0 - clamp(rd / inner, 0.0, 1.0);
		col = over(col, vec4(inner_c.rgb, inner_c.a * s * s * 0.9));
	}
	if (bar_left > 0.0 && bar_left_c.a > 0.0) {
		float b = clamp((bar_left - lp.x) / aa + 0.5, 0.0, 1.0);
		col = over(col, vec4(bar_left_c.rgb, bar_left_c.a * b));
	}
	if (top_hi > 0.0 && top_hi_c.a > 0.0) {
		float b = clamp((top_hi - lp.y) / aa + 0.5, 0.0, 1.0) * clamp(lp.y / aa + 0.5, 0.0, 1.0);
		col = over(col, vec4(top_hi_c.rgb, top_hi_c.a * b));
	}
	float ink = 1.0;
	float line = rd;
	if (hand > 0.0) {
		vec3 n = texture(pigment, lp / 200.0 + seed.yx + 0.31).rgb;
		line += (n.b - 0.5) * 2.0 * hand;
		ink = clamp(0.55 + 0.95 * n.r, 0.4, 1.0);
	}
	col = over(col, vec4(ring_c_c.rgb, ring_c_c.a * ink * band(line, ring_c, aa)));
	col = over(col, vec4(ring_b_c.rgb, ring_b_c.a * ink * band(line, ring_b, aa)));
	col = over(col, vec4(ring_a_c.rgb, ring_a_c.a * ink * band(line, ring_a, aa)));
	if (rule.y > 0.0 && rule_c.a > 0.0) {
		float r = frame_lines(rule.x, rule.y, rule.z, 1.0, aa);
		if (rule.w > 0.0) r = max(r, 0.8 * frame_lines(rule.x + rule.w, rule.y * 0.55, rule.z * 0.4, 9.0, aa));
		col = over(col, vec4(rule_c.rgb, rule_c.a * r));
	}
	if (fibre > 0.0) col.rgb = mix(col.rgb, vec3(1.0, 0.985, 0.95), fibre * 0.85);
	col.a *= cover;

	// outside: drop shadows and the outer ring, under the box
	vec4 under = vec4(0.0);
	if (sh2_c.a > 0.0) under = over(under, vec4(sh2_c.rgb, sh2_c.a * drop(sh2_off, sh2_blur)));
	if (sh_c.a > 0.0) under = over(under, vec4(sh_c.rgb, sh_c.a * drop(sh_off, sh_blur)));
	under = over(under, vec4(out_c_c.rgb, out_c_c.a * band(d, out_c, aa)));
	under = over(under, vec4(out_b_c.rgb, out_b_c.a * band(d, out_b, aa)));
	under = over(under, vec4(out_a_c.rgb, out_a_c.a * band(d, out_a, aa)));
	under.a *= 1.0 - cover;
	vec4 outc = over(under, col);
	COLOR = vec4(outc.rgb, outc.a) * vc;
}
