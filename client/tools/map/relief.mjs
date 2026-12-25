// The broad relief of the island (docs/systems/regions.md), before the shaped regions: every land gets ground of its own,
// running water cuts valleys into it, the two brooks wander over their plains, and the coast stops being one ramp:
// cliffs, beaches, rock shelves, shallows. tools/map/gen-map.mjs calls relief(T) between the round-20 landforms and
// tools/map/regions.mjs; it edits T.H in place.
// The baked island has the same ~2 m bumps every 100 m from shore to shore, straight ditches for brooks and one 30 degree
// ramp all round it. Every gameplay point keeps its ground: nothing moves inside a kept disc or line, and what moves
// round it does so at the slope of a natural bank.

/** Exact distance (m) of every cell to the nearest cell where mask is set (Felzenszwalb & Huttenlocher), n x n. */
export function distance(mask, n, step) {
	const INF = 1e12, g = new Float64Array(n * n), f = new Float64Array(n), v = new Int32Array(n), z = new Float64Array(n + 1), out = new Float32Array(n * n);
	for (let k = 0; k < n * n; k++) g[k] = mask[k] ? 0 : INF;
	const pass = (get, set) => {
		for (let q = 0; q < n; q++) f[q] = get(q);
		let k = 0; v[0] = 0; z[0] = -INF; z[1] = INF;
		for (let q = 1; q < n; q++) {
			let s = ((f[q] + q * q) - (f[v[k]] + v[k] * v[k])) / (2 * q - 2 * v[k]);
			while (s <= z[k]) { k--; s = ((f[q] + q * q) - (f[v[k]] + v[k] * v[k])) / (2 * q - 2 * v[k]); }
			k++; v[k] = q; z[k] = s; z[k + 1] = INF;
		}
		k = 0;
		for (let q = 0; q < n; q++) { while (z[k + 1] < q) k++; set(q, (q - v[k]) * (q - v[k]) + f[v[k]]); }
	};
	for (let i = 0; i < n; i++) pass((q) => g[q * n + i], (q, d) => { g[q * n + i] = d; });
	for (let j = 0; j < n; j++) pass((q) => g[j * n + q], (q, d) => { out[j * n + q] = Math.sqrt(d) * step; });
	return out;
}

/** Box blur, three passes (about a gaussian of sigma r cells), with weights: sum(w v) / sum(w). */
function blur(v, w, n, r) {
	const a = new Float64Array(n * n), b = new Float64Array(n * n);
	for (let k = 0; k < n * n; k++) { a[k] = v[k] * w[k]; b[k] = w[k]; }
	const line = new Float64Array(n);
	const run = (q) => {
		for (let p = 0; p < 3; p++) for (const across of [true, false]) for (let j = 0; j < n; j++) {
			const at = across ? (i) => j * n + i : (i) => i * n + j;
			let s = 0; for (let i = -r; i <= r; i++) s += q[at(Math.min(Math.max(i, 0), n - 1))];
			for (let i = 0; i < n; i++) { line[i] = s; s += q[at(Math.min(i + r + 1, n - 1))] - q[at(Math.max(i - r, 0))]; }
			for (let i = 0; i < n; i++) q[at(i)] = line[i] / (2 * r + 1);
		}
	};
	run(a); run(b);
	const out = new Float32Array(n * n);
	for (let k = 0; k < n * n; k++) out[k] = b[k] > 1e-6 ? a[k] / b[k] : v[k];
	return out;
}

/** Running water on a grid (stream power; Braun & Willett 2013): each round floods the hollows, sends every cell's water
 *  down the steepest way, and cuts by the square root of the area drained, once enough water has gathered; creep rounds
 *  the ridges. h (nx x nz, m, cells `step` m apart) is edited in place.
 *  cut[k] how well a cell erodes (0 = never), base[k] a cell water leaves by (the edge of the grid always is one),
 *  K strength, head a channel starts where head x head m have drained into one cell, creep 0..0.2, rounds, most(h) m. */
export function erode(h, nx, nz, step, { cut, base = null, K = 0.016, head = 26, creep = 0.055, rounds = 44, most = null }) {
	const n = nx * nz, NB = [-1, 1, -nx, nx, -nx - 1, -nx + 1, nx - 1, nx + 1], DIST = NB.map((_, q) => (q < 4 ? 1 : Math.SQRT2) * step);
	const inside = new Uint8Array(n), live = [], start = Float32Array.from(h);
	for (let j = 1; j < nz - 1; j++) for (let i = 1; i < nx - 1; i++) { const k = j * nx + i; if (!(base && base[k])) { live.push(k); inside[k] = 1; } }
	const rec = new Int32Array(n), recD = new Float32Array(n), area = new Float32Array(n), full = new Float32Array(n), seen = new Uint8Array(n), order = new Int32Array(live.length);
	const heapK = new Int32Array(n + 1), heapH = new Float32Array(n + 1);
	for (let round = 0; round < rounds; round++) {
		let hn = 0, cnt = 0; seen.fill(0);
		const push = (k, y) => { let c = ++hn; while (c > 1 && heapH[c >> 1] > y) { heapK[c] = heapK[c >> 1]; heapH[c] = heapH[c >> 1]; c >>= 1; } heapK[c] = k; heapH[c] = y; };
		const pop = () => {
			const top = heapK[1], k = heapK[hn], y = heapH[hn--]; let c = 1;
			for (;;) { let d = c * 2; if (d > hn) break; if (d < hn && heapH[d + 1] < heapH[d]) d++; if (heapH[d] >= y) break; heapK[c] = heapK[d]; heapH[c] = heapH[d]; c = d; }
			heapK[c] = k; heapH[c] = y; return top;
		};
		for (const k of live) for (const d of NB) if (!inside[k + d]) { seen[k] = 1; rec[k] = -1; full[k] = h[k]; push(k, h[k]); break; }
		while (hn > 0) {
			const k = pop(); order[cnt++] = k;
			for (let q = 0; q < 8; q++) { const o = k + NB[q]; if (!inside[o] || seen[o]) continue; seen[o] = 1; rec[o] = k; recD[o] = DIST[q]; full[o] = Math.max(h[o], full[k] + 0.0002 * step); push(o, full[o]); }
		}
		for (let c = 0; c < cnt; c++) {
			const k = order[c]; if (rec[k] < 0) continue;
			let best = (full[k] - full[rec[k]]) / recD[k];
			for (let q = 0; q < 8; q++) { const o = k + NB[q]; if (!inside[o]) continue; const s = (full[k] - full[o]) / DIST[q]; if (s > best) { best = s; rec[k] = o; recD[k] = DIST[q]; } }
		}
		for (let c = 0; c < cnt; c++) area[order[c]] = step * step;
		for (let c = cnt - 1; c >= 0; c--) { const k = order[c]; if (rec[k] >= 0) area[rec[k]] += area[k]; }
		for (let c = 0; c < cnt; c++) {
			const k = order[c], r = rec[k]; if (r < 0 || cut[k] <= 0) continue;
			const f = K * cut[k] * Math.max(0, Math.sqrt(area[k]) - head) / recD[k] * 8;
			if (h[r] < h[k]) h[k] = (h[k] + f * h[r]) / (1 + f);
		}
		full.set(h);
		for (const k of live) if (cut[k] > 0) h[k] += creep * Math.min(1, cut[k]) * (full[k - 1] + full[k + 1] + full[k - nx] + full[k + nx] - 4 * full[k]);
	}
	let deep = 0, sum = 0;
	for (const k of live) { let d = start[k] - h[k]; if (d > 0 && most) { const m = most(start[k], k); d = m * (1 - Math.exp(-d / m)); h[k] = start[k] - d; } deep = Math.max(deep, d); sum += Math.max(0, d); }
	return { deepest: Math.round(deep * 10) / 10, mean: Math.round(100 * sum / Math.max(1, live.length)) / 100 };
}

