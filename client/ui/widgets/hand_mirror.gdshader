shader_type canvas_item;
render_mode unshaded;

// The source is always unmirrored. Warp inside the cheek ellipse only.
// This pass is exclusive to the preview and never feeds the pose recognizer.
uniform vec4 face;
uniform vec2 tip = vec2(-1.0);
uniform bool guide = false;
uniform float beauty : hint_range(0.0,1.0) = 0.0;

void fragment() {
	vec2 uv = vec2(1.0-UV.x, UV.y);
	vec2 local = (uv - face.xy) / max(face.zw, vec2(0.001));
	float skin = (1.0-smoothstep(0.32, 0.58, length(local))) * step(0.04,face.z);
	float jaw = smoothstep(-0.15,0.18,local.y) * (1.0-smoothstep(0.25,0.58,local.y));
	jaw *= 1.0-smoothstep(0.32,0.66,abs(local.x));
	uv.x += local.x * face.z * jaw * beauty * 0.095;
	vec3 raw = texture(TEXTURE,uv).rgb;
	vec3 col = raw;
	if (beauty > 0.0 && skin > 0.0) {
		vec3 sum = raw;
		float total = 1.0;
		for (int i = 0; i < 8; i++) {
			float a = float(i) * 0.78539816;
			vec2 delta = vec2(cos(a),sin(a)) * TEXTURE_PIXEL_SIZE * 1.7;
			vec3 sample_col = texture(TEXTURE,uv + delta).rgb;
			vec3 diff = sample_col - raw;
			float w = exp(-dot(diff,diff)*54.0);
			sum += sample_col*w;
			total += w;
		}
		vec3 soft = sum/total;
		soft += soft*(1.0-soft)*vec3(0.19,0.16,0.14);
		col = mix(raw,soft,skin*beauty);
	}
	if (guide || tip.x >= 0.0) {
		// Mark the safe right-shoulder area in the reflected image. Use source
		// pixels so the four corners stay square for both wide and 4:3 feeds.
		vec2 wh = 1.0 / TEXTURE_PIXEL_SIZE;
		float side = min(wh.x * 0.48, wh.y * 0.90);
		vec2 centre = vec2(0.02 * wh.x + side * 0.5, 0.47 * wh.y);
		if (guide) {
			vec2 d = abs(uv * wh - centre) - vec2(side * 0.46);
			float edge = 1.0 - smoothstep(0.55, 1.5, abs(max(d.x,d.y)));
			col = mix(col, vec3(1.0,0.87,0.64), edge*smoothstep(-10.0,-7.0,min(d.x,d.y))*0.84);
		}
		if (tip.x >= 0.0) {
			// Use the very same mirrored guide coordinates as the cursor.
			vec2 pin = centre + (vec2(1.0-tip.x, tip.y)-0.5) * side;
			float ring = abs(length(uv*wh-pin)-4.5);
			col = mix(col, vec3(0.035,0.24,0.29), 1.0-smoothstep(1.2,2.1,ring));
			col = mix(col, vec3(0.53,1.0,0.90), 1.0-smoothstep(0.4,1.1,ring));
		}
	}
	COLOR = vec4(col,1.0);
}
