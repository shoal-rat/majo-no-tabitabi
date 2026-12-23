// The shaped lands (docs/systems/regions.md): nine regions with a landform of their own and the trails that climb them,
// laid on the broad relief (tools/map/relief.mjs). tools/map/gen-map.mjs hands its helpers over, writes the changed
// heights into data/map/patch.bin and the places of each region into data/map/regions.json.
// Heights in metres, +x east, +z south. Every gameplay point keeps its baked ground (the generator's `free` mask).
const TAU = Math.PI * 2;

export function shape(T) {
	const { H, HALF, ST, N, Reg, hAt, mulberry, vnoise, fbm, hash2, cells, ss, clamp, lerp, r1, water, erode, erodeWide } = T;
	const LIVE = Float32Array.from(H);   // the ground before any of this
	const live = (x, z) => LIVE[Math.round((z + HALF) / ST) * N + Math.round((x + HALF) / ST)];
	/** A smooth line through the points (Catmull-Rom), a point every `step` m or so. */
	const curve = (P, step) => {
		const Q = [], at = (k) => P[clamp(k, 0, P.length - 1)];
		for (let k = 0; k + 1 < P.length; k++) {
			const [a, b, c, d] = [at(k - 1), at(k), at(k + 1), at(k + 2)], n = Math.max(1, Math.round(Math.hypot(c[0] - b[0], c[1] - b[1]) / step));
			for (let i = 0; i < n; i++) { const t = i / n; Q.push([0, 1].map((e) => 0.5 * (2 * b[e] + (c[e] - a[e]) * t + (2 * a[e] - 5 * b[e] + 4 * c[e] - d[e]) * t * t + (3 * b[e] - a[e] - 3 * c[e] + d[e]) * t ** 3))); }
		}
		Q.push(P[P.length - 1]);
		return Q;
	};
	const out = [], regs = [], files = {};   // files: name in data/map -> what goes in, before compression

	// ---- tools -----------------------------------------------------------------------------------------------------
	/** Distance to a polyline, arc length there, side of it. */
	const segNear = (P, x, z) => {
		let best = 1e9, bs = 0, side = 1, acc = 0;
		for (let k = 0; k + 1 < P.length; k++) {
			const [ax, az] = P[k], [bx, bz] = P[k + 1], vx = bx - ax, vz = bz - az, l = Math.hypot(vx, vz);
			const t = clamp(((x - ax) * vx + (z - az) * vz) / (l * l + 1e-9), 0, 1), d = Math.hypot(x - ax - t * vx, z - az - t * vz);
			if (d < best) { best = d; bs = acc + t * l; side = (x - ax) * vz - (z - az) * vx > 0 ? 1 : -1; }
			acc += l;
		}
		return [best, bs, side];
	};
	const open = (id, x0, x1, z0, z1) => {
		const g = new Reg(id, Math.max(x0, 4 - HALF), Math.min(x1, HALF - 4), Math.max(z0, 4 - HALF), Math.min(z1, HALF - 4));
		regs.push(g);
		return g;
	};
	const say = (g, row) => { out.push({ id: g.name, ...row }); return row; };
	const grad = (x, z, e = 9) => [(hAt(x + e, z) - hAt(x - e, z)) / (2 * e), (hAt(x, z + e) - hAt(x, z - e)) / (2 * e)];
	/** A way up at a steady grade: along the slope as long as that is steeper than the grade, straight up where it is not.
	 *  turn(x, z) says when to go about (a hairpin), stop(x, z, h) when it has arrived. */
	const climb = (x, z, sense, grade, turn, stop, max = 1400) => {
		const P = [[x, z]]; let hold = 0;
		for (let s = 0; s < max; s += 4) {
			const [gx, gz] = grad(x, z), m = Math.hypot(gx, gz) + 1e-6, up = [gx / m, gz / m], f = m <= grade ? 1 : grade / m, c = Math.sqrt(1 - f * f);
			x += 4 * (up[0] * f - up[1] * c * sense); z += 4 * (up[1] * f + up[0] * c * sense);
			P.push([x, z]);
			if (--hold < 0 && turn(x, z)) { sense = -sense; hold = 12; }
			if (stop(x, z, hAt(x, z))) break;
		}
		return P;
	};
	/** Lays a path on the ground: a level bench along the line, cut into the hill on one side and banked on the other. */
	const trail = (g, id, line, w = 2.6, bank = 5, { ends = null, fine = false } = {}) => {   // ends: its heights at both ends, it falls evenly between them; fine: worked out every metre and a half
		let P = line; for (let k = 0; k < 2; k++) P = P.flatMap((p, i) => (i + 1 < P.length ? [[lerp(p[0], P[i + 1][0], 0.25), lerp(p[1], P[i + 1][1], 0.25)], [lerp(p[0], P[i + 1][0], 0.75), lerp(p[1], P[i + 1][1], 0.75)]] : [p]));
		if (fine) P = [line[0], ...P].flatMap((p, i, P) => { const q = P[i + 1]; if (!q) return [p]; const m = Math.max(1, Math.round(Math.hypot(q[0] - p[0], q[1] - p[1]) / 1.5)); return Array.from({ length: m }, (_, k) => [lerp(p[0], q[0], k / m), lerp(p[1], q[1], k / m)]); });
		const S = [0]; for (let i = 1; i < P.length; i++) S.push(S[i - 1] + Math.hypot(P[i][0] - P[i - 1][0], P[i][1] - P[i - 1][1]));
		const Y = P.map(([x, z]) => hAt(x, z)), y = Y.map((_, i) => { if (ends) return lerp(ends[0], ends[1], S[i] / S.at(-1)); let s = 0, t = 0; for (let k = Math.max(0, i - 14); k <= Math.min(P.length - 1, i + 14); k++) { const q = 1 - Math.abs(k - i) / 15; s += q * Y[k]; t += q; } return s / t; });
		const near = new Map(), R = w + bank + 2;
		P.forEach(([x, z], i) => { for (let b = Math.floor((z - R - g.z0) / ST); b <= Math.ceil((z + R - g.z0) / ST); b++) for (let a = Math.floor((x - R - g.x0) / ST); a <= Math.ceil((x + R - g.x0) / ST); a++) { if (a < 0 || b < 0 || a >= g.nx || b >= g.nz) continue; const d = Math.hypot(g.x(a) - x, g.z(b) - z), k = b * g.nx + a, o = near.get(k); if (!o || d < o[0]) near.set(k, [d, y[i]]); } });
		for (const [k, [d, h]] of near) { const q = g.idx(k % g.nx, Math.floor(k / g.nx)), f = g.free[k] * (1 - ss(w, w + bank, d)); H[q] = lerp(H[q], h, f); }
		return { id, w: r1(w * 2), length: Math.round(S.at(-1)), pts: P.filter((_, i) => i % (fine ? 3 : 6) === 0 || i === P.length - 1).map(([x, z]) => [r1(x), r1(hAt(x, z)), r1(z)]) };
	};
	const spot = (id, x, z, more = {}) => ({ id, x, z, y: r1(hAt(x, z)), ...more });

	// ==================================================================================================================
	// 1  烬冠 the Cinder Crown: a volcano broken open to the sea, three wells of coloured water (Kelimutu, Okama, Stromboli)
	// ==================================================================================================================
	{
		const g = open('cinder_crown', -2190, -1150, -1630, -830), C = [-1680, -1292], RR = 150, RL = 82, Y1 = 118, S = [0.30, -0.954];
		const wells = [{ x: -1536, z: -1172, r: 58, rl: 33, y: 146 }, { x: -1838, z: -1322, r: 46, rl: 25, y: 156 }];
		// the bare cone, the rain on it, then the craters
		const round = (x, z) => { const dx = x - C[0], dz = z - C[1], r = Math.hypot(dx, dz) + 1e-6, th = Math.atan2(dz, dx); return [dx, dz, r, th, RR * (1 + 0.30 * (fbm(Math.cos(th) * 3 + 40, Math.sin(th) * 3, 1, 3) - 0.5))]; };
		const calm = (th) => { let s = 0; for (let q = -4; q <= 4; q++) for (const r of [RR - 22, RR, RR + 22]) s += live(C[0] + r * Math.cos(th + q * 0.045), C[1] + r * Math.sin(th + q * 0.045)); return s / 27; };
		const rimAt = (th, sea) => Math.max(lerp(236 + 64 * (fbm(Math.cos(th) * 2.2 + 9, Math.sin(th) * 2.2 + 5, 1, 3) - 0.5), 127, sea),
			calm(th) * (1 - sea));
		const cone = (x, z, old) => {
			const dx = x - C[0], dz = z - C[1], r = Math.hypot(dx, dz) + 1e-6, th = Math.atan2(dz, dx);
			const sea = ss(0.30, 0.90, (dx * S[0] + dz * S[1]) / r);
			const wob = fbm(Math.cos(th) * 3 + 40, Math.sin(th) * 3, 1, 3) - 0.5, RQ = RR * (1 + 0.30 * wob), rim = rimAt(th, sea);
			let h;
			if (r >= RQ) {
				const Rb = Math.min(lerp(425, 256, sea) * (1 + 0.26 * wob), 470), s = clamp((r - RQ) / (Rb - RQ), 0, 1);
				const foot = lerp(old, 5 + 5 * fbm(x, z, 1 / 14, 2) - 26 * ss(0, 1, (r - Rb + 40) / 70), sea);
				h = lerp(rim, foot, 1 - (1 - s) ** 1.34);
				h += 26 * (fbm(x, z, 1 / 70, 3) - 0.5) * ss(0.02, 0.25, s) * ss(1, 0.6, s) - 5 * (1 - ss(0, 3, cells(x, z, 19))) * (1 - s) * sea;
				if (sea < 0.02) h = Math.max(s > 0.02 ? old : 0, h);
			} else {
				const t = clamp((RQ - r) / (RQ - RL), 0, 1);   // three tephra benches down to the water
				const st = 0.36 * ss(0, 0.26, t) + 0.30 * ss(0.40, 0.62, t) + 0.34 * ss(0.74, 0.93, t);
				h = lerp(rim, Y1 + 0.6, st) + 5 * (fbm(x, z, 1 / 12, 3) - 0.5) * (1 - t * t);
				if (r < RL) h = Y1 - 1 - 13 * ss(RL, RL * 0.35, r);
			}
			return h;
		};
		// where the ground meets a lake it is one even slope, a sixth as steep as wide: any steeper, and the water's line would run
		// along the corners of the height grid
		const shore = (h, d, y, wide) => { const k = 1 - ss(wide, wide * 1.9, Math.abs(d)); return k > 0 ? lerp(h, y + 0.17 * d, k) : h; };
		const ash = g.grid(cone), was = g.grid((x, z, old) => old), cut = new Float32Array(g.nx * g.nz);
		for (let b = 0; b < g.nz; b++) for (let a = 0; a < g.nx; a++) { const k = b * g.nx + a, [, , r, , RQ] = round(g.x(a), g.z(b)); cut[k] = r > RQ + 6 ? ss(3, 22, ash[k] - was[k]) * (0.5 + vnoise(g.x(a) / 30, g.z(b) / 30)) : 0; }
		erodeWide(ash, g.nx, g.nz, ST, 4, { cut, K: 0.03, head: 30, creep: 0.06, rounds: 40, most: () => 34 });
		g.apply(g.grid((x, z, old, a, b) => {
			const [, , r, , RQ] = round(x, z); let h = ash[b * g.nx + a];
			for (const w of wells) {   // pit craters on the flanks
				const q = Math.hypot(x - w.x, z - w.z) * (1 + 0.10 * (vnoise(x / 24, z / 24) - 0.5));
				if (q > w.r * 5) continue;
				const lipH = w.y + 15 + 9 * (fbm(x, z, 1 / 20, 2) - 0.5);
				if (q > w.r) { if (r >= RQ) h = Math.max(h, lipH - 1.25 * (q - w.r)); }
				else { const t = clamp((w.r - q) / (w.r - w.rl), 0, 1); h = lerp(Math.max(h, lipH), w.y - 0.5 - 9 * ss(w.rl, 4, q), ss(0, 0.9, t)); }
				h = shore(h, q - w.rl - 1.5, w.y, 3.2);
			}
			h = shore(h, r - RL, Y1, 6);
			// level spots for the bath's basins and its shelter; the Ink Cove's floor, falling gently into the sea
			for (const [fx, fz, fr, fy] of [[-1448, -1026.5, 3.2, 40.4], [-1442, -1021.5, 3.6, 37.6], [-1435.5, -1027.5, 4.2, 36], [-1432.5, -1018, 4.6, 34.3]]) { const q = Math.hypot(x - fx, z - fz); if (q < fr + 4) h = lerp(fy, h, ss(fr, fr + 4, q)); }
			const sea = -1499 - z, cove = 1 - ss(10, 17, Math.hypot(x + 1621, (z + 1503) / 1.3)); if (cove > 0) h = lerp(h, 1.4 - 0.15 * Math.max(0, sea - 3), cove);
			return h;
		}));
		const az = (x, z) => Math.atan2(z - C[1], x - C[0]), way = trail(g, 'ash_road', climb(-1452, -1000, -1, 0.21, (x, z) => az(x, z) < 0.35 || az(x, z) > 1.45, (x, z) => Math.hypot(x - C[0], z - C[1]) < RR + 6), 2.4, 6);
		say(g, { centre: C, r: 430, lakes: [{ id: 'crown_well', x: C[0], z: C[1], r: RL, y: Y1 }, ...wells.map((w, i) => ({ id: ['dawn_well', 'dusk_well'][i], x: w.x, z: w.z, r: w.rl, y: w.y }))], trails: [way],
			spots: [spot('warmstone_bath', -1452, -1010), spot('glass_slope', -1880, -1060), spot('ink_cove', -1622, -1500), spot('rim_seat', ...way.pts.at(-1).filter((_, i) => i !== 1))] });
	}

	// ==================================================================================================================
	// 2  空杉谷 Hollow Cedars: the west brook's ravine under giant conifers (Yakushima, Takachiho, the Hoh)
	// ==================================================================================================================
	{
		const g = open('hollow_cedars', -1210, -400, -1300, -560), B = T.courses?.westbrook ?? water.rivers.find((r) => r.id === 'westbrook').pts.map((p) => [p[0], p[1], 13]);
		g.free = g.keep(/^river:westbrook/);   // the brook has its new bed (relief.mjs): the rock may stand close to it
		const S = [0]; for (let k = 1; k < B.length; k++) S.push(S[k - 1] + Math.hypot(B[k][0] - B[k - 1][0], B[k][1] - B[k - 1][1]));
		const at = (x, z) => {   // distance to the stream's middle, way along it, side, half width, the way out to the plateau
			let r = null;
			for (let k = 0; k + 1 < B.length; k++) {
				const [ax, az, ha] = B[k], [bx, bz, hb] = B[k + 1], vx = bx - ax, vz = bz - az, l = Math.hypot(vx, vz), t = clamp(((x - ax) * vx + (z - az) * vz) / (l * l + 1e-9), 0, 1), px = ax + t * vx, pz = az + t * vz, d = Math.hypot(x - px, z - pz);
				if (!r || d < r.d) r = { d, s: S[k] + t * l, side: (x - ax) * vz - (z - az) * vx > 0 ? 1 : -1, half: lerp(ha, hb, t), px, pz, nx: vz / l, nz: -vx / l };
			}
			return r;
		};
		// the plateau: the ground 95 m and more from the stream, carried in over the valley (8 m grid, blurred)
		const mx = Math.ceil(g.nx / 4) + 1, mz = Math.ceil(g.nz / 4) + 1, pv = new Float32Array(mx * mz), pw = new Float32Array(mx * mz);
		for (let b = 0; b < mz; b++) for (let a = 0; a < mx; a++) { const x = g.x0 + a * 8, z = g.z0 + b * 8, h = live(clamp(x, 8 - HALF, HALF - 8), clamp(z, 8 - HALF, HALF - 8)); pw[b * mx + a] = at(x, z).d > 95 && h > 4 ? 1 : 1e-4; pv[b * mx + a] = h * pw[b * mx + a]; }
		for (let round = 0; round < 3; round++) for (const v of [pv, pw]) for (const [n, m, u, w] of [[mz, mx, mx, 1], [mx, mz, 1, mx]]) for (let r = 0; r < n; r++) { const line = Array.from({ length: m }, (_, c) => v[r * u + c * w]); for (let c = 0; c < m; c++) { let q = 0; for (let k = -6; k <= 6; k++) q += line[clamp(c + k, 0, m - 1)]; v[r * u + c * w] = q / 13; } }
		const plateau = (x, z) => { const u = clamp((x - g.x0) / 8, 0, mx - 1.01), v = clamp((z - g.z0) / 8, 0, mz - 1.01), a = Math.floor(u), b = Math.floor(v), f = u - a, q = v - b, t = (o) => lerp(lerp(o[b * mx + a], o[b * mx + a + 1], f), lerp(o[(b + 1) * mx + a], o[(b + 1) * mx + a + 1], f), q); return t(pv) / t(pw); };
		// from the cove's beach up to the farm's meadow; the western wall ends before the wind bells
		const gate = (q, x, z) => { const w = z + 46 * (fbm(x, z, 1 / 60, 2) - 0.5); return ss(-1258, -1168, w) * (x < q.px ? ss(-772, -868, w) : ss(-640, -740, w)); };
		// throats of a few metres and rooms with a floor of ferns, the two sides each in their own time
		const foot = (s, side) => 3.5 + 30 * ss(0.50, 0.80, vnoise(s / 62 + 17 * side, 3.5)) * ss(60, 130, s);
		const rock = g.grid((x, z, old) => {
			const q = at(x, z); if (q.d > 270) return old;
			const G = gate(q, x, z); if (G <= 0) return old;
			const e = q.d - q.half, f = foot(q.s, q.side) + 5 * (fbm(x, z, 1 / 15, 2) - 0.5) + 9 * (fbm(x + 300, z, 1 / 52, 2) - 0.5), o = e - Math.max(2, f);
			const P = plateau(x, z), top = Math.max(17, P + (22 + 44 * (fbm(x + 90, z, 1 / 105, 3) - 0.2)) * ss(215, 60, q.d + 50 * (fbm(x, z + 200, 1 / 70, 2) - 0.5)) * G);
			const floor = q.d < q.half ? old : Math.max(old < 0 ? 0.4 : 0.6, 0.55 + 0.085 * Math.max(0, e) + 0.9 * (fbm(x, z, 1 / 9, 2) - 0.4)), ledge = 2 + 15 * vnoise(x / 38 + 40, z / 38) ** 2, a = 0.42 + 0.24 * vnoise(x / 44, z / 44 + 7);
			const wall = a * ss(0, 4.5, o) + (1 - a) * ss(4.5 + ledge, 12 + ledge, o);
			return lerp(old, lerp(floor, lerp(top, Math.max(top, old), ss(90, 130, q.d)), wall), ss(0, 0.3, G) * ss(265, 205, q.d));
		});
		const cut = new Float32Array(g.nx * g.nz), base = new Uint8Array(g.nx * g.nz);
		for (let b = 0; b < g.nz; b++) for (let a = 0; a < g.nx; a++) { const k = b * g.nx + a, x = g.x(a), z = g.z(b), q = at(x, z), e = q.d - q.half; base[k] = e < 3 ? 1 : 0; cut[k] = ss(300, 220, q.d) * ss(foot(q.s, q.side) + 1, foot(q.s, q.side) + 14, e) * ss(-560, -640, z) * g.free[k] * (0.35 + 1.0 * vnoise(x / 34, z / 34)); }
		erodeWide(rock, g.nx, g.nz, ST, 3, { cut, base, K: 0.05, head: 52, creep: 0.08, rounds: 40, most: () => 40 });
		g.apply(rock);
		// the oldest tree has held its shelf in the slope for a thousand years: level under it, a bank behind, its roots over the edge
		g.apply(g.grid((x, z, old) => { const r = Math.hypot(x + 642, z + 690) * (1 + 0.16 * (fbm(x, z, 1 / 14, 2) - 0.5)); return r > 27 ? old : lerp(60.6, old, ss(12.5, 27, r)); }));
		// a fallen cedar lies over the narrowest throat, from first ledge to first ledge
		let log = null;
		for (let s = 200; s < 560; s += 4) {
			let k = 0; while (k + 2 < B.length && S[k + 1] < s) k++;
			const t = (s - S[k]) / (S[k + 1] - S[k]), l = S[k + 1] - S[k], x = lerp(B[k][0], B[k + 1][0], t), z = lerp(B[k][1], B[k + 1][1], t), nx = (B[k + 1][1] - B[k][1]) / l, nz = -(B[k + 1][0] - B[k][0]) / l;
			const rim = [1, -1].map((side) => { for (let d = 6; d < 60; d += 1) { const X = x + side * nx * d, Z = z + side * nz * d, h = hAt(X, Z); if (h > 11) return [X, h, Z, d]; } return null; });
			if (!rim[0] || !rim[1]) continue; const wide = rim[0][3] + rim[1][3]; if (!log || wide < log.wide) log = { wide, x, z, a: rim[0].slice(0, 3).map(r1), b: rim[1].slice(0, 3).map(r1) };
		}
		say(g, { centre: [-820, -960], r: 330, tree: spot('thousand_ring', -642, -690), log, spots: [spot('moss_spring', -905, -1085), spot('hammocks', -700, -1020)] });
	}

	// ==================================================================================================================
	// 3  碎星冰湖 the Calf Water: a glacier's snout, a lagoon of ice, a black bar (Jokulsarlon, Diamond Beach)
	// ==================================================================================================================
	{
		const g = open('calf_water', -520, 530, -1660, -1165), C = [6, -1200], RB = 262;
		g.apply(g.grid((x, z, old) => {
			const dx = x - C[0], dz = z - C[1], r = Math.hypot(dx * 0.78, dz * lerp(1, 1.12, ss(-90, 90, dx)));
			let h = lerp(old, Math.min(old, -17), ss(-1296, -1316, z));   // (no rock stands in the ice)
			if (Math.abs(x) < 130 && z < -1262) h = Math.min(h, lerp(-8, 14, clamp(Math.max(ss(118, 130, Math.abs(x)), ss(-1276, -1262, z)), 0, 1)));   // nor in the lagoon before its front
			if (dz < 40) {   // a spit that has grown from both ends, thick and thin, torn open where the tide runs
				const wob = 74 * (fbm(x + 40, z, 1 / 190, 3) - 0.5) + 16 * (fbm(x, z, 1 / 50, 2) - 0.5), c = r + wob - RB;
				const wide = 11 + 26 * fbm(x, z + 60, 1 / 120, 2) ** 1.3, gap = ss(34, 14, Math.abs((x - 118) + 0.25 * dz + 60)) + 0.7 * ss(16, 6, Math.abs(x + 236 + 0.4 * dz));
				const top = lerp(3.4 + 2.2 * fbm(x, z, 1 / 18, 2), -2.6, clamp(gap, 0, 1)), over = Math.abs(c) - wide;
				h = Math.max(h, c > 0 ? top - 21 * ss(0, 74, over) : lerp(-8, top, ss(46, 0, over)));
			}
			const u = (x - 20) / 168, v = (z + 1168) / 104, rr = Math.hypot(u, v) + 0.22 * (fbm(x, z, 1 / 44, 3) - 0.5);   // the lobe of ice
			if (rr < 1 && z < -1100) h = Math.max(h, 23 + 40 * (1 - rr * rr) - 1.5 * (1 - ss(0, 3.4, cells(x + 0.4 * z, z * 0.55, 21))) * ss(0.35, 0.95, rr));   // its broken towers are built on it (places/calf_water.gd)
			return h;
		}));
		say(g, { centre: [6, -1330], r: 330, level: 0, ice: [20, -1168], spots: [spot('seal_bar', 150, -1440), spot('ice_hut', -330, -1215), spot('ice_arch', 20, -1262)] });
	}

	// ==================================================================================================================
	// 4  低音岸 the Organ Shore: basalt columns, a stepped causeway, a hall the sea plays (Staffa, Giant's Causeway, Studlagil)
	// ==================================================================================================================
	{
		const g = open('organ_shore', 1470, 2330, -1140, -540);
		const edge = (x) => -893 - 24 * Math.sin((x - 1540) / 88) - 11 * Math.sin((x - 1500) / 37) + 0.10 * (x - 1900), HALL = [1936, -900, 60], FAN = { x: 2098, z: -930, nx: -0.574, nz: 0.819 };   // FAN: the middle of its arch, the way through it to the land
		g.apply(g.grid((x, z, old) => {
			const bend = 170 * (fbm(x, z, 1 / 150, 3) - 0.5), ex = ss(1530, 1650, x + bend) * ss(2235, 2110, x - bend);
			if (ex <= 0) return old;
			// the plan is a jittered mosaic of 7 m columns: every column has one flat top
			const cu = x / 7, cv = z / 7; let bx = x, bz = z, f1 = 99;
			for (let j = -1; j <= 1; j++) for (let i = -1; i <= 1; i++) {
				const a = Math.floor(cu) + i, b = Math.floor(cv) + j, px = a + 0.25 + 0.5 * hash2(a, b) + (b & 1) * 0.5, pz = b + 0.25 + 0.5 * hash2(b + 31, a + 7);
				const d = Math.hypot(cu - px, cv - pz); if (d < f1) { f1 = d; bx = px * 7; bz = pz * 7; }
			}
			const inHall = Math.hypot(bx - HALL[0], bz - HALL[1]) < HALL[2] && bz < HALL[1] + 58;
			const e = edge(bx) + 62 * ss(HALL[2] + 4, HALL[2] - 14, Math.hypot(bx - HALL[0], bz - HALL[1])) * (bz < HALL[1] + 60 ? 1 : 0);
			const plat = lerp(old, 60 + 16 * (fbm(x, z, 1 / 130, 3) - 0.5), ss(-610, -800, z + 0.9 * bend + 60 * (fbm(x, z + 90, 1 / 60, 2) - 0.5)) * ex);
			const dz = bz - e;   // > 0 inland of the cliff's edge
			let h;
			if (dz > 0 && !inHall) h = dz < 9 ? plat - 15 * hash2(Math.round(bx), Math.round(bz)) * (1 - dz / 9) : plat;
			else {
				// an even bed: its columns, terrace by terrace, are stones of their own (systems/regions/columns.gd)
				const in_ = z < HALL[1] + 60 ? ss(HALL[2], HALL[2] - 16, Math.hypot(x - HALL[0], z - HALL[1])) : 0, o = lerp(Math.max(0, edge(x) - z), Math.max(0, HALL[1] + 58 - z) * 0.25, in_);
				h = 6.8 - o * 0.105 + 3.5 * (fbm(x, z, 1 / 46, 2) - 0.5);
				h = lerp(old, h < -2 ? Math.max(-17, h - 1.2 * (o - 70)) : h, ex);
			}
			return h;
		}));
		// the Fan is all stone (systems/regions/places/organ_shore.gd): the ground gives it two feet and lets the sea through
		// under its arch into a still pool. In the hall a ring of water lies round a low islet, open to the sea.
		g.apply(g.grid((x, z, old) => {
			const dx = x - FAN.x, dz = z - FAN.z, a = dx * FAN.nx + dz * FAN.nz, t = Math.abs(dx * FAN.nz - dz * FAN.nx);   // through, across
			let h = old;
			const foot = ss(74, 64, t) * ss(22, 15, Math.abs(a)); h = lerp(h, Math.max(h, 2.2 + 2.6 * hash2(Math.floor(x / 5), Math.floor(z / 5))), foot * ss(20, 24, t));
			const sill = ss(24, 21, t) * ss(30, 22, Math.abs(a)); h = lerp(h, 1.7, sill);
			const way = Math.min(Math.max(t - 9.5, (a - 26) * 0.6, -(a + 90) * 0.4), Math.hypot(t, a - 28) - 15); if (way < 30 && old < 24) h = Math.min(h, lerp(-3.2, 50, clamp(way, 0, 30) / 30));
			const q = Math.hypot(x - HALL[0], z - HALL[1] + 3), north = Math.max(Math.abs(x - HALL[0]) - 4.5, z + 916);
			if (q < 46) {
				const ring = q < 17 ? lerp(1.3, -2.6, ss(4.6, 7.4, q)) + 3.6 * ss(13.6, 17, q) : 1.0 + (q - 17) * 0.24;
				h = lerp(Math.min(ring, h > 1 ? 99 : ring), h, ss(26, 46, q));
			}
			if (north < 14) h = Math.min(h, lerp(-2.4, 30, clamp(north, 0, 14) / 14));
			return h;
		}));
		const walk = [trail(g, 'causeway', [[1700, -980], [1745, -966], [1790, -956], [1838, -942], [1885, -926], [1910, -921], [1927, -926]], 2.4, 5, { fine: true }),
			trail(g, 'gate_way', [[1946, -926], [1985, -934], [2022, -917], [2050, -909], [2068, -914], [2078, -927], [2086, -939], [2095, -952]], 2.4, 5, { fine: true })];
		// the way down, west of the hall: through a cleft in the plateau, out on a shelf of the cliff and along it to the causeway
		const down = trail(g, 'column_stair', [[1846, -786], [1826, -812], [1808, -838], [1797, -866], [1784, -890], [1766, -913], [1744, -926], [1722, -934], [1705, -946], [1696, -962], [1698, -976]], 3.0, 6, { ends: [hAt(1846, -786), 2.6], fine: true });
		// the cleft is wider than the stair in it: its walls are columns, and no steep ground may stand before them
		g.apply(g.grid((x, z, old) => {
			let d = 99, y = 0;
			for (let i = 1; i < down.pts.length; i++) { const [a, ya, b] = down.pts[i - 1], [c, yc, e] = down.pts[i], q = clamp(((x - a) * (c - a) + (z - b) * (e - b)) / ((c - a) ** 2 + (e - b) ** 2), 0, 1), r = Math.hypot(x - lerp(a, c, q), z - lerp(b, e, q)); if (r < d) { d = r; y = lerp(ya, yc, q); } }
			return d < 11 ? Math.min(old, y + Math.max(0, d - 7.2) * 13) : old;
		}));
		// both banks go down to the bar that crosses the channel, and before the stair's foot a slope goes on into the sea
		g.apply(g.grid((x, z, old) => {
			const u = Math.abs(x - HALL[0]), bank = 0.62 + Math.max(0, u - 9.5) * 0.185, side = ss(10, 4.2, Math.abs(z + 926));
			let h = u > 7 ? lerp(old, Math.min(old, bank), side) : old;
			const beach = 2.05 - Math.max(0, -983.5 - z) * 0.195; h = lerp(h, Math.min(h, beach), ss(24, 16, Math.abs(x - 1700)) * ss(-980.5, -983, z));
			return h;
		}));
		const rim = []; for (let x = 1560; x <= 2190; x += 5) rim.push([r1(x), r1(edge(x))]);
		say(g, { centre: [1900, -860], r: 400, fan: spot('fan', FAN.x, FAN.z, { nx: FAN.nx, nz: FAN.nz }), hall: spot('hall', HALL[0], HALL[1], { r: HALL[2] }), edge: rim, trails: [down, ...walk],
			spots: [spot('tide_steps', 1700, -985), spot('stair_head', 1849, -782), spot('bothy', 1760, -760), spot('bird_ledges', 1608, -930)] });
	}

	// ==================================================================================================================
	// 5  染丘 the Painted Downs: banded clay ridges, a hill wound like a spool (Zhangye, Landmannalaugar, the Painted Hills)
	// ==================================================================================================================
	{
		const g = open('painted_downs', 1050, 2215, 565, 1060), SP = { x: 1306, z: 742, r: 128, h: 138 };
		const slotAt = (u) => 101 + 15 * Math.sin(u / 33) + 7 * Math.sin(u / 13 + 1);
		const uv = (x, z) => { const u = (x - 1640) * 0.955 + (z - 800) * 0.296, v = -(x - 1640) * 0.296 + (z - 800) * 0.955; return [u, v + 52 * (fbm(u, v, 1 / 210, 3) - 0.5)]; };
		const clay = g.grid((x, z, old) => {
			const sh = clamp((old + 2) / 14, 0, 1);   // stay on the land, end in a cliff
			const env = ss(1.0, 0.80, Math.hypot((x - 1640) / 545, (z - 815) / (z < 815 ? 232 : 400)) + 0.22 * (fbm(x, z, 1 / 90, 3) - 0.5)) * ss(582, 616, z);
			const u = (x - 1640) * 0.955 + (z - 800) * 0.296, v = -(x - 1640) * 0.296 + (z - 800) * 0.955;   // along, across
			const w = v + 52 * (fbm(u, v, 1 / 210, 3) - 0.5);
			let h = 0;
			for (const [c, top, half, k] of [[-92, 46, 74, 1], [34, 96, 116, 2], [168, 132, 128, 3]]) {
				const crest = top * (0.36 + 1.18 * fbm(u, k * 90, 1 / 120, 3)), q = Math.abs(w - c) / half;
				if (q >= 1) continue;
				h = Math.max(h, crest * (1 - q) ** 1.06);
			}
			if (Math.abs(u) < 260) h = Math.max(h, 34 * ss(300, 220, Math.abs(u)) * ss(60, 24, Math.abs(w - 101)));
			return old + h * env * sh;
		});
		const cut = new Float32Array(g.nx * g.nz), from = g.grid((x, z, old) => old);
		for (let k = 0; k < cut.length; k++) cut[k] = ss(2, 16, clay[k] - from[k]) * (0.6 + 0.8 * hash2(k % g.nx, Math.floor(k / g.nx)));
		erode(clay, g.nx, g.nz, ST, { cut, K: 0.055, head: 5, creep: 0.03, rounds: 34, most: (y, k) => 3 + 0.30 * Math.max(0, clay[k] - from[k]) });
		// wet clay slumps: what the water has cut is rounded off, or the grid would show it as folded paper
		for (let r = 0; r < 2; r++) for (const [dx, n, m] of [[1, g.nz, g.nx], [g.nx, g.nx, g.nz]]) for (let l = 0; l < n; l++) {
			const o = dx === 1 ? l * g.nx : l; let a = clay[o];
			for (let k = 1; k < m - 1; k++) { const q = o + k * dx, b = clay[q]; clay[q] = 0.25 * a + 0.5 * b + 0.25 * clay[q + dx]; a = b; }
		}
		g.apply(g.grid((x, z, old, a, b) => {
			const [u, w] = uv(x, z); let t = clay[b * g.nx + a];
			const slot = Math.abs(w - slotAt(u));   // the Slot, between the second and the third ridge
			if (Math.abs(u) < 250 && slot < 9) t = Math.min(t, lerp(old + 1.5, t, ss(3.4, 8.2, slot)));
			const q = Math.hypot(x - SP.x, z - SP.z), th = Math.atan2(z - SP.z, x - SP.x);
			if (q < SP.r) {   // the Spindle: a cone with a ledge that climbs it in three and a half turns
				const cone = SP.h * (1 - q / SP.r) ** 1.12, turn = SP.h / 3.6, ph = (cone / turn - th / TAU + 8) % 1;
				t = Math.max(lerp(t, old, ss(SP.r, SP.r * 0.8, q)), old + turn * (Math.floor(cone / turn - th / TAU + 8) + ss(0.30, 1, ph) - 8 + th / TAU));
			}
			return t;
		}));
		// level floors: the dyers' yard in the valley behind the first ridge, the hill's crown, the saddle over the sea
		const floors = [[1552, 712, 21, 37.5, 13], [1578, 712, 5.5, 37.5, 6], [SP.x, SP.z, 10.5, 142, 8], [1862, 821, 9, 20.4, 7]];
		g.apply(g.grid((x, z, old) => { let h = old; for (const [cx, cz, r, y, b] of floors) { const q = Math.hypot(x - cx, z - cz); if (q < r + b) h = lerp(y, h, ss(r, r + b, q)); } return h; }));
		// the Slot begins at the foot of the Spindle: what stood between them is cut through, its walls left steep
		const neck = [[1406, 768, 31.5], [1402, 781, 30.5], [1403, 794, 29.8], [1407, 807, 28.6], [1413, 819, 26.8], [1424, 829, 23.6]];
		g.apply(g.grid((x, z, old) => { let best = 99, y = 0; for (let i = 1; i < neck.length; i++) { const [ax, az, ay] = neck[i - 1], [bx, bz, by] = neck[i], L = (bx - ax) ** 2 + (bz - az) ** 2, k = clamp(((x - ax) * (bx - ax) + (z - az) * (bz - az)) / L, 0, 1), q = Math.hypot(x - lerp(ax, bx, k), z - lerp(az, bz, k)); if (q < best) { best = q; y = lerp(ay, by, k); } } return best > 11 ? old : Math.min(old, y + 3.4 * Math.max(0, best - 3.6)); }));
		// on foot: from the yard through the valley to the foot of the Spindle, and down through the Slot to a cove nobody sees from the land
		const walk = [trail(g, 'thread_way', [[1538, 711], [1520, 702], [1496, 690], [1472, 677], [1448, 669], [1427, 674], [1414, 692], [1411, 712], [1414, 730], [1420, 744]], 2.2, 5, { fine: true }),
			trail(g, 'ledge_way', [[1417, 688], [1407, 684], [1395, 683], [1383, 688], [1375, 692]], 2.0, 4, { ends: [hAt(1418, 686), hAt(1375, 692)], fine: true }),
			trail(g, 'slot_way', [[1420, 744], [1412, 757], [1404, 772], [1401, 790], [1404, 806], [1412, 818], [1424, 828], [1434, 839], [1445, 852], [1453, 862], [1467, 863], [1481, 861], [1497, 853], [1511, 850], [1524, 852], [1534, 861], [1550, 861], [1568, 856], [1582, 859], [1594, 866]], 2.4, 3, { fine: true })];
		// the ledge that winds up the Spindle, a point every four metres
		const ledge = []; for (let f = 0; f < 3.5 * TAU;) { const cone = SP.h / 3.6 * (f / TAU + 0.13), q = SP.r * (1 - (cone / SP.h) ** (1 / 1.12)); if (q < 9) break; const x = SP.x + q * Math.cos(f), z = SP.z + q * Math.sin(f); ledge.push([r1(x), r1(hAt(x, z)), r1(z)]); f += 4 / q; }
		const slot = []; for (let u = -250; u <= 250; u += 10) { let w = slotAt(u), v = w; for (let k = 0; k < 12; k++) v = w - 52 * (fbm(u, v, 1 / 210, 3) - 0.5); const x = 1640 + u * 0.955 - v * 0.296, z = 800 + u * 0.296 + v * 0.955; slot.push([r1(x), r1(hAt(x, z)), r1(z)]); }
		say(g, { centre: [1640, 815], r: 560, spindle: { ...SP, y: r1(hAt(SP.x, SP.z)) }, slot, ledge, trails: walk, dip: 0.06, bed: 5.2, spots: [spot('dye_yard', 1552, 712), spot('sea_saddle', 1862, 821), spot('spindle_top', SP.x, SP.z), spot('dye_cove', 1594, 866)] });
	}

	// ==================================================================================================================
	// 6  白梳滩 the White Combs: dunes with rain water between them, seven leaning fins in the surf (Lencois, Tottori, Porto Katsiki)
	// ==================================================================================================================
	{
		const g = open('white_combs', 0, 1110, 590, 1290), CD = Math.cos(0.42), SD = Math.sin(0.42), LV = 4.6, shore = (x) => 992 + 18 * Math.sin(x / 130) + 12 * Math.sin(x / 47);
		const bare = new Float32Array(g.nx * g.nz), dunes = g.grid((x, z, old, i, j) => {
			const env = ss(40, 170, x + 90 * (fbm(x, z, 1 / 80, 2) - 0.5)) * ss(1085, 930, x + 110 * (fbm(x + 40, z, 1 / 80, 2) - 0.5));
			if (env <= 0) return old;
			const inl = 660 + 34 * Math.sin(x / 118 + 1) + 40 * (fbm(x, 3, 1 / 70, 2) - 0.5), a = ss(inl - 6, inl + 34, z);   // the old cliff the sand has come up to
			let top = 0;   // barchans: a long back, a sharp crest, horns down the wind
			const u = x * CD + z * SD, v = -x * SD + z * CD, a0 = Math.round(u / 128), b0 = Math.round(v / 118);
			for (let q = -2; q <= 1; q++) for (let p = -1; p <= 1; p++) {
				const a1 = a0 + q, b1 = b0 + p, r = hash2(a1 + 3, b1 - 8), hi = 9 + 17 * hash2(b1, a1 + 21) ** 1.4; if (r < 0.16) continue;
				const wide = 62 + 44 * hash2(a1 - 5, b1), v1 = (v - (b1 + 0.5 * (a1 & 1) + 0.5 * (hash2(a1, b1) - 0.5)) * 118 + 16 * (vnoise(u / 50, v / 50) - 0.5)) / wide; if (Math.abs(v1) >= 1) continue;
				const crest = (a1 + 0.5 * (hash2(b1, a1) - 0.5)) * 128 + 74 * v1 * v1, y = hi * (1 - v1 * v1) ** 0.8, w1 = u - crest;
				top = Math.max(top, w1 < 0 ? y * (1 - Math.min(1, -w1 * 0.155 / y) ** 1.6) : y - 0.62 * w1);
			}
			let sand = 3.1 + 4.4 * (fbm(x, z, 1 / 95, 2) - 0.42) + top + 0.5 * (fbm(u / 0.4, v, 1 / 12, 2) - 0.5);
			const sh = shore(x);   // a beach 46 m wide, then a shelf
			sand = lerp(sand, lerp(5.2, -0.4, clamp((z - sh + 46) / 46, 0, 1)), ss(sh - 66, sh - 40, z));
			if (z > sh) { const o = z - sh, e = o + 70 * (fbm(x, z, 1 / 110, 2) - 0.5); sand = Math.max(-17, -0.4 - 0.032 * o - 0.16 * Math.max(0, e - 105)); }
			bare[j * g.nx + i] = a * env;
			return lerp(old, sand, a * env);
		});
		// a crest that runs across the grid climbs it in steps, and a low sun draws every one of them: rounded off, like the clay
		for (let r = 0; r < 2; r++) for (const [dx, n, m] of [[1, g.nz, g.nx], [g.nx, g.nx, g.nz]]) for (let l = 0; l < n; l++) {
			const o = dx === 1 ? l * g.nx : l; let a = dunes[o];
			for (let k = 1; k < m - 1; k++) { const q = o + k * dx, b = dunes[q]; dunes[q] = lerp(b, 0.25 * a + 0.5 * b + 0.25 * dunes[q + dx], bare[q]); a = b; }
		}
		g.apply(dunes);
		say(g, { centre: [520, 830], r: 500, level: LV, fins: [0, 1, 2, 3, 4, 5, 6].map((k) => ({ x: r1(470 + 34 * k + 4 * Math.sin(k * 2)), z: 1012 - 9 * Math.abs(k - 3) + 6 * k, h: r1(74 + 62 * Math.exp(-(((k - 3) / 2.1) ** 2))) })),
			spots: [spot('buried_hamlet', 300, 760), spot('lagoon', 720, 820), spot('salt_sledges', 930, 900)] });
	}

	// ==================================================================================================================
	// 7  镜滩 the Glass Flats: red samphire and a tide that lies like a mirror (Panjin, Uyuni in the wet season, Fukutsu)
	// ==================================================================================================================
	{
		const g = open('glass_flats', -2450, -1670, -20, 800), C = [-2020, 330], knolls = [[-2204, 304, 17, 3.2], [-2034, 520, 14, 2.6], [-1846, 236, 15, 2.8]], pans = [[-2060, 372, 50], [-2132, 262, 30], [-1868, 170, 36], [-1984, 450, 42]];
		g.apply(g.grid((x, z, old) => {
			const q = Math.hypot((x - C[0]) / 312, (z - C[1]) / 306) + 0.42 * (fbm(x, z, 1 / 150, 3) - 0.5), a = ss(1.0, 0.90, q);   // a low scarp all round on the land side
			if (a <= 0) return old;
			// tidal creeks: thin sinuous channels that branch (contour lines of a warped noise), the mirror between them
			const nx = x + 60 * (fbm(x, z, 1 / 90, 2) - 0.5), nz = z + 60 * (fbm(x + 300, z, 1 / 90, 2) - 0.5), cr = Math.abs(fbm(nx, nz, 1 / 150, 3) - 0.5);
			const lawn = ss(0.40, 0.56, fbm(x + 900, z, 1 / 75, 3));   // where the samphire stands above the water
			let pan = 0;   // the open pans: nothing but a hand of water on level sand (the tree stands in one, stars lie in the others)
			for (const [px, pz, pr] of pans) pan = Math.max(pan, ss(pr + 9, pr - 3, Math.hypot(x - px, z - pz) + 9 * (fbm(x, z, 1 / 24, 2) - 0.5)));
			let h = lerp(-0.95, lerp(-0.22, 0.42 + 0.35 * fbm(x, z, 1 / 11, 2), lawn), ss(0.008, 0.022, cr));
			h = lerp(h, -0.23 + 0.03 * (vnoise(x / 9, z / 9) - 0.5), pan);
			// the old cairn keeps its height: an islet of rock with a wood on its head, steep to the tide
			{ const d = Math.hypot(x + 1920, z - 345) + 9 * (fbm(x, z, 1 / 19, 3) - 0.5), s = ss(33, 23, d); if (s > 0) h = Math.max(h, lerp(h, lerp(old, 24.6, 0.6) - 2.6 * ss(13, 25, d), s)); }
			// islets: firm ground a few metres over the flats, a turf edge the tide has cut on the side of the sea
			for (const [kx, kz, kr, up] of knolls) {
				const d = Math.hypot(x - kx, z - kz) + 7 * (fbm(x, z, 1 / 17, 2) - 0.5), s = ss(kr * 1.5, kr * 1.05, d); if (s <= 0) continue;
				h = Math.max(h, lerp(h, 1.1 + (up - 1.1) * ss(kr * 1.15, kr * 0.15, d) + 0.35 * (fbm(x, z, 1 / 5, 2) - 0.5), s));
			}
			return old < -3 ? lerp(old, Math.max(old, -0.5 - 0.035 * Math.max(0, q - 0.7) * 318), ss(1.12, 0.98, q)) : lerp(old, h, a);
		}));
		const stair = [trail(g, 'cairn_stair', [[-1899, 371], [-1896, 367], [-1893, 361], [-1892, 356], [-1891, 351], [-1892, 346], [-1893, 341], [-1895, 336], [-1898, 333], [-1901, 330], [-1905, 327], [-1909, 326], [-1915, 336]], 1.3, 2.4, { ends: [0.5, 24.2], fine: true })];
		say(g, { centre: C, r: 320, trails: stair, calm: [C[0], C[1], 330], tree: spot('tree_below', -2060, 372), spots: [spot('cairn_islet', -1920, 345), spot('stilt_hut', -2180, 200), spot('stranded_boats', -2000, 560)] });
	}

	// ==================================================================================================================
	// 8  灯芯泽 Lampwick Fen: a raised bog, its pools in arcs one outside the other like rings on water that stood still
	//    (Mannikjarve and Endla in Estonia, Oze, Kushiro, the Flow Country); giant rushes that burn at the tip in its middle
	// ==================================================================================================================
	{
		const g = open('lampwick_fen', -600, -100, -120, 260), LV = 13.2, C = [-352, 86];
		g.free = g.keep(/^anchor:(granny|broom_chest|ema_shrine|shrine_save|training|ring_start|village_)/);   // marks of the web engine nothing here stands on
		const islets = [[-436, 14, 15, 3.4], [-262, 34, 17, 4.2], [-474, 92, 13, 2.6], [-296, 160, 13, 3.0], [-214, 112, 12, 2.4], [-366, -26, 14, 3.6], [-404, 150, 11, 2.2], [-316, 20, 9, 1.8]];
		// the boardwalk from shore to shore, through the middle (systems/regions/places/lampwick_fen.gd): no hummock under it
		const walk = curve([[-238, 137], [-252, 133], [-266, 119], [-281, 104], [-297, 97], [-314, 95], [-333, 92], [-352, 86], [-371, 79], [-388, 70], [-404, 59], [-424, 53], [-446, 45], [-467, 33], [-484, 23], [-500, 17]], 5);
		g.apply(g.grid((x, z, old) => {
			const q = Math.hypot((x + 348) / 192, (z - 62) / 128) + 0.30 * (fbm(x, z, 1 / 110, 3) - 0.5), a = ss(1.0, 0.78, q);
			if (q > 1.2) return old;
			const wx = x + 62 * (fbm(x, z, 1 / 95, 2) - 0.5) + 17 * (vnoise(x / 21, z / 21) - 0.5), wz = z + 62 * (fbm(x + 500, z, 1 / 95, 2) - 0.5) + 17 * (vnoise(x / 21 + 90, z / 21) - 0.5);
			const r = Math.hypot(wx - C[0], (wz - C[1]) * 1.12), ring = (r - 40) / 16.5, i = Math.floor(ring), f = ring - i;
			const gap = fbm(x + 37 * i, z - 53 * i, 1 / 33, 2) + 0.03 * Math.min(i, 3);          // every arc is broken in its own places
			const wide = 0.40 + 0.42 * vnoise(x / 40 + 7 * i, z / 40);
			const pool = Math.hypot(x - C[0], (z - C[1]) * 1.1) < 33 + 4 * (vnoise(x / 12, z / 12) - 0.5) ? 1 : r < 40 ? 0 : ss(0.02, 0.19, f) * ss(wide + 0.19, wide, f) * ss(0.41, 0.50, gap);
			let h = lerp(LV + 0.34 + 0.62 * fbm(x, z, 1 / 6.5, 2), LV - 1.5, pool);
			for (const [ix, iz, ir, up] of islets) {                    // dry ground for trees
				const d = Math.hypot(x - ix, z - iz) + 9 * (fbm(x, z, 1 / 15, 2) - 0.5);
				h = Math.max(h, lerp(h, LV + 0.6 + up * ss(ir * 1.15, ir * 0.25, d), ss(ir * 1.35, ir * 1.05, d)));
			}
			h = Math.min(h, lerp(Math.max(LV + 0.28, Math.min(h, LV + 0.36)), h, ss(1.4, 5.0, segNear(walk, x, z)[0])));
			h = lerp(old, h, a);
			// the bog stands above the land round it and holds its water in with a rim of its own peat
			const rim = LV + 0.55 + 0.35 * fbm(x + 30, z, 1 / 9, 2);
			return Math.max(h, lerp(h, rim, ss(0.78, 0.84, q) * ss(1.06, 0.98, q)));
		}));
		say(g, { centre: [-348, 62], r: 215, level: LV, rushes: spot('rushes', ...C), walk: walk.map(([x, z]) => [r1(x), r1(z)]), islets: islets.map(([x, z, r]) => [x, z, r]), spots: [spot('toll_gate', -512, 14), spot('raft', -284, 126)] });
	}

	// ==================================================================================================================
	// 9  天水阶 the Sky Stair: a hill of water terraces, five wheels lifting the stream (Honghe, Shiroyone, Hama)
	// ==================================================================================================================
	{
		// The hill in the height grid is a plain slope that lies a step lower than the paddies: a 2 m grid cannot show a
		// terrace. data/map/stair.bin holds what they are cut from, on a 4 m grid: int16 t (cm; paddy k is where t lies
		// between k and k + 1 steps, flat at k steps) and int16 w (0..1000, how deep the steps are cut; 0 at the foot).
		// systems/regions/places/sky_stair.gd builds walls, bunds and water from it.
		const g = open('sky_stair', -1110, -640, -205, 330), STEP = 2.8, CELL = 4, nx = Math.floor((g.nx - 1) / 2) + 1, nz = Math.floor((g.nz - 1) / 2) + 1, cut = new Int16Array(nx * nz * 2);
		// the hill rises from the ground as it lies, without its bumps
		let base = g.grid((x, z, old) => old);
		for (let p = 0; p < 6; p++) { const o = Float32Array.from(base), R = 9, across = p % 2 === 0; for (let b = 0; b < g.nz; b++) for (let a = 0; a < g.nx; a++) { let v = 0; for (let q = -R; q <= R; q++) v += o[across ? b * g.nx + clamp(a + q, 0, g.nx - 1) : clamp(b + q, 0, g.nz - 1) * g.nx + a]; base[b * g.nx + a] = v / (2 * R + 1); } }
		g.apply(g.grid((x, z, old, a, b) => {
			const ca = Math.cos(0.42), sa = Math.sin(0.42), u = (x + 868) * ca + (z - 78) * sa, v = -(x + 868) * sa + (z - 78) * ca, k = b * g.nx + a;
			const th = Math.atan2(v, u), lob = 1 + (0.13 * Math.cos(3 * th + 0.4) + 0.07 * Math.cos(7 * th + 2)) * ss(0.1, 0.6, Math.hypot(u, v) / 220);
			const q = Math.hypot(u / 222, v / (v < 0 ? 244 : 158)) * lob + 0.26 * (fbm(x, z, 1 / 92, 3) - 0.5);
			let t = old, w = 0;
			if (q < 1) {
				const hill = 76 * (1 - Math.sqrt(q * q + 0.0016)) ** 0.92 * (1 + 0.36 * (fbm(x + 50, z, 1 / 70, 2) - 0.5));
				t = lerp(old, base[k] + Math.max(hill, 0), ss(1, 0.93, q) * g.free[k]); w = ss(0.97, 0.88, q) * ss(0.4, 1, g.free[k]);
			}
			if (a % 2 === 0 && b % 2 === 0) { const o = ((b / 2) * nx + a / 2) * 2; cut[o] = Math.round(t * 100); cut[o + 1] = Math.round(w * 1000); }
			return t - w * (STEP + 0.35);
		}));
		// the crest is level: the paved round there (terraces.gd: cap) looks out over every paddy
		const u = (-868 - g.x0) / CELL, v = (78 - g.z0) / CELL, i = Math.floor(u), j = Math.floor(v), T = (a, b) => cut[(b * nx + a) * 2] / 100;
		const crest = Math.floor(lerp(lerp(T(i, j), T(i + 1, j), u - i), lerp(T(i, j + 1), T(i + 1, j + 1), u - i), v - j) / STEP) * STEP - 0.3;
		for (let o = 0; o < cut.length; o += 2) cut[o] = Math.min(cut[o], Math.round(crest * 100));
		g.apply(g.grid((x, z, old, a, b) => { const o = (Math.min(Math.round(b / 2), nz - 1) * nx + Math.min(Math.round(a / 2), nx - 1)) * 2; return cut[o + 1] > 900 ? Math.min(old, crest - STEP - 0.35) : old; }));
		files['stair.bin'] = Buffer.from(cut.buffer);
		say(g, { centre: [-868, 78], r: 235, step: STEP, cut: { file: 'stair.bin', x0: g.x0, z0: g.z0, cell: CELL, nx, nz, hole: 11.5 }, crest: spot('crest', -868, 78), spots: [spot('sluice_house', -896, -52), spot('tea_bench', -960, -60)] });
	}

	return { regs, regions: out, files };
}