const SPLINE = (f) => Array.from({ length: f }, (_, p) => { const t = p / f; return [(1 - t) ** 3 / 6, (3 * t ** 3 - 6 * t * t + 4) / 6, (-3 * t ** 3 + 3 * t * t + 3 * t + 1) / 6, t ** 3 / 6]; });

/** erode() on every f-th cell; the change comes back through a cubic B-spline, so valleys are smooth and f times as wide. */
export function erodeWide(h, nx, nz, step, f, opt) {
	const mx = Math.floor((nx - 1) / f) + 1, mz = Math.floor((nz - 1) / f) + 1, pick = (v, T = Float32Array) => { const o = new T(mx * mz); for (let j = 0; j < mz; j++) for (let i = 0; i < mx; i++) o[j * mx + i] = v[j * f * nx + i * f]; return o; };
	const c = pick(h), from = Float32Array.from(c), stats = erode(c, mx, mz, step * f, { ...opt, cut: pick(opt.cut), base: opt.base ? pick(opt.base, Uint8Array) : null });
	const B = SPLINE(f), d = c.map((v, k) => v - from[k]);
	for (let j = f; j < (mz - 2) * f; j++) for (let i = f; i < (mx - 2) * f; i++) {
		const a = Math.floor(i / f), b = Math.floor(j / f), U = B[i % f], V = B[j % f]; let s = 0;
		for (let q = 0; q < 4; q++) { const r = (b - 1 + q) * mx + a - 1; s += V[q] * (U[0] * d[r] + U[1] * d[r + 1] + U[2] * d[r + 2] + U[3] * d[r + 3]); }
		h[j * nx + i] += s;
	}
	return stats;
}

// how a land is built. bumps: share kept of the bake's bumps (< 60 m, 60-160 m, 160-400 m long); swell: m high, m long,
// and how much longer across the wind; cut: how well running water works on it, deep: how deep it may (m, low ground);
// ribs: rock ribs on its slopes (m); eggs: drumlins (m); shores: old shorelines, one above the other; step: a river
// terrace (m). Where each comes from: docs/systems/regions.md
const FORM = {
	home: { bumps: [0.45, 0.6, 1], swell: [2.2, 260, 1], cut: 0.5 },
	heather: { bumps: [0.6, 0.8, 1], swell: [5, 210, 1], cut: 0.8, deep: 11 },
	hay: { bumps: [0.1, 0.15, 0.7], swell: [11, 430, 1.4], cut: 0.35 },
	steppe: { bumps: [0.12, 0.15, 0.7], swell: [11, 250, 3.4], cut: 0.15 },
	lakeside: { bumps: [0.25, 0.35, 0.7], swell: [1.4, 160, 1], cut: 0.5, shores: 1 },
	alpine: { bumps: [1, 1.1, 1.1], swell: [8, 200, 1], cut: 1.25, deep: 16, ribs: 5 },
	birch: { bumps: [0.3, 0.35, 0.9], swell: [2, 260, 1], cut: 0.3, eggs: 13 },
	pass: { bumps: [1, 1, 1.1], swell: [8, 190, 1], cut: 1.3, deep: 16, ribs: 11 },
	avenue: { bumps: [0.2, 0.3, 0.8], swell: [2, 300, 1], cut: 0.3, step: 7 },
	deepwood: { bumps: [0.9, 0.9, 1], swell: [7, 140, 1], cut: 1.3, deep: 14 },
	vale: { bumps: [0.25, 0.4, 1.2], swell: [15, 290, 1], cut: 1.9, deep: 24 },
};
const WILD = { bumps: [0.8, 0.8, 1], swell: [2, 200, 1], cut: 0.8 };   // under a region: its own shape follows later

