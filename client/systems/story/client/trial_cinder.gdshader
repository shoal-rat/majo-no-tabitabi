shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
#include "res://render/local.gdshaderinc"
#include "res://render/colour_space.gdshaderinc"
// Red is depth beneath the cold plate, green is the plate's tone. Keep
// the channels as data. The chipped edge and the hot core share one mesh.
MV_LOCAL vec4 heat; // clock, intensity, fragment, spare
varying vec3 fissure;
varying vec3 spin;

void vertex() {
	fissure = COLOR.rgb;
	spin = heat.xyz;
}

void fragment() {
	float rim = smoothstep(.44, .99, fissure.r);
	float flicker = .74 + .20*sin(spin.x*19. + fissure.b*11. + 2.4*fissure.r);
	float warm = clamp(spin.y*(.9 + .55*flicker), 0., 1.);
	vec3 shale = mix(vec3(.028,.014,.039), vec3(.32,.147,.079), fissure.g);
	shale += vec3(.18,.034,.007)*warm*fissure.g;
	vec3 fire = mix(vec3(.68,.045,.004), vec3(2.4,.74,.056), rim*flicker);
	fire += vec3(1.,.49,.21)*smoothstep(.76,.98,fissure.r);
	vec3 col = mix(shale, fire, warm*smoothstep(.04,.44,fissure.r));
	col += vec3(.24,.09,.028)*spin.z*fissure.g;
	ALBEDO = mv_surface_out(col);
}
