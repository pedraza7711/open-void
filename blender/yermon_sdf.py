# ============================================================
#  Campo de distancias (SDF) con uniones suaves y superficie por
#  "naive surface nets" en numpy. Lo usa yermon.py para el cuerpo:
#  con metabolas las piezas salían como globos pegados; aquí cada
#  unión lleva su propio radio de fusión k.
# ============================================================

import bpy, math
import numpy as np
from mathutils import Matrix


def _rot(grados):
    rx, ry, rz = [math.radians(g) for g in grados]
    m = Matrix.Rotation(rz, 3, 'Z') @ Matrix.Rotation(ry, 3, 'Y') @ Matrix.Rotation(rx, 3, 'X')
    return np.array(m, dtype=np.float32)


class Campo:
    def __init__(self, lo, hi, h):
        self.h = h
        self.lo = np.array(lo, np.float32)
        self.n = [int(math.ceil((hi[i] - lo[i]) / h)) + 1 for i in range(3)]
        ejes = [self.lo[i] + np.arange(self.n[i], dtype=np.float32) * h for i in range(3)]
        X, Y, Z = np.meshgrid(*ejes, indexing='ij')
        self.P = np.stack([X, Y, Z], -1).reshape(-1, 3)
        self.d = np.full(len(self.P), 1e3, np.float32)

    # --- primitivas -------------------------------------------------
    def _cono(self, a, b, ra, rb):
        a = np.array(a, np.float32); b = np.array(b, np.float32)
        ba = b - a
        pa = self.P - a
        t = np.clip((pa @ ba) / float(ba @ ba), 0, 1)
        q = pa - t[:, None] * ba
        return np.linalg.norm(q, axis=1) - (ra + (rb - ra) * t)

    def _elipse(self, c, r, rot):
        # la rotación lleva el elipsoide de su marco al mundo: P_local = (P - c) @ R
        q = (self.P - np.array(c, np.float32)) @ _rot(rot)
        r = np.array(r, np.float32)
        k0 = np.linalg.norm(q / r, axis=1)
        k1 = np.linalg.norm(q / (r * r), axis=1)
        fuera = k0 * (k0 - 1.0) / np.maximum(k1, 1e-6)
        # dentro la aproximación se anula en el centro y crea burbujas: ahí
        # basta una distancia escalada con el semieje menor
        return np.where(k0 < 1.0, (k0 - 1.0) * float(r.min()), fuera)

    # --- composición ------------------------------------------------
    def _smin(self, d, k):
        if k <= 0:
            self.d = np.minimum(self.d, d)
            return
        h = np.clip(0.5 + 0.5 * (d - self.d) / k, 0, 1)
        self.d = d + (self.d - d) * h - k * h * (1 - h)

    def _smax(self, d, k):
        d = -d
        h = np.clip(0.5 - 0.5 * (d - self.d) / k, 0, 1)
        self.d = d + (self.d - d) * h + k * h * (1 - h)

    def elipse(self, c, r, rot=(0, 0, 0), k=0.15, resta=False):
        (self._smax if resta else self._smin)(self._elipse(c, r, rot), k)

    def cono(self, a, b, ra, rb=None, k=0.15, resta=False):
        (self._smax if resta else self._smin)(self._cono(a, b, ra, ra if rb is None else rb), k)

    def cadena(self, puntos, radios, k=0.12):
        for i in range(len(puntos) - 1):
            self.cono(puntos[i], puntos[i + 1], radios[i], radios[i + 1], k)

    def arrugas(self, centro, radio, eje, frec, amp):
        """Pliegues de piel en anillos alrededor de un eje (patas, cuello)."""
        c = np.array(centro, np.float32); e = np.array(eje, np.float32)
        w = np.clip(1 - np.linalg.norm(self.P - c, axis=1) / radio, 0, 1) ** 2
        self.d += amp * w * np.sin((self.P @ e) * frec)

    # --- superficie ---------------------------------------------------
    def malla(self, nombre):
        nx, ny, nz = self.n
        F = self.d.reshape(nx, ny, nz)
        dentro = F < 0
        off = [(i, j, k) for k in (0, 1) for j in (0, 1) for i in (0, 1)]
        C = [F[i:nx - 1 + i, j:ny - 1 + j, k:nz - 1 + k] for (i, j, k) in off]
        alguno = np.zeros(C[0].shape, bool); todos = np.ones(C[0].shape, bool)
        for c in C:
            alguno |= c < 0; todos &= c < 0
        idx = np.argwhere(alguno & ~todos)
        sel = tuple(idx.T)
        aristas = [(0, 1), (2, 3), (4, 5), (6, 7), (0, 2), (1, 3), (4, 6), (5, 7),
                   (0, 4), (1, 5), (2, 6), (3, 7)]
        suma = np.zeros((len(idx), 3), np.float32)
        cuenta = np.zeros(len(idx), np.float32)
        for (a, b) in aristas:
            fa = C[a][sel]; fb = C[b][sel]
            cruza = (fa < 0) != (fb < 0)
            t = np.where(cruza, fa / np.where(cruza, fa - fb, 1.0), 0.0)
            pa = np.array(off[a], np.float32); pb = np.array(off[b], np.float32)
            suma += cruza[:, None] * (pa + (pb - pa) * t[:, None])
            cuenta += cruza
        verts = self.lo + (idx + suma / np.maximum(cuenta, 1)[:, None]) * self.h
        mapa = -np.ones((nx - 1, ny - 1, nz - 1), np.int64)
        mapa[sel] = np.arange(len(idx))
        caras = []
        # una cara por cada arista de la rejilla que cruza la superficie;
        # las cuatro celdas que la rodean ponen los vértices
        for eje in range(3):
            u, v = [a for a in range(3) if a != eje]
            s0 = [slice(None)] * 3; s1 = [slice(None)] * 3
            s0[eje] = slice(0, -1); s1[eje] = slice(1, None)
            cr = dentro[tuple(s0)] != dentro[tuple(s1)]
            pos = np.argwhere(cr)
            pos = pos[(pos[:, u] >= 1) & (pos[:, v] >= 1) &
                      (pos[:, u] < mapa.shape[u]) & (pos[:, v] < mapa.shape[v])]
            sale = dentro[tuple(pos.T)]  # dentro en el origen de la arista

            def celda(du, dv):
                q = pos.copy(); q[:, u] -= du; q[:, v] -= dv
                return mapa[tuple(q.T)]
            quad = np.stack([celda(1, 1), celda(0, 1), celda(0, 0), celda(1, 0)], 1)
            # orientación: la normal debe salir hacia fuera
            invertir = sale if eje != 1 else ~sale
            quad[invertir] = quad[invertir][:, ::-1]
            caras.append(quad)
        caras = np.concatenate(caras)
        caras = caras[(caras >= 0).all(1)]
        me = bpy.data.meshes.new(nombre)
        me.from_pydata(verts.tolist(), [], caras.tolist())
        me.validate()
        import bmesh
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(me)
        bm.free()
        ob = bpy.data.objects.new(nombre, me)
        bpy.context.scene.collection.objects.link(ob)
        return ob