export function relief(T) {
	const { H, H0, HALF, ST, N, discs, lines, colliders, lands, vnoise, fbm, cells, hash2, ss, clamp, lerp } = T;
	const report = {}, raw = (x, z) => H0[clamp(Math.round((z + HALF) / ST), 0, N - 1) * N + clamp(Math.round((x + HALF) / ST), 0, N - 1)];
	const cellAt = (x, z) => clamp(Math.round((z + HALF) / ST), 0, N - 1) * N + clamp(Math.round((x + HALF) / ST), 0, N - 1);
	const before = Float32Array.from(H);

	// ---- what stays, and how far away it is ---------------------------------------------------------------------------
	const hold = new Uint8Array(N * N), river = new Uint8Array(N * N);
	const disc = (m, x, z, r) => {
		for (let j = Math.max(0, Math.ceil((z - r + HALF) / ST)); j <= Math.min(N - 1, Math.floor((z + r + HALF) / ST)); j++)
			for (let i = Math.max(0, Math.ceil((x - r + HALF) / ST)); i <= Math.min(N - 1, Math.floor((x + r + HALF) / ST)); i++)
				if (Math.hypot(i * ST - HALF - x, j * ST - HALF - z) <= r) m[j * N + i] = 1;
	};
	const walk = (pts, gap, f) => { for (let k = 0; k + 1 < pts.length; k++) { const [ax, az] = pts[k], [bx, bz] = pts[k + 1], l = Math.hypot(bx - ax, bz - az); for (let s = 0; s <= l; s += gap) f(ax + (bx - ax) * s / l, az + (bz - az) * s / l, -(bz - az) / l, (bx - ax) / l); } };
	for (const [x, z, r] of [...discs, ...colliders]) disc(hold, x, z, r);
	const MOUTH = [[-889, -1345], [-884, -1268]];   // the west brook runs on to the sea at Cedar Cove
	for (const [pts, r, why] of [...lines, [[...MOUTH, [-879, -1177]], 32, 'river:mouth']]) {
		const water = why.startsWith('river:');
		walk(pts, 2, (x, z, nx, nz) => {
			if (water && Math.max(raw(x + 30 * nx, z + 30 * nz), raw(x - 30 * nx, z - 30 * nz)) < 0) return;   // out at sea the line means nothing
			disc(water ? river : hold, x, z, water ? 12 : r);
		});
	}
	const moved = new Uint8Array(N * N), wet = new Uint8Array(N * N);
	for (let k = 0; k < N * N; k++) { moved[k] = Math.abs(H[k] - H0[k]) > 0.1 ? 1 : 0; wet[k] = H0[k] < 0 ? 1 : 0; }
	const dHold = distance(hold, N, ST), dMoved = distance(moved, N, ST), dRiver = distance(river, N, ST);
	// the sea without the brooks' beds: what the deep water reaches
	const sea = new Uint8Array(N * N), stack = [0]; sea[0] = 1;
	while (stack.length) {
		const k = stack.pop(), i = k % N;
		for (const q of [i > 0 ? k - 1 : -1, i < N - 1 ? k + 1 : -1, k - N, k + N]) if (q >= 0 && q < N * N && !sea[q] && wet[q] && dRiver[q] > 4) { sea[q] = 1; stack.push(q); }
	}
	const land = new Uint8Array(N * N); for (let k = 0; k < N * N; k++) land[k] = sea[k] ^ 1;
	const dSea = distance(sea, N, ST), dLand = distance(land, N, ST);   // m inland, m offshore

	// how far the ground may be from its old height round a kept thing: a bank, not a cone. The distance is uneven and
	// blurred, or every kept disc would stand on a round plinth and two of them would meet in a crease
	const roomy = new Float32Array(N * N), whole2 = new Float32Array(N * N).fill(1);
	for (let k = 0; k < N * N; k++) { const d = Math.min(dHold[k], 260), x = (k % N) * ST - HALF, z = Math.floor(k / N) * ST - HALF; roomy[k] = d < 240 ? d * (0.72 + 0.56 * vnoise(x / 47 + 5, z / 47)) : d; }
	const soft = blur(roomy, whole2, N, 7);
	for (let k = 0; k < N * N; k++) soft[k] = lerp(Math.min(dHold[k], roomy[k]), soft[k], ss(3, 26, dHold[k]));

	// ==================================================================================================================
	// 1  the ground of each land, on an 8 m grid
	// ==================================================================================================================
	const M = 641, S = 8;
	const down = (v) => { const o = new Float32Array(M * M); for (let j = 0; j < M; j++) for (let i = 0; i < M; i++) o[j * M + i] = v[Math.min(j * 4, N - 1) * N + Math.min(i * 4, N - 1)]; return o; };
	const tap8 = (g, x, z) => { const u = clamp((x + HALF) / S, 0, M - 1.001), v = clamp((z + HALF) / S, 0, M - 1.001), i = Math.floor(u), j = Math.floor(v), f = u - i, q = v - j, k = j * M + i; return (g[k] * (1 - f) + g[k + 1] * f) * (1 - q) + (g[k + M] * (1 - f) + g[k + M + 1] * f) * q; };
	const h0 = down(H), hold8 = down(dHold), moved8 = down(dMoved), river8 = down(dRiver), sea8 = down(dSea);
	{
		const whole = new Float32Array(M * M), w = new Float32Array(M * M);
		for (let k = 0; k < M * M; k++) {
			whole[k] = sea8[k] > 24 && moved8[k] > 0 && river8[k] > 60 ? 1 : 0.0001;   // what the averages may look at
			w[k] = ss(2, 38, hold8[k]) * ss(26, 84, sea8[k]) * ss(4, 60, moved8[k]) * ss(26, 78, river8[k]);
		}
		const b1 = blur(h0, whole, M, 1), b2 = blur(h0, whole, M, 4), b3 = blur(h0, whole, M, 11);
		const forms = lands.names.map((n) => FORM[n] || WILD), hill = new Float32Array(M * M), cut = new Float32Array(M * M), deep = new Float32Array(M * M), base = new Uint8Array(M * M);
		const CA = Math.cos(0.62), SA = Math.sin(0.62);
		// broad round summits of the moor, each with a tor on it (m: x, z, radius, height)
		const DOMES = [[1190, -215, 170, 19], [1455, 95, 150, 16], [1215, 330, 165, 18], [1500, -470, 150, 15], [1130, 90, 120, 11]];
		const eggs = []; { const ang = -0.6, c = Math.cos(ang), q = Math.sin(ang); for (let j = -26; j <= 26; j++) for (let i = -18; i <= 18; i++) { const u = (i + (j & 1) * 0.5 + 0.5 * (hash2(i, j) - 0.5)) * 235, v = (j + 0.5 * (hash2(j, i + 9) - 0.5)) * 98; eggs.push({ x: u * c - v * q, z: u * q + v * c, l: 78 + 62 * hash2(i + 5, j), w: 27 + 13 * hash2(i, j + 5), h: 0.55 + 0.6 * hash2(i + 3, j + 8) }); } }
		const eggAt = (x, z) => { let h = 0; const c = Math.cos(-0.6), q = Math.sin(-0.6); for (const e of eggs) { const dx = x - e.x, dz = z - e.z; if (dx * dx + dz * dz > 62500) continue; const u = (dx * c + dz * q) / e.l, v = (-dx * q + dz * c) / e.w; h = Math.max(h, e.h * Math.exp(-0.9 * (u < 0 ? 1.7 * u * u : 0.75 * u * u) - 0.9 * v * v)); } return h; };
		for (let k = 0; k < M * M; k++) {
			hill[k] = h0[k]; base[k] = sea8[k] <= 0 || river8[k] < 4 ? 1 : 0;
			if (w[k] <= 0) continue;
			const x = (k % M) * S - HALF, z = Math.floor(k / M) * S - HALF;
			const tall = ss(6, 84, hold8[k]);   // what is metres high needs more room round a kept place
			let y = 0, e = 0, m = 0;
			for (const [id, q] of lands.shares(x, z)) {
				const f = forms[id], [amp, len, long] = f.swell;
				const u = (x * CA + z * SA) / (len * long), v = (z * CA - x * SA) / len;
				let s = 3.4 * amp * (fbm(u * 100 + 31 * id, v * 100, 0.01, 2) - 0.5) * tall;
				if (f.eggs) s += f.eggs * eggAt(x, z) * tall;
				if (f.step) s += f.step * (ss(-0.016, 0.016, fbm(x + 900, z, 1 / 420, 2) - 0.5) - 0.5) * tall;
				if (f.ribs) s += f.ribs * (0.5 - Math.abs(2 * fbm(x, z + 500, 1 / 105, 3) - 1)) * 1.6;
				let h = b3[k] + f.bumps[2] * (b2[k] - b3[k]) + f.bumps[1] * (b1[k] - b2[k]) + f.bumps[0] * (h0[k] - b1[k]) + s;
				if (f.shores) { const st = 3.4, t = h / st, fr = t - Math.floor(t); h = lerp(h, (Math.floor(t) + ss(0.62, 1, fr)) * st, 0.7); }
				y += q * h; e += q * f.cut; m += q * (f.deep || 8);
			}
			for (const [dx, dz, r, up] of DOMES) { const q = Math.hypot(x - dx, z - dz) / r; if (q < 1.6) y += up * Math.exp(-2.2 * q * q) * tall; }
			hill[k] = lerp(h0[k], y, w[k]); deep[k] = m;
			cut[k] = e * w[k] * (0.75 + 0.5 * vnoise(x / 90, z / 90));
		}
		report.valleys = erode(hill, M, M, S, { cut, base, most: (y, k) => deep[k] + 70 * ss(55, 160, y) });
		report.domes = DOMES.map(([x, z, r, up]) => ({ x, z, r, up }));
		// up to the 2 m grid with a cubic B-spline: no facets on the smooth ground
		const dh = new Float32Array(M * M); for (let k = 0; k < M * M; k++) dh[k] = hill[k] - h0[k];
		const B = SPLINE(4);
		for (let j = 8; j < N - 8; j++) for (let i = 8; i < N - 8; i++) {
			const k = j * N + i; if (!(dSea[k] > 20 && dMoved[k] > 0 && dHold[k] > 0)) continue;
			const a = i >> 2, b = j >> 2, U = B[i & 3], V = B[j & 3]; let s = 0;
			for (let q = 0; q < 4; q++) { const r = (b - 1 + q) * M + a - 1; s += V[q] * (U[0] * dh[r] + U[1] * dh[r + 1] + U[2] * dh[r + 2] + U[3] * dh[r + 3]); }
			H[k] += s * ss(0, 12, dMoved[k]);
		}
	}

	{
		// the Long Edge, a cuesta across the middle of the island: a slope of 340 m that ends in a wall over the steppe;
		// the road goes through a gap in it. crest: x at z, eased between the points
		const EDGE = [[-640, 505], [-540, 560], [-440, 612], [-340, 578], [-240, 622], [-150, 636], [-60, 640], [40, 598], [130, 640], [220, 612], [260, 600]];
		const crest = (z) => { let q = 0; while (q < EDGE.length - 2 && z > EDGE[q + 1][0]) q++; const t = clamp((z - EDGE[q][0]) / (EDGE[q + 1][0] - EDGE[q][0]), 0, 1); return lerp(EDGE[q][1], EDGE[q + 1][1], t * t * (3 - 2 * t)); };
		// buttresses 40-90 m wide with gullies between them; a sheer cap, a ledge that comes and goes, a second wall, scree
		const edgeAt = (x, z) => {
			const v0 = x - crest(z) + 90 * (fbm(x + 60, z, 1 / 170, 2) - 0.5); if (v0 > 350 || v0 < -190) return 0;
			const notch = (1 - Math.abs(2 * fbm(x * 0.55 + 90, z, 1 / 64, 2) - 1)) ** 4, v = v0 - 16 * (fbm(x, z + 60, 1 / 26, 2) - 0.5) - 46 * notch;   // > 0 on the slope's side
			const top = (36 + 24 * vnoise(z / 150, 4)) * ss(-655, -560, z) * ss(262, 170, z + 60 * (vnoise(x / 70, 3) - 0.5)) * (1 - ss(-30, 350, v0));
			if (v >= 0) return top;
			const cap = 0.36 + 0.16 * vnoise(z / 24, 9), ledge = 1.5 + 9 * vnoise(x / 60, z / 19) ** 2, o = -v;
			return top * (1 - cap * ss(0, 3.4, o) - (0.80 - cap) * ss(3 + ledge, 7 + ledge, o) - 0.20 * (1 - Math.exp(-Math.max(0, o - 5 - ledge) / 26)) / (1 - Math.exp(-4)));
		};
		for (let j = Math.floor((-690 + HALF) / ST); j < (330 + HALF) / ST; j++) for (let i = Math.floor((340 + HALF) / ST); i < (1080 + HALF) / ST; i++) {
			const k = j * N + i, room = ss(3, 78, soft[k]) * ss(4, 60, dMoved[k]) * ss(80, 210, dRiver[k] + 70 * (vnoise(i / 30, j / 30) - 0.5)); if (room <= 0) continue;
			H[k] += Math.max(0, edgeAt(i * ST - HALF, j * ST - HALF)) * room;
		}
		report.edge = EDGE.map(([z, x]) => [x, z]);
	}

	// ---- ponds: kettles between the drumlins, dark tarns on the moor, a salt pan on the steppe, dew ponds on the downs --
	report.ponds = [];
	for (const [id, px, pz, r, deep] of [
		['kettle_a', -560, -262, 27, 2.6], ['kettle_b', -430, -385, 21, 2.4], ['kettle_c', -930, -400, 24, 2.4], ['kettle_d', -1195, -905, 25, 2.6], ['kettle_e', -1765, -705, 26, 2.4],
		['tarn_a', 1265, -10, 21, 3.2], ['tarn_b', 1390, 268, 24, 3.2], ['tarn_c', 1560, -330, 17, 2.8], ['pan', 215, -235, 38, 0.8], ['farm_a', 850, 175, 20, 1.8], ['farm_b', 770, -300, 18, 1.8],
		['mere_a', 318, 520, 31, 2.2], ['mere_b', -150, 330, 25, 2.2], ['dew_a', -655, 400, 14, 1.4], ['dew_b', -1255, 500, 15, 1.4], ['lily', -1690, 150, 27, 1.9], ['mill', 1870, 250, 22, 2.0], ['ice_tarn', -505, -730, 23, 4]]) {
		// the nearest place with room, in a hollow
		let best = null;
		for (let q = 0; q < 1200; q++) {
			const a = q * 2.39996, R = 2.6 * Math.sqrt(q), x = px + R * Math.cos(a), z = pz + R * Math.sin(a), k = cellAt(x, z); if (dHold[k] < r + 16 || dRiver[k] < r + 70 || dSea[k] < r + 80 || dMoved[k] < r + 40) continue;
			let ring = 0, lo = 1e9, hi = -1e9; for (let e = 0; e < 16; e++) { const h = H[cellAt(x + (r + 10) * Math.cos(e / 16 * 2 * Math.PI), z + (r + 10) * Math.sin(e / 16 * 2 * Math.PI))]; ring += h / 16; lo = Math.min(lo, h); hi = Math.max(hi, h); }
			const cost = (H[k] - ring) * 1.5 + (hi - lo) * 1.2 + R * 0.06; if (!best || cost < best.cost) best = { x, z, cost, lo, ring };
		}
		if (!best) { report.ponds.push({ id, missing: true }); continue; }
		const { x, z } = best, level = Math.round((best.lo * 0.65 + best.ring * 0.35 - 0.4) * 100) / 100, R = r + 46;
		for (let j = Math.ceil((z - R + HALF) / ST); j <= (z + R + HALF) / ST; j++) for (let i = Math.ceil((x - R + HALF) / ST); i <= (x + R + HALF) / ST; i++) {
			const dx = i * ST - HALF - x, dz = j * ST - HALF - z, d = Math.hypot(dx, dz), th = Math.atan2(dz, dx), k = j * N + i, old = H[k];
			const edge = r * (0.86 + 0.42 * (fbm(Math.cos(th) * 1.5 + x, Math.sin(th) * 1.5 + z, 1, 3) - 0.5)), e = d - edge;
			const h = e < 0 ? level - 0.12 - deep * ss(0, edge * 0.7, -e) : clamp(old, level + 0.06 + 0.32 * ss(0, 7, e) - 0.16 * Math.max(0, e - 12), level + 0.10 + 0.10 * e + 0.010 * e * e);
			H[k] = lerp(old, h, ss(R, R - 16, d));
		}
		report.ponds.push({ id, x: Math.round(x * 10) / 10, z: Math.round(z * 10) / 10, r: Math.round(r * 1.1 * 10) / 10, level });
	}

	// ==================================================================================================================
	// 2  the brooks: bends of their own, pools and shallows, gravel on the inside of a bend, old arms still wet
	// ==================================================================================================================
	report.rivers = [];
	const brook = (id, pts, { wild, sway, plain, half }) => {   // functions of the way s (m): how far the old bed gives way, how wide it swings, its plain, its half width
		let P = pts.map((p) => [p[0], p[1]]);
		for (let r = 0; r < 4; r++) P = P.flatMap((p, i) => (i + 1 < P.length ? [[lerp(p[0], P[i + 1][0], 0.25), lerp(p[1], P[i + 1][1], 0.25)], [lerp(p[0], P[i + 1][0], 0.75), lerp(p[1], P[i + 1][1], 0.75)]] : [p]));
		P.unshift(pts[0]);
		const C = []; let carry = 0, s0 = 0;
		for (let k = 0; k + 1 < P.length; k++) { const [ax, az] = P[k], [bx, bz] = P[k + 1], l = Math.hypot(bx - ax, bz - az); if (l < 1e-6) continue; let s = carry; for (; s < l; s += 4) C.push({ x: ax + (bx - ax) * s / l, z: az + (bz - az) * s / l, nx: -(bz - az) / l, nz: (bx - ax) / l, s: s0 + s }); carry = s - l; s0 += l; }
		// how far it may swing: not into anything kept, and not where it runs through a gorge or into a lake
		const room = C.map((c) => sway(c.s) * wild(c.s) * ss(26, 84, Math.min(dHold[cellAt(c.x, c.z)], dHold[cellAt(c.x + 20 * c.nx, c.z + 20 * c.nz)], dHold[cellAt(c.x - 20 * c.nx, c.z - 20 * c.nz)])));
		const low = room.map((_, i) => { let m = 1e9; for (let k = Math.max(0, i - 9); k <= Math.min(C.length - 1, i + 9); k++) m = Math.min(m, room[k]); return m; });
		const swing = low.map((_, i) => { let s = 0, t = 0; for (let k = Math.max(0, i - 12); k <= Math.min(C.length - 1, i + 12); k++) { s += low[k]; t++; } return s / t; });
		let ph = 0.7;
		C.forEach((c, i) => {
			ph += 4 * Math.PI * 2 / (lerp(190, 330, vnoise(c.s / 260, 7)) * lerp(0.6, 1, ss(12, 40, plain(c.s)))); c.bend = Math.sin(ph); c.wild = wild(c.s);
			const m = swing[i] * c.bend * (0.75 + 0.5 * vnoise(c.s / 170, 3));
			c.x += c.nx * m; c.z += c.nz * m; c.near = Math.min(...[0, 24, -24].map((o) => soft[cellAt(c.x + o * c.nx, c.z + o * c.nz)])); c.half = lerp(13, half(c.s) * (0.62 + 0.72 * vnoise(c.s / 62, 11) + 0.22 * vnoise(c.s / 17, 5)), c.wild);
		});
		C.forEach((c, i) => { let lo = 1e9; for (let k = Math.max(0, i - 8); k <= Math.min(C.length - 1, i + 8); k++) lo = Math.min(lo, C[k].near); c.open = plain(c.s) * ss(10, 96, lo); });   // no plain where a bridge, a ford or a house stands by the water
		C.forEach((c, i) => { let q = 0, t = 0; for (let k = Math.max(0, i - 12); k <= Math.min(C.length - 1, i + 12); k++) { q += C[k].open; t++; } c.plain = q / t; });
		const bed = new Uint8Array(N * N), near = new Map();
		for (const c of C) {
			disc(bed, c.x, c.z, c.half);
			const R = 34; for (let j = Math.ceil((c.z - R + HALF) / ST); j <= (c.z + R + HALF) / ST; j++) for (let i = Math.ceil((c.x - R + HALF) / ST); i <= (c.x + R + HALF) / ST; i++) { const dx = i * ST - HALF - c.x, dz = j * ST - HALF - c.z, d = Math.hypot(dx, dz), k = j * N + i, o = near.get(k); if (d > R) continue; if (!o) near.set(k, [d, (dx * c.nx + dz * c.nz) * c.bend, d - c.half]); else { o[2] = Math.min(o[2], d - c.half); if (d < o[0]) { o[0] = d; o[1] = (dx * c.nx + dz * c.nz) * c.bend; } } }
		}
		const out = distance(bed, N, ST), dry = new Uint8Array(N * N); for (let k = 0; k < N * N; k++) dry[k] = bed[k] ^ 1;
		const inn = distance(dry, N, ST);
		// the share of the wild stretch a place belongs to: the nearest point of the course
		const wide = new Float32Array(N * N).fill(-1), flood = new Float32Array(N * N), reach = 280;
		{ const seed = new Map(); for (const c of C) seed.set(cellAt(c.x, c.z), c); const Q = [...seed.keys()]; for (const [k, c] of seed) { wide[k] = c.wild; flood[k] = c.plain; } for (let q = 0; q < Q.length; q++) { const k = Q[q]; for (const o of [k - 1, k + 1, k - N, k + N]) if (wide[o] < 0 && out[o] < reach) { wide[o] = wide[k]; flood[o] = flood[k]; Q.push(o); } } }
		const one = new Float32Array(M * M).fill(1), mix = blur(down(wide).map((v) => Math.max(0, v)), one, M, 3), span = blur(down(flood), one, M, 3);
		for (let k = 0; k < N * N; k++) {
			const n = near.get(k), d = n ? n[2] : out[k]; if (d > reach || dHold[k] <= 0 || sea[k]) continue;   // the bank from the exact distance: a raster's would be a flight of steps
			const x = (k % N) * ST - HALF, z = Math.floor(k / N) * ST - HALF, along = tap8(mix, x, z) * ss(reach, reach - 90, d); if (along <= 0.002) continue;
			const old = H[k], outer = n ? ss(-0.2, 0.7, n[1] / Math.max(4, n[0])) : 0.5;
			let h;
			if (d <= 0) h = -0.15 - Math.min(2.3, 0.26 * Math.max(n ? -d : inn[k], 0)) - 0.3 * vnoise(x / 6, z / 6);
			else {
				const broad = tap8(span, x, z), floor = broad * ss(0.36, 0.64, fbm(x + 40, z - 300, 1 / 190, 2)), q = Math.max(0, d - 6 - floor), rise = lerp(0.13, 0.62, ss(0.36, 0.60, fbm(x - 800, z, 1 / 230, 2)));
				const bank = lerp(0.075 * d, 1.5 * ss(0, 3.4, d), outer), lawn = 1.15 + 0.011 * d + 1.0 * (fbm(x, z, 1 / 30, 2) - 0.5);
				const flat = lerp(Math.min(bank, lawn), lawn, ss(8, 20, d)), far = Math.max(0, d - 110 - 80 * fbm(x - 300, z + 40, 1 / 140, 2)), side = flat + q * rise + 0.0016 * q * q * rise + 0.007 * far * far;
				h = clamp(old, flat, side);
				if (floor > 34) { const o = Math.abs(fbm(x + 500, z, 1 / 120, 2) - 0.5); h = Math.min(h, lerp(-0.8, h, clamp(ss(0.006, 0.021, o) + ss(14, 6, d) + ss(floor - 20, floor - 6, d) + ss(0.53, 0.47, fbm(x, z + 500, 1 / 90, 2)), 0, 1))); }   // an old arm, still wet
				const steep = ss(4, 14, old - lawn) * ss(6, 20, d) * ss(120, 60, d);   // the old even banks: ribs of rock and little gullies
				if (steep > 0) h = Math.max(flat, h + steep * (9 * (fbm(x + 0.5 * z, z - 0.5 * x, 1 / 30, 3) - 0.52) + 5 * (0.4 - Math.abs(2 * fbm(x, z + 900, 1 / 46, 2) - 1))));
				h = Math.max(h, old - 0.13 * soft[k] - 0.0030 * soft[k] * soft[k]);   // spurs run out to what is kept
			}
			H[k] = lerp(old, h, along);
		}
		report.rivers.push({ id, pts: C.filter((_, i) => i % 6 === 0 || i === C.length - 1).map((c) => [Math.round(c.x * 10) / 10, Math.round(c.z * 10) / 10, Math.round(c.half * 10) / 10]) });
	};
	const river0 = (id) => T.water.rivers.find((r) => r.id === id).pts;
	// the east brook rises in a blue spring under a rock, wanders over its plain, rests in the Mirror Lake and falls away
	// to the south coast through a narrow green valley
	brook('eastbrook', river0('eastbrook'), { wild: () => 1, sway: (s) => 46 * ss(70, 260, s) * ss(1330, 1130, s) + 34 * ss(1560, 1680, s), plain: (s) => lerp(8, 120, ss(60, 330, s) * ss(1330, 1130, s)) + 16 * ss(1560, 1700, s), half: (s) => lerp(lerp(15, 5.5, ss(8, 30, s)), 13.5, ss(60, 330, s)) });
	// its well under the rock: a funnel thirteen metres deep, so the water is as blue as ink (the Blautopf at Blaubeuren)
	for (let j = Math.floor((505 + HALF) / ST); j < (550 + HALF) / ST; j++) for (let i = Math.floor((1390 + HALF) / ST); i < (1444 + HALF) / ST; i++) {
		const k = j * N + i, x = i * ST - HALF, z = j * ST - HALF, d = Math.hypot(x - 1418, (z - 527) * 1.15) + 3.4 * (fbm(x, z, 1 / 9, 2) - 0.5); if (dHold[k] <= 0 || H[k] > -0.6) continue;
		H[k] = Math.min(H[k], -2.4 - 10.6 * ss(12.5, 3.5, d));
	}
	brook('westbrook', [...MOUTH, ...river0('westbrook')], { wild: (s) => ss(8, 40, s), sway: (s) => lerp(24, 36, ss(637, 777, s)) * ss(1037, 960, s), plain: (s) => lerp(9, 46, ss(637, 797, s)), half: (s) => lerp(8.4, 13, ss(637, 837, s)) });

	// ==================================================================================================================
	// 2b  镜湖 the Mirror Lake: a long lake in the valley under the Frostwatch, whose peak stands in it upside down on a
	// still morning; meadows and a gravel beach on the north side, a steep wooded shore on the south, one small isle
	// (Kawaguchi, Bled, Loch Awe, Lake Matheson)
	// ==================================================================================================================
	{
		const LOBES = [[-66, 470, 34], [4, 442, 60], [84, 412, 84], [168, 396, 98], [250, 404, 86], [322, 402, 54], [384, 380, 30]], ISLE = [214, 392, 21], line = (x) => 470 - 0.2 * (x + 66);
		let n = 0;
		for (let j = Math.floor((90 + HALF) / ST); j < (720 + HALF) / ST; j++) for (let i = Math.floor((-320 + HALF) / ST); i < (620 + HALF) / ST; i++) {
			const k = j * N + i, x = i * ST - HALF, z = j * ST - HALF; if (dHold[k] <= 0) continue;
			let q = 0; for (const [a, b, r] of LOBES) q += Math.exp((r - Math.hypot(x - a, z - b)) / 20);
			const f = 20 * Math.log(q + 1e-9) + 44 * (fbm(x + 20, z, 1 / 84, 2) - 0.5) + 12 * (fbm(x, z + 20, 1 / 23, 2) - 0.5), old = H[k];   // m inside the shore
			if (f < -215) continue;
			const south = ss(-26, 40, z - line(x)), e = -f;
			let h;
			if (f >= 0) {
				const shelf = lerp(20, 7, south); h = f < shelf ? -0.08 - 0.055 * f : Math.max(-9.5, -0.08 - 0.055 * shelf - lerp(0.26, 0.6, south) * (f - shelf)) + 0.5 * (vnoise(x / 11, z / 11) - 0.5);
				h = lerp(h, Math.min(h, old), ss(6, 0, f)); n++;
			} else {
				const meadow = 0.075 * e + 0.0016 * e * e + 1.2 * ss(10, 16, e) + (fbm(x, z, 1 / 26, 2) - 0.5) * ss(8, 24, e), crag = 0.35 * e + 5.5 * ss(3, 9, e) * ss(0.42, 0.60, fbm(x - 70, z, 1 / 44, 2)) + 0.62 * Math.max(0, e - 6) + 5 * (fbm(x, z, 1 / 19, 3) - 0.5) * ss(4, 16, e);
				const bank = lerp(meadow, crag, south);
				h = old < 0.2 ? old : Math.min(old, bank);
				h = Math.max(h, old - 0.34 * soft[k] - 0.012 * soft[k] * soft[k]);   // the cairn's headland
			}
			const a = Math.hypot(x - ISLE[0], (z - ISLE[1]) * 1.25) / ISLE[2] + 0.4 * (fbm(x, z, 1 / 15, 2) - 0.5);
			if (a < 2.2) h = Math.max(h, a < 1 ? 0.25 + 6.4 * (1 - a * a) : 0.25 - 5.2 * (a - 1));
			H[k] = h;
		}
		report.lakes = [{ id: 'mirror_lake', x: 160, z: 402, r: 235, area: n * ST * ST, isle: { x: ISLE[0], z: ISLE[1], r: ISLE[2] }, view: [150, 508] }];
	}

	// ==================================================================================================================
	// 3  the coast: a new line, and along it cliffs, beaches, rock shelves and green slopes in turn
	// ==================================================================================================================
	{
		// the height of the land behind the shore, carried out over the water
		const back = down(H), bw = new Float32Array(M * M); for (let k = 0; k < M * M; k++) bw[k] = sea8[k] > 58 && river8[k] > 60 ? 1 : 0.00001;
		const near = blur(back, bw, M, 7), far = blur(back, bw, M, 40), got = blur(bw, new Float32Array(M * M).fill(1), M, 7), top8 = new Float32Array(M * M);
		for (let k = 0; k < M * M; k++) top8[k] = lerp(far[k], near[k], ss(0.0002, 0.03, got[k]));
		// coves (a beach with a clear shelf) and green heads (a height that ends in a cliff): where, m
		const COVES = [['home_cove', 2436, 180, 118, [-1, -0.05]], ['lighthouse_cove', 2330, -320, 96, [-1, 0.25]], ['west_cove', -2400, -190, 104, [1, 0.1]], ['cedar_cove', -880, -1290, 92, [0.05, 1]],
			['silver_cove', -520, -1240, 110, [0, 1]], ['blossom_cove', -560, 690, 116, [0.05, -1]], ['amber_cove', -1560, 650, 122, [0.15, -1]], ['downs_cove', 2240, 640, 104, [-0.8, -0.6]]].map(([id, x, z, r, n]) => {
			const l = Math.hypot(...n), u = [n[0] / l, n[1] / l]; let a = x + u[0] * 260, b = z + u[1] * 260;
			while (dSea[cellAt(a, b)] > 0) { a -= u[0] * 2; b -= u[1] * 2; }   // out to the old shore
			return { id, x: a - u[0] * r * 0.3, z: b - u[1] * r * 0.3, r, n: u };
		});
		const HEADS = [['north_head', 2350, -200, 100, 28], ['west_head', -2330, -60, 100, 24], ['south_head', -705, 640, 100, 24], ['vale_head', -300, 655, 88, 20]].map(([id, x, z, r, up]) => ({ id, x, z, r, up }));
		let km = 0; const kinds = [0, 0, 0, 0];
		for (let j = 2; j < N - 2; j++) for (let i = 2; i < N - 2; i++) {
			const k = j * N + i, d0 = dSea[k] > 0 ? dSea[k] : -dLand[k];
			if (d0 > 330 || d0 < -210) continue;
			const free = ss(0, 26, dHold[k]) * ss(10, 90, dMoved[k]) * ss(26, 96, dRiver[k]);
			if (free <= 0) continue;
			const x = i * ST - HALF, z = j * ST - HALF, old = H[k];
			const wind = 74 * (fbm(x + 700, z, 1 / 230, 2) - 0.5) + 40 * (fbm(x, z + 700, 1 / 74, 2) - 0.5) + 9 * (vnoise(x / 13, z / 13) - 0.5);
			let d = d0 + wind * 1.25 - 4, bay = 0, cape = 0;   // d > 0 inland of the new shore
			for (const c of COVES) {
				const dx = x - c.x, dz = z - c.z, r = Math.hypot(dx, dz); if (r > c.r + 200) continue;
				const th = Math.atan2(dz, dx), e = r - c.r * (1 + 0.34 * (fbm(Math.cos(th) * 1.7 + c.x, Math.sin(th) * 1.7 + c.z, 1, 3) - 0.5)), m = clamp(0.5 + (d - e) / 52, 0, 1);
				d = lerp(d, e, m) - 26 * m * (1 - m); bay = Math.max(bay, ss(150, 60, e) * ss(-0.05, 0.55, (dx * c.n[0] + dz * c.n[1]) / (r + 1e-6)));
			}
			for (const c of HEADS) { const r = Math.hypot(x - c.x, z - c.z) / c.r; if (r > 2) continue; const e = (0.72 - r) * c.r + 0.4 * wind, m = clamp(0.5 + (e - d) / 60, 0, 1); d = lerp(d, e, m) + 15 * m * (1 - m); cape = Math.max(cape, Math.exp(-r * r * 1.5) * c.up); }
			// which kind of shore: slow noise, so one kind lasts 200-500 m
			const q = fbm(x - 1300, z + 900, 1 / 380, 2), p = fbm(x + 2100, z - 400, 1 / 300, 2);
			const cliff = Math.max(ss(0.50, 0.58, q), ss(6, 14, cape)) * (1 - bay), beach = (1 - cliff) * Math.max(bay, ss(0.47, 0.54, p)), shelf = (1 - cliff) * (1 - beach) * ss(0.44, 0.36, q), slope = Math.max(0, 1 - cliff - beach - shelf);
			const top = Math.max(6, tap8(top8, x, z) + cape), rough = fbm(x, z, 1 / 24, 3) - 0.5;
			let h = 0;
			if (cliff > 0) {   // a strip of boulders, a wall of beds, a green lip
				const wall = 12 + 9 * vnoise(x / 30, z / 30), a = d - 7, beds = 0.34 * ss(0, 0.2, a / wall) + 0.30 * ss(0.34, 0.54, a / wall) + 0.36 * ss(0.68, 0.92, a / wall);
				h += cliff * (d < 0 ? Math.max(-17, -1.1 + 0.30 * d) : a < 0 ? 0.4 + 0.3 * d + 2.4 * rough : lerp(2.4, (top + 5) * (1 + 0.10 * (q - 0.5)), beds) + 2 * rough * ss(0, 4, a) - 0.03 * Math.max(0, a - wall));
			}
			if (beach > 0) {   // sand 1 : 12, a line of dunes, a green slope; a shelf 95 m wide
				const dune = 2.4 * ss(34, 47, d) * ss(74, 55, d) * (0.4 + 1.2 * vnoise(x / 17, z / 17));
				h += beach * (d < 0 ? (d > -95 ? -0.02 + 0.040 * d : -3.82 + 0.17 * (d + 95)) : d < 40 ? 0.085 * d : 3.4 + dune + (top - 3.4) * ss(48, 150, d));
			}
			if (shelf > 0) {   // a platform the waves have cut, cracked into pools, and a step behind it
				const crack = ss(0, 2.4, cells(x, z, 15));
				h += shelf * (d < 0 ? (d > -26 ? -0.35 + 0.035 * d : -1.26 + 0.24 * (d + 26)) : d < 30 ? (0.3 + 0.045 * d) * lerp(0.15, 1, crack) + 0.7 * rough : 1.65 + (0.45 * top) * ss(30, 38, d) + (0.55 * top - 1.65) * ss(38, 120, d) + rough * 2);
			}
			if (slope > 0) h += slope * (d < 0 ? Math.max(-17, 0.12 * d - 0.0022 * d * d) : top * (1 - Math.exp(-d / 46)) + 2.2 * rough * ss(6, 30, d));
			h = Math.max(-17, h);
			if (d < -14 && d > -70 && cliff > 0.4) { const s = cells(x + 11, z, 34), t = fbm(x, z + 60, 1 / 52, 2); if (t > 0.60) h = Math.max(h, -4 + 26 * (t - 0.60) / 0.14 * ss(2, 9, s)); }   // skerries off the cliffs
			const rim = Math.min(x + HALF, HALF - x, z + HALF, HALF - z);   // deep water at the edge of the map: no shelf may end in a line there
			if (h < 0) h = lerp(-17, h, ss(14, 96, rim));
			H[k] = lerp(old, h, free * ss(188, 110, Math.min(d, d0)) * ss(-208, -150, d0));
			if (Math.abs(d) < 1.5 && free > 0.6) { km += ST * ST / 3; [cliff, beach, shelf, slope].forEach((v, c) => { if (v > 0.5) kinds[c] += ST * ST / 3; }); }
		}
		// the west brook's mouth, through the new beach
		for (let j = Math.floor((-1400 + HALF) / ST); j < (-1230 + HALF) / ST; j++) for (let i = Math.floor((-960 + HALF) / ST); i < (-810 + HALF) / ST; i++) {
			const k = j * N + i, x = i * ST - HALF, z = j * ST - HALF, c = -886 + 9 * Math.sin(z / 21), e = Math.abs(x - c) - 6.5 - 5 * ss(-1275, -1330, z) + 5 * (fbm(x, z, 1 / 14, 2) - 0.5);
			H[k] = Math.min(H[k], e < 0 ? -0.35 - 0.16 * Math.min(8, -e) : 0.05 + 0.10 * e + 0.018 * e * e);
		}
		// the sea floor is made from the distance to the shore, which has creases where two shores are equally far
		const floor = new Float32Array(N * N); for (let k = 0; k < N * N; k++) floor[k] = H[k] < -3 && dRiver[k] > 20 ? 1 : 0;
		const flat = blur(H, floor, N, 9);
		for (let k = 0; k < N * N; k++) if (floor[k] && dHold[k] > 0 && dMoved[k] > 0) H[k] = lerp(H[k], flat[k], ss(-3, -7, H[k]));
		report.coast = { km: Math.round(km / 100) / 10, cliff: Math.round(kinds[0]), beach: Math.round(kinds[1]), shelf: Math.round(kinds[2]), slope: Math.round(kinds[3]) };
		report.coves = COVES.map((c) => ({ id: c.id, x: Math.round(c.x), z: Math.round(c.z), r: c.r, inland: c.n.map((v) => Math.round(v * 100) / 100) }));
		report.heads = HEADS.map((c) => ({ id: c.id, x: c.x, z: c.z, r: c.r }));
	}

	// ==================================================================================================================
	// 4  round everything kept the ground changes no faster than a bank stands
	// ==================================================================================================================
	for (let k = 0; k < N * N; k++) {
		if (dHold[k] > 120) continue;
		const d = soft[k], most = dHold[k] <= 0 ? 0 : 0.24 * d + 0.0065 * d * d, v = H[k] - before[k];
		if (Math.abs(v) > most) H[k] = before[k] + Math.sign(v) * most;
	}
	Object.defineProperty(report, 'dHold', { value: dHold }); Object.defineProperty(report, 'dMoved', { value: dMoved });   // for walls(); not data
	return report;
}

