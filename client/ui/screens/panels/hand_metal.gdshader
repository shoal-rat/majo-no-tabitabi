shader_type spatial;
render_mode unshaded, cull_disabled;
uniform vec3 alloy = vec3(.94,.73,.32);
uniform bool cut_gem = false;
void fragment(){
	vec3 n=normalize(NORMAL);
	float k=dot(n,normalize(vec3(-.2,.82,.39)));
	float v=clamp(dot(VIEW,n),0.,1.);
	float fres=pow(1.-v,2.6);
	float shine=pow(max(0.,cos(k*9.-1.+VERTEX.x*.85)),13.);
	float glint=pow(max(0.,cos(k*19.+v*3.+TIME*.28)),25.);
	vec3 col=alloy*(.46+.47*max(k,0.)+.24*fres+.19*sin(7.*k))+vec3(.34,.49,.79)*(.13+.29*fres);
	col+=vec3(1.,.95,.79)*(.62*shine+.25*glint);
	if(cut_gem) {
		// Different facets sample the cool sky, the warm deck and a bright inner caustic.
		float side=.5+.5*dot(n,normalize(vec3(.48,.72,.56)));
		float split=.5+.5*sin(n.x*8.+n.y*6.+n.z*4.);
		vec3 base=mix(alloy*vec3(.11,.23,.55),alloy,side*.88+split*.23);
		float edge=pow(1.-v,1.7);
		float beam=pow(max(0.,dot(n,normalize(vec3(-.44,.55,.72)))),9.);
		col=base+vec3(.29,.44,.74)*edge+vec3(1.,.98,.79)*beam*.86+alloy*(.058+.078*glint);
	}
	ALBEDO=OUTPUT_IS_SRGB ? col : pow(max(col,vec3(0)),vec3(2.2));
}
