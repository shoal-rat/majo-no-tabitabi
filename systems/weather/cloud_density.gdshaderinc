// The cloud deck's density at a world point (web render/cloudVolume.js cloudDensityFiltered at footprint 1): the same
// field as render/sky.gdshader's cloud_density (keep the two in step). Shared by the deck over the world
// (cloud_veil.gdshader) and the sun-column survey under it (cloud_column.gdshader). Needs render/look.gdshaderinc.

uniform sampler2D noise4 : filter_linear_mipmap, repeat_enable;
uniform sampler3D cloud3d : filter_linear, repeat_enable;
uniform vec4 cloud_shape = vec4(0.52, 0.4, 1.0, 0.0);   // threshold, sheet fraction, extinction, billow phase

const float CLOUD_DEPTH = 66.0;

float cloud_density(vec3 p) {
	float h = (p.y - mv_cloud.y) / CLOUD_DEPTH;
	if (h <= 0.0 || h >= 1.0) return 0.0;
	float weather = mv_cloud_macro_lod(noise4, p.xz, 0.0);
	vec2 adv = p.xz + mix(mv_cloud_flow.xy, mv_cloud_flow.zw, h * (0.5 + 0.5 * h));
	vec3 v = vec3(adv.x, 125.0 + h * 108.0, adv.y) / 330.0;
	float billow = textureLod(cloud3d, v + vec3(0.0, cloud_shape.w * 0.3, 0.0), 0.0).r;
	float detail = textureLod(cloud3d, v * 3.13 + vec3(0.17, cloud_shape.w, 0.45), 0.0).r;
	float shape_k = mix(0.31, 0.22, cloud_shape.y);
	float ruffle = mix(0.55, 0.26, cloud_shape.y);
	float body = weather - mv_cloud.x + ruffle * (billow - 0.45) + 0.105 * (detail - 0.5);
	float d = smoothstep(-0.022, 0.115, body - shape_k * h * h);
	return d * smoothstep(0.0, 0.15, h) * (1.0 - smoothstep(0.8, 1.0, h)) * cloud_shape.z;
}