/** What a 2 m grid can show of a wall. A drop of tens of metres between two cells draws a saw blade wherever its rim runs
 *  askew to the grid, so: walls lean back until they rise no faster than `steep` (m per m, only the top gives way, the
 *  foot stays), crests are rounded over a few metres, and every steep contour line and every shore is combed straight
 *  (curvature flow: a line moves towards its centre of curvature, the slope across it stays). may[k] 0..1 = how far a
 *  cell may change: 0 on kept ground and on the older landforms. */
export function walls(H, may, N, ST, { steep = 4.4, rounds = 12 } = {}) {
	const ss = (a, b, x) => { const t = Math.min(1, Math.max(0, (x - a) / (b - a))); return t * t * (3 - 2 * t); };
	const A = Float32Array.from(H), O = [[-1, 0], [0, -1], [-1, -1], [1, -1], [-2, -1], [-1, -2], [1, -2], [2, -1]].map(([a, b]) => [b * N + a, ST * Math.hypot(a, b) * steep]);
	for (const dir of [1, -1]) for (let q = 2 * N + 2; q < N * N - 2 * N - 2; q++) {
		const k = dir > 0 ? q : N * N - 1 - q; if (may[k] <= 0) continue;
		let v = A[k]; for (const [o, c] of O) { const u = A[k + o * dir] + c; if (u < v) v = u; } A[k] = v;
	}
	const live = [];
	for (let k = 2 * N + 2; k < N * N - 2 * N - 2; k++) if (may[k] > 0) {
		H[k] += (A[k] - H[k]) * may[k];
		const gx = (H[k + 1] - H[k - 1]) / (2 * ST), gz = (H[k + N] - H[k - N]) / (2 * ST), g = Math.hypot(gx, gz);
		if (g > 0.35 || (Math.abs(H[k]) < 3 && g > 0.05)) live.push(k);
	}
	const step = new Float32Array(live.length);
	for (let r = 0; r < rounds; r++) {
		for (let q = 0; q < live.length; q++) {
			const k = live[q], h = H[k], l = H[k - 1], e = H[k + 1], n = H[k - N], s = H[k + N], hx = (e - l) / 2, hz = (s - n) / 2, m = hx * hx + hz * hz, g = Math.sqrt(m) / ST;
			const comb = m < 1e-5 ? 0 : ((e - 2 * h + l) * hz * hz - 2 * hx * hz * (H[k + N + 1] - H[k + N - 1] - H[k - N + 1] + H[k - N - 1]) / 4 + (s - 2 * h + n) * hx * hx) / m;
			const lap = (l + e + n + s) / 4 - h, crest = r < 3 ? 0.55 * Math.min(0, lap + 0.25) : 0;   // only what stands out
			step[q] = may[k] * (0.22 * comb * Math.max(ss(0.9, 1.6, g), ss(3, 1.4, Math.abs(h)) * ss(0.06, 0.16, g)) + crest * ss(0.7, 1.4, g));
		}
		for (let q = 0; q < live.length; q++) H[live[q]] += step[q];
	}
	return live.length;
}

