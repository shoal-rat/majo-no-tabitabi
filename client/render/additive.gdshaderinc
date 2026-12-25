// An additive card says in its alpha how bright it is. The water's mirror (systems/water/mirror.gd) reads alpha as "something
// stands here": a card that left it at 1 would stand in the water as a black square.
#define MV_ADD(light) { vec3 mv_add = max(light, vec3(0.0)); float mv_add_k = clamp(max(mv_add.r, max(mv_add.g, mv_add.b)), 0.0005, 1.0); ALBEDO = mv_add / mv_add_k; ALPHA = mv_add_k; }
