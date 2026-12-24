"""Ray and box tests against the triangles of the world bake, for tools that place things in a town (numpy only)."""
import math

import numpy as np

CELL = 2.0


class Hits:
    """tri = triangles [n, 3, 3] in world metres, mat = their material ids."""

    def __init__(self, tri, mat):
        self.tri, self.mat = tri, mat
        self.struck = -1                               # the triangle the last ray met
        lo, hi = np.floor(tri[:, :, ::2].min(1) / CELL).astype(int), np.floor(tri[:, :, ::2].max(1) / CELL).astype(int)
        self.low, self.high = tri[:, :, 1].min(1), tri[:, :, 1].max(1)
        span = hi - lo + 1
        wide = (span > 12).any(1)                      # streets and squares: tested every time
        self.big = np.nonzero(wide)[0]
        own, cell = [], []
        for a in range(12):
            for b in range(12):
                k = np.nonzero(~wide & (span[:, 0] > a) & (span[:, 1] > b))[0]
                own.append(k)
                cell.append(self.key(lo[k, 0] + a, lo[k, 1] + b))
        own, cell = np.concatenate(own), np.concatenate(cell)
        order = np.argsort(cell, kind="stable")
        self.own, self.cell = own[order], cell[order]

    @staticmethod
    def key(i, j):
        return (np.asarray(i, "i8") + 4096) * 8192 + np.asarray(j, "i8") + 4096

    def near(self, x0, z0, x1, z1, y0=-1e9, y1=1e9):
        """Triangles whose cells touch an upright box."""
        i = np.arange(math.floor(x0 / CELL), math.floor(x1 / CELL) + 1)
        j = np.arange(math.floor(z0 / CELL), math.floor(z1 / CELL) + 1)
        keys = self.key(*np.meshgrid(i, j)).ravel()
        a, b = np.searchsorted(self.cell, keys), np.searchsorted(self.cell, keys, "right")
        k = np.unique(np.concatenate([self.big, *(self.own[u:v] for u, v in zip(a, b))]))
        return k[(self.low[k] <= y1) & (self.high[k] >= y0)]

    def ray(self, p, d, far):
        """First triangle along the unit direction d from p: (metres, material, |normal . d|) or (far, -1, 0). Its number
        stays in struck."""
        self.struck = -1
        p, d = np.asarray(p, float), np.asarray(d, float)
        q = p + d * far
        k = self.near(*np.minimum(p, q)[::2], *np.maximum(p, q)[::2], min(p[1], q[1]), max(p[1], q[1]))
        if not len(k):
            return far, -1, 0.0
        t = self.tri[k]
        e1, e2 = t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]
        h = np.cross(d, e2)
        det = (e1 * h).sum(1)
        ok = abs(det) > 1e-12
        inv = np.where(ok, 1.0 / np.where(ok, det, 1.0), 0.0)
        s = p - t[:, 0]
        u = (s * h).sum(1) * inv
        g = np.cross(s, e1)
        v = (g @ d) * inv
        w = (e2 * g).sum(1) * inv
        ok &= (u >= -1e-6) & (v >= -1e-6) & (u + v <= 1 + 1e-6) & (w > 1e-4) & (w < far)
        if not ok.any():
            return far, -1, 0.0
        i = np.argmin(np.where(ok, w, far))
        self.struck = int(k[i])
        n = np.cross(e1[i], e2[i])
        return float(w[i]), int(self.mat[k[i]]), float(abs(n @ d) / max(np.linalg.norm(n), 1e-12))

    def box(self, c, size, yaw):
        """Triangles that cut a box: c its middle, size its full measures, yaw about the vertical (its z axis points to
        (sin yaw, cos yaw))."""
        half = np.asarray(size, float) / 2
        s, o = math.sin(yaw), math.cos(yaw)
        rx, rz = abs(o) * half[0] + abs(s) * half[2], abs(s) * half[0] + abs(o) * half[2]
        k = self.near(c[0] - rx, c[2] - rz, c[0] + rx, c[2] + rz, c[1] - half[1], c[1] + half[1])
        if not len(k):
            return k
        t = self.tri[k] - np.asarray(c, float)
        t = np.stack([t[:, :, 0] * o - t[:, :, 2] * s, t[:, :, 1], t[:, :, 0] * s + t[:, :, 2] * o], -1)
        out = (t.min(1) > half).any(1) | (t.max(1) < -half).any(1)
        k, t = k[~out], t[~out]
        if not len(k):
            return k
        e = np.roll(t, -1, 1) - t
        n = np.cross(e[:, 0], e[:, 1])
        cut = abs((n * t[:, 0]).sum(1)) <= (abs(n) * half).sum(1) + 1e-9
        for axis in np.eye(3):
            for i in range(3):
                a = np.cross(axis, e[:, i])
                q = (t * a[:, None]).sum(2)
                cut &= (q.min(1) <= (abs(a) * half).sum(1) + 1e-9) & (q.max(1) >= -(abs(a) * half).sum(1) - 1e-9)
        return k[cut]