/** Whose ground a place is (data/map/lands.json), the same borders as tools/map/gen-lands.mjs draws. */
export function landField(table) {
	const hash = (i, j) => { let h = (Math.imul(i, 374761393) + Math.imul(j, 668265263)) | 0; h = Math.imul(h ^ (h >>> 13), 1274126177); return ((h ^ (h >>> 16)) >>> 0) / 4294967296; };
	const vn = (x, z) => { const i = Math.floor(x), j = Math.floor(z); let u = x - i, v = z - j; u = u * u * (3 - 2 * u); v = v * v * (3 - 2 * v); const l = (a, b, t) => a + (b - a) * t; return l(l(hash(i, j), hash(i + 1, j), u), l(hash(i, j + 1), hash(i + 1, j + 1), u), v); };
	const fb = (x, z, f, o) => { let s = 0, a = 0.5, t = 0; for (let k = 0; k < o; k++) { const m = f * 2 ** k; s += a * vn((x + 37 * k) * m, (z - 91 * k) * m); t += a; a *= 0.5; } return s / t; };
	const P = table.lands, d = new Float64Array(P.length);
	return {
		names: P.map((p) => p.id),
		/** [[land, share]] at (x0, z0), the shares sum to 1; two lands mix over about `blend` m */
		shares(x0, z0, blend = 150) {
			const x = x0 + 150 * (fb(x0, z0, 1 / 170, 3) - 0.5) + 40 * (fb(x0 + 70, z0, 1 / 32, 2) - 0.5);
			const z = z0 + 150 * (fb(x0 + 900, z0, 1 / 170, 3) - 0.5) + 40 * (fb(x0, z0 + 70, 1 / 32, 2) - 0.5);
			let a = 0;
			P.forEach((p, k) => {
				d[k] = 1e9;
				for (const [cx, cz, rx, rz] of p.at) d[k] = Math.min(d[k], rz ? (Math.hypot((x - cx) / rx, (z - cz) / rz) - 1) * Math.min(rx, rz) * 2.5 : Math.max(Math.hypot(x - cx, z - cz) - rx, -90));
				if (d[k] < d[a]) a = k;
			});
			const out = []; let sum = 0;
			P.forEach((p, k) => { const w = Math.max(0, 1 - (d[k] - d[a]) / blend) ** 2; if (w > 0) { out.push([k, w]); sum += w; } });
			for (const o of out) o[1] /= sum;
			return out;
		},
	};
}

/** The towns' terraces (systems/world/terraces.gd lays them down at load, after everything else): [{poly, y, rim}] in map
 *  coordinates, read from its constants. */
export function districts(read) {
	const src = read('systems/world/terraces.gd').toString('utf8'), at = {}, poly = {}, out = [];
	for (const m of src.matchAll(/const (\w+) := Vector2\(([-\d.]+), ([-\d.]+)\)/g)) at[m[1]] = [+m[2], +m[3]];
	for (const m of src.matchAll(/const (\w+) := \[((?:\s*Vector2\([-\d., ]+\),?)+)\]/g)) poly[m[1]] = [...m[2].matchAll(/Vector2\(([-\d.]+), ([-\d.]+)\)/g)].map((q) => [+q[1], +q[2]]);
	for (const m of src.matchAll(/_pad\(mp, h, n, (\w+), (\w+), ([\d.]+), ([\d.]+)\)/g)) out.push({ poly: poly[m[2]].map(([x, z]) => [x + at[m[1]][0], z + at[m[1]][1]]), y: +m[3], rim: +m[4] });
	if (!out.length) throw new Error('terraces.gd: no terraces found');
	return out;
}
/** Metres outside a terrace's edge (negative inside), as terraces.gd measures them. */
export function outside(t, x, z) {
	let d = -Infinity; for (let k = 0; k < t.poly.length; k++) { const [ax, az] = t.poly[(k + t.poly.length - 1) % t.poly.length], [bx, bz] = t.poly[k], l = Math.hypot(bx - ax, bz - az); d = Math.max(d, ((bz - az) * (x - bx) - (bx - ax) * (z - bz)) / l); }
	return d;
}

/** The game's ground: the baked grid plus data/map/patch.bin (what systems/world/map_patch.gd lays down at load, less the
 *  small runtime edits). read(path) -> Buffer of a file under client/, inflate = zlib.inflateSync. */
export function patchedHeights(read, inflate, n = 2561, benches = true) {
	const json = (p) => JSON.parse(read(p).toString('utf8')), b = read('assets/world/' + json('assets/world/world.json').terrain.file);
	const H = Float32Array.from(new Float32Array(b.buffer, b.byteOffset, b.byteLength / 4)), P = json('data/map/landforms.json').patch, raw = inflate(read('data/map/' + P.file)), C = P.cells, q = new Int32Array(C * C);
	for (let t = 0; t < P.tiles; t++) {
		const i0 = raw[t * 4] * C, j0 = raw[t * 4 + 1] * C, unit = raw[t * 4 + 2] / 100;
		for (let k = 0; k < C * C; k++) {
			const a = k % C, r = raw.readInt16LE(P.tiles * 4 + (t * C * C + k) * 2);
			q[k] = r + (a ? q[k - 1] : 0) + (k >= C ? q[k - C] : 0) - (a && k >= C ? q[k - C - 1] : 0);
			H[(j0 + Math.floor(k / C)) * n + i0 + a] += q[k] * unit;
		}
	}
	const pads = districts(read), HALF = n - 1;
	const lay = () => { for (const t of pads) {
		const xs = t.poly.map((q) => q[0]), zs = t.poly.map((q) => q[1]), i0 = Math.floor((Math.min(...xs) - t.rim + HALF) / 2), i1 = Math.ceil((Math.max(...xs) + t.rim + HALF) / 2), j0 = Math.floor((Math.min(...zs) - t.rim + HALF) / 2), j1 = Math.ceil((Math.max(...zs) + t.rim + HALF) / 2);
		for (let j = j0; j <= j1; j++) for (let i = i0; i <= i1; i++) { const d = outside(t, i * 2 - HALF, j * 2 - HALF); if (d < t.rim) { const u = Math.min(Math.max((d - 3) / (t.rim - 3), 0), 1); H[j * n + i] += (t.y - H[j * n + i]) * (1 - u * u * (3 - 2 * u)); } }
	} };
	if (benches) try {   // where a footpath is cut into a slope (gen-trails.mjs)
		const raw = inflate(read('data/map/bench.bin')), c = raw.length / 6;
		for (let i = 0; i < c; i++) H[raw.readInt32LE(i * 4)] += raw.readInt16LE(c * 4 + i * 2) / 100;
	} catch { /* none yet */ }
	lay();
	return H;
}
